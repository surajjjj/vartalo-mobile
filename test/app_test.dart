import 'dart:convert';

import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vartalo/api.dart';
import 'package:vartalo/main.dart';
import 'package:vartalo/state.dart';
import 'package:vartalo/strings.dart';

class MemoryTokens implements TokenStore {
  MemoryTokens([this.value]);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? token) async => value = token;
}

http.Response reply(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

Map<String, Object?> me({bool verified = true, List<Object> organizations = const [{'id': 't1', 'name': 'Sharma Traders', 'status': 'active'}]}) =>
    {'data': {'id': 'u1', 'name': 'Asha', 'email': 'asha@example.com', 'email_verified': verified, 'mfa_enabled': true, 'organizations': organizations}};

const agent = {
  'data': {'id': 't1', 'name': 'Sharma Traders', 'permissions': ['organization.view', 'members.view'], 'plan': 'Growth', 'announcements': <Object>[]},
};
const dashboard = {'data': {'members': 2, 'pending_invitations': 0, 'teams': 1, 'workspaces': 1, 'profile_complete': true}};

Future<AppState> make(Future<http.Response> Function(http.Request) server, {MemoryTokens? tokens}) async {
  SharedPreferences.setMockInitialValues({'lang': 'en'});
  await initializeDateFormatting();
  return AppState(
    prefs: await SharedPreferences.getInstance(),
    tokens: tokens ?? MemoryTokens('old-token'),
    makeApi: (_) => Api(server: 'https://crm.example.com', client: MockClient(server)),
  );
}

void main() {
  test('server addresses must be https, except on the local network', () {
    expect(cleanServer('crm.example.com/'), 'https://crm.example.com');
    expect(cleanServer('https://crm.example.com:8443/login'), 'https://crm.example.com:8443');
    expect(cleanServer('http://192.168.1.5:8080'), 'http://192.168.1.5:8080');
    for (final bad in ['http://crm.example.com', 'http://10.evil.example', 'ftp://x.example', 'https://user@x.example', ' ', 'http://192.168.1.5.evil.example']) {
      expect(cleanServer(bad), isNull, reason: bad);
    }
  });

  test('the tenant header goes only to tenant routes, and the token to all', () async {
    final seen = <String, Map<String, String>>{};
    final state = await make((r) async {
      seen[r.url.path] = r.headers;
      return reply(r.url.path.endsWith('/me') ? me() : agent);
    });
    await state.start();
    expect(state.stage, Stage.ready);
    expect(seen['/api/v1/auth/me']!['Authorization'], 'Bearer old-token');
    expect(seen['/api/v1/auth/me']!.containsKey('X-Tenant-ID'), isFalse);
    expect(seen['/api/v1/tenant/context']!['X-Tenant-ID'], 't1');
  });

  test('an ended token logs out and is deleted from the phone', () async {
    final tokens = MemoryTokens('old-token');
    final state = await make((_) async => reply({'message': 'Unauthenticated.'}, 401), tokens: tokens);
    await state.start();
    expect(state.stage, Stage.loggedOut);
    expect(state.notice, isNotNull);
    expect(tokens.value, isNull);
  });

  test('no network at start keeps the login', () async {
    final tokens = MemoryTokens('old-token');
    final state = await make((_) async => throw http.ClientException('offline'), tokens: tokens);
    await state.start();
    expect(state.stage, Stage.blocked);
    expect(state.problem!.code, 'network');
    expect(tokens.value, 'old-token');
  });

  test('a page from a proxy instead of JSON is an error, not a success', () async {
    final api = Api(server: 'https://crm.example.com', client: MockClient((_) async => http.Response('<html>', 200)));
    await expectLater(api.get('/auth/me'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'server')));
  });

  test('Hindi covers errors and validation', () {
    lang = 'hi';
    expect(errorText(ApiException('last_owner', 'x')), contains('मालिक'));
    expect(errorText(ApiException('something_new', 'Server text')), 'Server text');
    expect(fieldText('email', 'The email field must be a valid email address.'), 'सही ईमेल पता लिखें।');
    expect(invitedRole('Support Agent'), 'सपोर्ट एजेंट');
    lang = 'en';
  });

  testWidgets('people see only the tabs their role allows', (tester) async {
    final state = await make((r) async => reply(r.url.path.endsWith('/me') ? me() : r.url.path.endsWith('/context') ? agent : dashboard));
    await tester.pumpWidget(VartaloApp(state));
    await state.start();
    await tester.pumpAndSettle();
    expect(find.text('Sharma Traders'), findsOneWidget);
    expect(find.text('Staff'), findsWidgets);
    expect(find.text('Teams'), findsOneWidget, reason: 'the count on the home page, but no tab');
    expect(find.text('Plan'), findsNothing);
  });

  testWidgets('an unconfirmed email explains what to do', (tester) async {
    final state = await make((_) async => reply(me(verified: false)));
    await tester.pumpWidget(VartaloApp(state));
    await state.start();
    await tester.pumpAndSettle();
    expect(find.text('Confirm your email first'), findsOneWidget);
  });

  testWidgets('login asks for the code when two-step verification is on', (tester) async {
    final bodies = <Map<String, dynamic>>[];
    final tokens = MemoryTokens();
    final state = await make(tokens: tokens, (r) async {
      if (r.url.path.endsWith('/auth/token')) {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        bodies.add(body);
        return body['code'] == null ? reply({'message': 'Enter the code.', 'code': 'mfa_required'}, 401) : reply({'data': {'token': 'new-token'}});
      }
      return reply(r.url.path.endsWith('/me') ? me() : r.url.path.endsWith('/context') ? agent : dashboard);
    });
    await tester.pumpWidget(VartaloApp(state));
    await state.start();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'asha@example.com');
    await tester.enterText(find.byType(EditableText).last, 'secret-pass-1');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your security code'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '123456');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(bodies.last['code'], '123456');
    expect(tokens.value, 'new-token');
    expect(state.stage, Stage.ready);
  });
}
