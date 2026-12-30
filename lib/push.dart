import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';
import 'config.dart';
import 'state.dart';
import 'strings.dart';

/// What a notification is about: `chat`, `ticket` or `task`, and its id.
typedef PushTarget = ({String about, String id, String tenant});

PushTarget? pushTarget(Map<String, dynamic> data) {
  final about = data['about'], id = data['id'], tenant = data['tenant_id'];
  return about is String && id is String && tenant is String && const {'chat', 'ticket', 'task'}.contains(about) ? (about: about, id: id, tenant: tenant) : null;
}

/// Phone notifications. Does nothing in a build without Firebase values in config/app.json.
class Push {
  Push(this.app);
  final AppState app;

  /// The person tapped a notification. The shell opens it as soon as the organization is ready.
  final tapped = ValueNotifier<PushTarget?>(null);

  /// A notification that arrived while the app is open. The phone does not show it by itself.
  final _arrived = StreamController<(String, PushTarget)>.broadcast();
  Stream<(String, PushTarget)> get arrived => _arrived.stream;

  String? _fid, _told;
  bool _asked = false;

  static FirebaseOptions? get _options {
    final id = defaultTargetPlatform == TargetPlatform.iOS ? Config.firebaseIosApp : Config.firebaseAndroidApp;
    final key = defaultTargetPlatform == TargetPlatform.iOS ? Config.firebaseIosKey : Config.firebaseAndroidKey;
    if (kIsWeb || Config.firebaseProject.isEmpty || id.isEmpty || key.isEmpty) return null;
    return FirebaseOptions(apiKey: key, appId: id, messagingSenderId: Config.firebaseSender, projectId: Config.firebaseProject);
  }

  Future<void> start() async {
    final options = _options;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      final m = FirebaseMessaging.instance;
      m.onRegistered.listen((fid) {
        _fid = fid;
        tell();
      });
      FirebaseMessaging.onMessageOpenedApp.listen(_tap);
      FirebaseMessaging.onMessage.listen((x) {
        final target = pushTarget(x.data);
        if (target != null) _arrived.add((x.notification?.title ?? '', target));
      });
      final first = await m.getInitialMessage();
      if (first != null) _tap(first);
      app.addListener(_changed);
      _changed();
    } catch (e) {
      // A phone without Google services. The app works as before, only without notifications.
      debugPrint('Notifications are off: $e');
    }
  }

  void _tap(RemoteMessage m) => tapped.value = pushTarget(m.data) ?? tapped.value;

  /// Asks for permission only after a login, when the person knows what the app is for.
  Future<void> _changed() async {
    if (app.stage != Stage.ready) return;
    if (!_asked) {
      _asked = true;
      try {
        await FirebaseMessaging.instance.requestPermission();
        await FirebaseMessaging.instance.register();
      } catch (e) {
        _asked = false;
        debugPrint('Notifications are off: $e');
      }
    }
    await tell();
  }

  /// For a logout that the server did not hear about.
  Future<void> stopRinging() async {
    if (_fid == null) return;
    _fid = _told = null;
    _asked = false;
    try {
      await FirebaseMessaging.instance.unregister();
    } catch (e) {
      debugPrint('Could not unregister: $e');
    }
  }

  /// Gives the server this phone's address, once for each login and language.
  Future<void> tell() async {
    final fid = _fid, token = app.api.token;
    if (fid == null || token == null || app.stage != Stage.ready) return;
    final now = '$fid $token $lang';
    if (_told == now) return;
    _told = now;
    try {
      await app.api.put('/auth/push-device', {'fid': fid, 'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android', 'lang': lang});
    } on ApiException {
      // Such as no network, or a server without notifications. Tried again when the app is opened again.
      if (_told == now) _told = null;
    }
  }
}
