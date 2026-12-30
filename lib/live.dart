import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';

/// Tells open screens which conversation changed. Null means "anything may have changed".
///
/// Speaks the Pusher protocol to the platform's own server. Without a connection it asks
/// the screens to refresh every 20 seconds instead.
class Live {
  Live(this._api, {required this.key, required this.path, required this.channel, WebSocketChannel Function(Uri)? connect}) : _open = connect ?? WebSocketChannel.connect;

  final Api _api;
  final String key, path, channel;
  final WebSocketChannel Function(Uri) _open;
  final _changes = StreamController<String?>.broadcast();
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _messages;
  Timer? _poll, _retry, _silence;
  int _failures = 0;
  bool _running = false, connected = false;

  Stream<String?> get changes => _changes.stream;

  void start() {
    if (_running) return;
    _running = true;
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!connected) _changes.add(null);
    });
    _changes.add(null);
    _connect();
  }

  /// The app went to the background, or the person left the organization.
  void stop() {
    _running = false;
    _poll?.cancel();
    _retry?.cancel();
    _drop();
  }

  void dispose() {
    stop();
    _changes.close();
  }

  void _drop() {
    connected = false;
    _silence?.cancel();
    _messages?.cancel();
    _socket?.sink.close().ignore();
    _socket = null;
  }

  void _connect() {
    final server = Uri.parse(_api.server);
    final uri = server.replace(
      scheme: server.scheme == 'https' ? 'wss' : 'ws', path: '$path/app/$key', queryParameters: {'protocol': '7', 'client': 'vartalo-mobile', 'version': '1'});
    try {
      final socket = _socket = _open(uri);
      // A failed connection reports here and on the stream. The stream handles it.
      socket.ready.ignore();
      _messages = socket.stream.listen((raw) => _receive(socket, raw), onError: (_) => _lost(), onDone: _lost);
      _listenForSilence();
    } catch (_) {
      _lost();
    }
  }

  void _lost() {
    if (!_running) return;
    _drop();
    final seconds = [2, 5, 10, 20, 40][_failures.clamp(0, 4)];
    _failures++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds), _connect);
  }

  /// The server pings every 30 seconds. A mobile network can die without closing the socket.
  void _listenForSilence() {
    _silence?.cancel();
    _silence = Timer(const Duration(seconds: 75), _lost);
  }

  Future<void> _receive(WebSocketChannel socket, dynamic raw) async {
    _listenForSilence();
    final Json message;
    final Json data;
    try {
      message = jsonDecode(raw as String) as Json;
      final d = message['data'];
      data = d is String && d.isNotEmpty ? jsonDecode(d) as Json : d is Json ? d : {};
    } catch (_) {
      return;
    }
    switch (message['event']) {
      case 'pusher:connection_established':
        try {
          final signed = await _api.post('/tenant/realtime/auth', {'socket_id': data['socket_id'], 'channel_name': channel});
          if (socket != _socket) return;
          socket.sink.add(jsonEncode({'event': 'pusher:subscribe', 'data': {'channel': channel, 'auth': signed['auth']}}));
        } on ApiException {
          if (socket == _socket) _lost();
        }
      case 'pusher:ping':
        socket.sink.add('{"event":"pusher:pong","data":{}}');
      case 'pusher_internal:subscription_succeeded':
        _failures = 0;
        connected = true;
        // Something may have changed between the last refresh and now.
        _changes.add(null);
      case 'inbox.changed':
        _changes.add(data['conversation_id'] as String?);
    }
  }
}
