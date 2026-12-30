import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'config.dart';
import 'live.dart';
import 'models.dart';
import 'push.dart';
import 'strings.dart';

/// Where the token is kept: Keystore on Android, Keychain on iPhone.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class SecureTokenStore implements TokenStore {
  static const _storage = FlutterSecureStorage();
  static const _key = 'token';

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      // A phone restored from a backup cannot open the old key. Start with a fresh login.
      await _storage.deleteAll();
      return null;
    }
  }

  @override
  Future<void> write(String? token) => token == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: token);
}

/// `https://host[:port]`, or null when the text is not a usable address.
/// Plain http is only for a server on the developer's own machine or network.
String? cleanServer(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  final h = uri.host;
  final local = h == 'localhost' || RegExp(r'^(127|10)(\.\d{1,3}){3}$|^192\.168(\.\d{1,3}){2}$').hasMatch(h);
  if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) return null;
  return uri.origin;
}

enum Stage { starting, loggedOut, loading, ready, blocked }

class AppState extends ChangeNotifier {
  AppState({required this.prefs, required this.tokens, Api Function(String server)? makeApi})
      : _makeApi = makeApi ?? ((server) => Api(server: server)) {
    lang = prefs.getString('lang') ?? 'hi';
    themeMode = ThemeMode.values.asNameMap()[prefs.getString('theme')] ?? ThemeMode.system;
    final saved = Config.serverEditable ? prefs.getString('server') : null;
    _connect(saved ?? cleanServer(Config.serverUrl) ?? '');
  }

  final SharedPreferences prefs;
  final TokenStore tokens;
  final Api Function(String server) _makeApi;

  late Api api;
  late ThemeMode themeMode;
  Stage stage = Stage.starting;

  /// The open tab, kept here so that a language change does not lose it.
  String? tab;
  Me? me;
  TenantContext? tenant;

  /// Why [Stage.blocked]: the code of the error that stopped the organization from opening.
  ApiException? problem;

  /// Shown once on the login screen, such as "your login has ended".
  String? notice;

  /// Live inbox changes. Set while an organization with an inbox is open.
  Live? live;
  bool available = false;

  /// Set by main(). Tests have none.
  Push? push;
  int get numbers => tenant?.numbers ?? 0;
  bool get hasInbox => can('inbox.view') && live != null;

  bool _planEnded = false;
  bool get planEnded => _planEnded;

  /// The right itself. A few changes stay possible without a plan: removing people and the company profile.
  bool has(String permission) => tenant?.permissions.contains(permission) ?? false;

  /// Without an open plan the server refuses every change, so only the "view" rights count.
  bool can(String permission) => has(permission) && (!_planEnded || permission.contains('.view'));

  void _connect(String server) {
    api = _makeApi(server);
    api.onSessionEnded = () => _forget(_sessionEnded);
    api.onPlanEnded = () {
      if (_planEnded || tenant == null) return;
      _planEnded = true;
      notifyListeners();
    };
  }

  String get _sessionEnded => errorText(ApiException('session_ended', ''));

  Future<void> start() async {
    final token = await tokens.read();
    if (token == null || api.server.isEmpty) return _set(Stage.loggedOut);
    api.token = token;
    await open();
  }

  Future<void> login(String email, String password, String? code) async {
    final r = await api.post('/auth/token', {
      'email': email.trim(),
      'password': password,
      'device_name': '${Config.appName} (${defaultTargetPlatform == TargetPlatform.iOS ? 'iPhone' : 'Android'})',
      if (code != null) 'code': code.trim(),
    });
    api.token = r['data']['token'] as String;
    await tokens.write(api.token);
    notice = null;
    await open();
  }

  /// Loads the person and their organization. Also "try again" and "switch organization".
  Future<void> open({String? organizationId}) async {
    if (stage != Stage.ready || organizationId != null) _set(Stage.loading);
    try {
      me = Me((await api.get('/auth/me'))['data']);
      final all = me!.organizations;
      if (!me!.emailVerified) throw ApiException('email_unverified', '');
      if (all.isEmpty) throw ApiException('no_organization', '');
      final wanted = organizationId ?? prefs.getString('organization');
      final pick = all.where((o) => o.id == wanted).firstOrNull ?? all.where((o) => o.active).firstOrNull ?? all.first;
      api.tenantId = pick.id;
      await prefs.setString('organization', pick.id);
      tenant = TenantContext((await api.get('/tenant/context'))['data']);
      problem = null;
      available = tenant!.available;
      _planEnded = !tenant!.planOpen;
      _connectLive();
      _set(Stage.ready);
    } on ApiException catch (e) {
      if (e.code == 'session_ended') return;
      // Keep the screens open when only a refresh failed for lack of network.
      if (e.code == 'network' && stage == Stage.ready) return;
      problem = e;
      _set(Stage.blocked);
    }
  }

  void _connectLive() {
    final r = tenant?.realtime;
    if (r == null || !can('inbox.view')) {
      live?.dispose();
      live = null;
    } else if (live?.channel != r['channel'] || live?.key != r['key']) {
      live?.dispose();
      live = Live(api, key: r['key'], path: r['path'], channel: r['channel'])..start();
    }
  }

  void setAvailable(bool value) {
    available = value;
    notifyListeners();
  }

  void setMe(Json data) {
    me = Me(data);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('/auth/logout');
    } on ApiException {
      // Log out on this phone even without a network. The token ends by itself after 60 days.
      push?.stopRinging();
    }
    _forget(null);
  }

  void _forget(String? message) {
    live?.dispose();
    live = null;
    api.token = null;
    api.tenantId = null;
    me = null;
    tenant = null;
    _planEnded = false;
    problem = null;
    notice = message;
    tab = null;
    tokens.write(null);
    prefs.remove('organization');
    _set(Stage.loggedOut);
  }

  Future<void> setServer(String server) async {
    await prefs.setString('server', server);
    api.close();
    _connect(server);
    notifyListeners();
  }

  void openTab(String? value) {
    tab = value;
    notifyListeners();
  }

  void setLang(String value) {
    lang = value;
    prefs.setString('lang', value);
    notifyListeners();
  }

  void setTheme(ThemeMode mode) {
    themeMode = mode;
    prefs.setString('theme', mode.name);
    notifyListeners();
  }

  void _set(Stage s) {
    stage = s;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
