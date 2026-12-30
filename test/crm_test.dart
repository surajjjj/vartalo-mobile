import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vartalo/crm_models.dart';
import 'package:vartalo/main.dart';
import 'package:vartalo/push.dart';
import 'package:vartalo/screens/chat.dart';
import 'package:vartalo/screens/deals.dart';
import 'package:vartalo/screens/shell.dart';
import 'package:vartalo/state.dart';
import 'package:vartalo/strings.dart';

import 'app_test.dart' show dashboard, make, me, reply;
import 'inbox_test.dart' show chat;

Map<String, Object?> context(String id, List<String> rights) => {
      'data': {
        'id': id, 'name': 'Company $id', 'permissions': rights, 'plan': 'Growth', 'announcements': <Object>[],
        'available': true, 'numbers': 1, 'realtime': {'key': 'k', 'path': '/ws', 'channel': 'private-tenant.$id'},
      },
    };

const all = ['inbox.view', 'inbox.reply', 'crm.view', 'tickets.view', 'ai.approve'];

void main() {
  test('amounts are kept in paise, without rounding', () {
    expect(minorOf('25000'), 2500000);
    expect(minorOf('25000.5'), 2500050);
    expect(minorOf('0.07'), 7);
    for (final bad in ['1,000', '-5', '1.234', 'abc', '.5', '1.']) {
      expect(minorOf(bad), isNull, reason: bad);
    }
  });

  test('history is told in Hindi, and unknown sentences stay as they are', () {
    addTearDown(() => lang = 'en');
    lang = 'hi';
    Activity event(Map<String, Object?> data, String body) => Activity({'id': 'a', 'kind': 'event', 'body': body, 'user_name': null, 'data': data, 'deal': null, 'occurred_at': '2026-12-30T10:00:00Z'});
    expect(event({'type': 'lead_status', 'from': 'new', 'to': 'contacted'}, 'x').text, 'लीड की हालत: नई से बात हुई');
    expect(event({'type': 'task_done'}, 'Done: Call back').text, 'काम पूरा: Call back');
    expect(event({'type': 'ticket'}, 'Ticket #4: Broken').text, 'टिकट #4: Broken');
    expect(event({'type': 'new_kind'}, 'Something new').text, 'Something new');
  });

  test('only complete notifications can be opened', () {
    expect(pushTarget({'about': 'chat', 'id': 'c1', 'tenant_id': 't1'}), (about: 'chat', id: 'c1', tenant: 't1'));
    expect(pushTarget({'about': 'chat', 'id': 'c1'}), isNull);
    expect(pushTarget({'about': 'advert', 'id': 'c1', 'tenant_id': 't1'}), isNull);
  });

  Future<(AppState, List<(String, Object?)>)> open(WidgetTester tester, {List<String> rights = all}) async {
    final sent = <(String, Object?)>[];
    var waiting = true;
    final state = await make((r) async {
      final path = r.url.path.replaceFirst('/api/v1', '');
      if (r.method != 'GET') {
        sent.add((path, jsonDecode(r.body)));
        waiting = false;
      }
      return switch (path) {
        '/auth/me' => reply(me(organizations: [for (final id in ['t1', 't2']) {'id': id, 'name': 'Company $id', 'status': 'active'}])),
        '/tenant/context' => reply(context(r.headers['X-Tenant-ID']!, rights)),
        '/tenant/conversations/c1' => reply({'data': chat(windowEnds: DateTime.now().add(const Duration(hours: 3)))}),
        '/tenant/ai/chats/c1' => reply({'data': {'state': 'active', 'agent': {'id': 'g1', 'name': 'Asha'}, 'agents': <Object>[], 'approvals': [
          if (waiting) {'id': 'p1', 'status': 'waiting', 'agent': 'Asha', 'action': {'id': 'x', 'name': 'cancel_order'}, 'arguments': {'order_number': '4711'}},
        ]}}),
        '/tenant/dashboard' => reply(dashboard),
        '/tenant/inbox/summary' => reply({'data': {'mine': 0, 'unassigned': 0, 'all': 0, 'unread': 0, 'late': 0}}),
        '/tenant/crm/tasks/summary' => reply({'data': {'today': 0, 'overdue': 0, 'upcoming': 0}}),
        '/tenant/tickets/summary' => reply({'data': {'mine': 0, 'free': 0, 'late': 0, 'open': 0}}),
        '/tenant/conversations' || '/tenant/conversations/c1/messages' || '/tenant/tickets' || '/tenant/crm/tasks' || '/tenant/crm/contacts' => reply({'data': <Object>[], 'meta': {'next': null, 'page': 1, 'pages': 1, 'total': 0}}),
        _ => reply(<String, Object>{}),
      };
    });
    state.push = Push(state);
    await tester.pumpWidget(VartaloApp(state));
    await state.start();
    state.live?.stop();
    await tester.pumpAndSettle();
    addTearDown(state.dispose);
    return (state, sent);
  }

  testWidgets('tabs follow the rights', (tester) async {
    await open(tester, rights: ['crm.view']);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Chats'), findsNothing);
    expect(find.text('Tickets'), findsNothing);
    expect(find.text('Me'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on a notification opens the chat, in the right organization', (tester) async {
    final (state, _) = await open(tester);
    expect(state.tenant!.id, 't1');
    state.push!.tapped.value = (about: 'chat', id: 'c1', tenant: 't2');
    await tester.pumpAndSettle();
    state.live?.stop();
    await tester.pumpAndSettle();
    expect(state.tenant!.id, 't2');
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(state.push!.tapped.value, isNull);

    state.push!.tapped.value = (about: 'task', id: 'x', tenant: 't2');
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsNothing);
    expect(state.tab, 'tasks');

    // A company this person has left.
    state.push!.tapped.value = (about: 'chat', id: 'c1', tenant: 'gone');
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.byType(Shell), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the AI asks a person before it does something', (tester) async {
    final (state, sent) = await open(tester);
    state.push!.tapped.value = (about: 'chat', id: 'c1', tenant: 't1');
    await tester.pumpAndSettle();
    expect(find.textContaining('cancel order'), findsOneWidget);
    expect(find.textContaining('4711'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(sent.last.$1, '/tenant/ai/approvals/p1');
    expect(sent.last.$2, {'allow': true});
    expect(find.text('Allow'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
