import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vartalo/api.dart';
import 'package:vartalo/inbox_models.dart';
import 'package:vartalo/live.dart';
import 'package:vartalo/main.dart';
import 'package:vartalo/screens/chat.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'app_test.dart' show dashboard, make, me, reply;

class FakeSocket implements WebSocketChannel, WebSocketSink {
  final incoming = StreamController<dynamic>();
  final sent = <Map<String, dynamic>>[];
  bool closed = false;
  void server(String event, [Object? data]) => incoming.add(jsonEncode({'event': event, 'data': jsonEncode(data ?? {})}));
  @override
  Stream<dynamic> get stream => incoming.stream;
  @override
  WebSocketSink get sink => this;
  @override
  Future<void> get ready async {}
  @override
  void add(dynamic data) => sent.add(jsonDecode(data as String) as Map<String, dynamic>);
  @override
  Future<void> close([int? code, String? reason]) async => closed = true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, Object?> chat({required DateTime? windowEnds, int unread = 0}) => {
      'id': 'c1', 'status': 'open', 'priority': 'normal', 'unread': unread,
      'contact': {'id': 'p1', 'name': 'Sunita Rao', 'phone': '919811112222', 'username': null, 'opted_out': false},
      'channel': {'id': 'n1', 'name': 'Main', 'address': null, 'status': 'connected'},
      'assignee': null, 'team': null, 'tags': <Object>[], 'last_message': null, 'created_at': '2026-12-30T10:00:00Z',
      'window_expires_at': windowEnds?.toUtc().toIso8601String(), 'reply_due_at': null,
    };

const agent = {
  'data': {
    'id': 't1', 'name': 'Sharma Traders', 'permissions': ['inbox.view', 'inbox.reply'], 'plan': 'Growth', 'announcements': <Object>[],
    'available': true, 'numbers': 1, 'realtime': {'key': 'k', 'path': '/ws', 'channel': 'private-tenant.t1'},
  },
};

void main() {
  test('saved reply: {name} becomes the name of the customer', () {
    final r = SavedReply({'shortcut': 'hi', 'text': 'Hi {name}, thank you {name}.'});
    expect(r.textFor('Sunita Rao'), 'Hi Sunita Rao, thank you Sunita Rao.');
  });

  test('live: signs in to the channel, answers pings, reports changes', () async {
    final socket = FakeSocket();
    Uri? address;
    final api = Api(server: 'https://crm.example.com', client: MockClient((r) async {
      expect(jsonDecode(r.body), {'socket_id': '1.2', 'channel_name': 'private-tenant.t1'});
      return reply({'auth': 'k:signature'});
    }));
    final live = Live(api, key: 'k', path: '/ws', channel: 'private-tenant.t1', connect: (u) {
      address = u;
      return socket;
    });
    final seen = <String?>[];
    live.changes.listen(seen.add);
    live.start();
    socket.server('pusher:connection_established', {'socket_id': '1.2'});
    await pumpEventQueue();
    expect('$address', startsWith('wss://crm.example.com/ws/app/k?'));
    expect(socket.sent.single, {'event': 'pusher:subscribe', 'data': {'channel': 'private-tenant.t1', 'auth': 'k:signature'}});
    expect(live.connected, isFalse);
    socket
      ..server('pusher_internal:subscription_succeeded')
      ..server('pusher:ping')
      ..server('inbox.changed', {'conversation_id': 'c1', 'reason': 'message'})
      ..incoming.add('not json');
    await pumpEventQueue();
    expect(live.connected, isTrue);
    expect(socket.sent.last['event'], 'pusher:pong');
    expect(seen, [null, null, 'c1']);
    live.dispose();
    expect(socket.closed, isTrue);
  });

  test('message ids are version 4 UUIDs', () {
    final ids = {for (var i = 0; i < 200; i++) newId()};
    expect(ids, hasLength(200));
    expect(ids.every(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch), isTrue);
  });

  test('template blanks: PHP may write the buttons as a list or a map', () {
    Template make(Object buttons) => Template({
          'id': 't', 'name': 'order_ready', 'language': 'en', 'components': [{'type': 'BODY', 'text': 'Hi {{1}}'}],
          'variables': {'header': <String>[], 'body': ['1'], 'buttons': buttons, 'media': null},
        });
    expect(make(['Track']).buttonVars, {'0': 'Track'});
    expect(make({'1': 'Track'}).buttonVars, {'1': 'Track'});
    expect(make(<Object>[]).buttonVars, isEmpty);
  });

  Future<List<Map<String, dynamic>>> openChat(WidgetTester tester, {required DateTime? windowEnds, required bool Function() online, bool planEnded = false}) async {
    final posts = <Map<String, dynamic>>[];
    final state = await make((r) async {
      final path = r.url.path.replaceFirst('/api/v1', '');
      if (r.method == 'POST' && path.endsWith('/messages')) {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        posts.add(body);
        if (planEnded) return reply({'message': 'Your plan has ended.', 'code': 'plan_ended'}, 402);
        if (!online()) throw http.ClientException('offline');
        return reply({'data': {
          'id': 'm1', 'client_id': body['client_id'], 'kind': 'message', 'direction': 'out', 'type': 'text', 'text': body['text'], 'data': <String, Object>{},
          'reactions': {'in': null, 'out': null}, 'status': 'queued', 'created_at': '2026-12-30T10:01:00Z'}}, 201);
      }
      return switch (path) {
        '/auth/me' => reply(me()),
        '/tenant/context' => reply(agent),
        '/tenant/conversations' => reply({'data': [chat(windowEnds: windowEnds)], 'meta': {'next': null}}),
        '/tenant/conversations/c1' => reply({'data': chat(windowEnds: windowEnds)}),
        '/tenant/conversations/c1/messages' => reply({'data': <Object>[], 'meta': {'next': null}}),
        '/tenant/inbox/summary' => reply({'data': {'mine': 1, 'unassigned': 0, 'all': 1, 'unread': 0, 'late': 0}}),
        '/tenant/dashboard' => reply(dashboard),
        _ => reply({'message': 'Not found.'}, 404),
      };
    });
    await tester.pumpWidget(VartaloApp(state));
    await state.start();
    state.live!.stop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sunita Rao'));
    await tester.pumpAndSettle();
    addTearDown(state.dispose);
    return posts;
  }

  testWidgets('a message that failed to leave is sent again with the same id', (tester) async {
    var online = false;
    final posts = await openChat(tester, windowEnds: DateTime.now().add(const Duration(hours: 3)), online: () => online);
    await tester.enterText(find.byType(EditableText), 'Yes, it is ready');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not sent'), findsOneWidget);
    online = true;
    await tester.tap(find.textContaining('Not sent'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not sent'), findsNothing);
    expect(find.text('Yes, it is ready'), findsOneWidget);
    expect(posts, hasLength(2));
    expect(posts[0]['client_id'], posts[1]['client_id']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refused change after the plan ends makes the app read-only', (tester) async {
    await openChat(tester, windowEnds: DateTime.now().add(const Duration(hours: 3)), online: () => true, planEnded: true);
    await tester.enterText(find.byType(EditableText), 'Hello');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('Check again'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('after 24 hours only a template can be sent', (tester) async {
    await openChat(tester, windowEnds: DateTime.now().subtract(const Duration(minutes: 1)), online: () => true);
    expect(find.text('Send a template'), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('a live chat has no 24 hours, and a closed Messenger chat gets no template', () {
    Conversation on(Map<String, Object?> channel, {required bool open}) =>
        Conversation({...chat(windowEnds: null), 'window_open': open, 'channel': {'id': 'n1', 'name': 'Web', 'address': null, 'status': 'connected', ...channel}});
    final web = on({'type': 'webchat', 'can': {'label': 'Live chat', 'text_max': 4096, 'sends': ['text'], 'accept': ['image/png'], 'reacts': false, 'quotes': true, 'first': null}}, open: true);
    expect((web.canWrite, web.channel.reacts, web.channel.first), (true, false, null));
    expect(on({'type': 'messenger'}, open: false).canWrite, false);
    // On WhatsApp the end time counts, whatever the flag said when the chat was loaded.
    expect(on({'type': 'whatsapp'}, open: true).canWrite, false);
  });
}
