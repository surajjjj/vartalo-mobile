import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status = 0, this.fields = const {}});

  final String code;
  final String message;
  final int status;
  final Map<String, String> fields;

  @override
  String toString() => 'ApiException($status, $code)';
}

/// Talks to /api/v1 with a bearer token. See docs/API_DOCUMENTATION.md in the platform code.
class Api {
  Api({required this.server, this.token, http.Client? client}) : _client = client ?? http.Client();

  final String server;
  final http.Client _client;
  String? token;
  String? tenantId;

  /// Called when the server no longer accepts the token.
  void Function()? onSessionEnded;

  /// Called when a change is refused because the organization's plan is over.
  void Function()? onPlanEnded;

  static const _timeout = Duration(seconds: 20);

  Future<Json> get(String path, [Map<String, String> query = const {}]) => _send('GET', path, query: query);
  Future<Json> post(String path, [Json body = const {}]) => _send('POST', path, body: body);

  /// For the AI, which may think for almost a minute.
  Future<Json> ask(String path, Json body) => _send('POST', path, body: body, timeout: const Duration(seconds: 75));
  Future<Json> put(String path, Json body) => _send('PUT', path, body: body);
  Future<Json> patch(String path, Json body) => _send('PATCH', path, body: body);
  Future<Json> delete(String path) => _send('DELETE', path);

  Future<Json> upload(String path, String name, List<int> bytes) =>
      _run(path, (uri) => http.MultipartRequest('POST', uri)..files.add(http.MultipartFile.fromBytes('file', bytes, filename: name)), timeout: const Duration(minutes: 3));

  Future<Json> _send(String method, String path, {Json? body, Map<String, String> query = const {}, Duration timeout = _timeout}) => _run(path, timeout: timeout, (uri) {
        final request = http.Request(method, query.isEmpty ? uri : uri.replace(queryParameters: query));
        if (body != null) {
          request.headers['Content-Type'] = 'application/json';
          request.body = jsonEncode(body);
        }
        return request;
      });

  Future<Json> _run(String path, http.BaseRequest Function(Uri) make, {Duration timeout = _timeout}) async {
    final sentToken = token;
    final http.Response response;
    try {
      final request = make(Uri.parse('$server/api/v1$path'))
        ..followRedirects = false
        ..headers['Accept'] = 'application/json';
      if (sentToken != null) request.headers['Authorization'] = 'Bearer $sentToken';
      if (tenantId != null && path.startsWith('/tenant/')) request.headers['X-Tenant-ID'] = tenantId!;
      response = await http.Response.fromStream(await _client.send(request).timeout(timeout)).timeout(timeout);
    } on Exception {
      throw ApiException('network', 'Could not reach the server.');
    }
    if (response.statusCode == 204) return {};

    Object? data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      data = null;
    }
    final json = data is Json ? data : null;
    if (response.statusCode >= 200 && response.statusCode < 300 && json != null) return json;

    final status = response.statusCode;
    if (status == 401 && sentToken != null) {
      // A late answer for an old token must not end a newer login.
      if (sentToken == token) onSessionEnded?.call();
      throw ApiException('session_ended', 'Your login has ended.', status: status);
    }
    if (json?['code'] == 'plan_ended') onPlanEnded?.call();
    final errors = json?['errors'];
    throw ApiException(
      json?['code'] as String? ?? (json == null || (status >= 500 && status != 503) ? 'server' : 'http_$status'),
      json?['message'] as String? ?? 'Something went wrong.',
      status: status,
      fields: {
        if (errors is Json)
          for (final e in errors.entries)
            if (e.value is List && (e.value as List).isNotEmpty) e.key: '${(e.value as List).first}',
      },
    );
  }

  void close() => _client.close();
}
