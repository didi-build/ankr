// Fakes for the sign-in seam: the phone's account sheet and the Worker's /api/auth/app routes.

import 'dart:convert';

import 'package:ankr/auth/auth_client.dart';
import 'package:ankr/auth/credentials.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The account sheet, answering from fields; a [CredentialProblem] makes the call fail with it.
class FakeCredentials implements Credentials {
  Object google = 'google-id-token';
  Object passkey = '{"id":"cred"}';
  Object created = '{"id":"new"}';
  final calls = <String>[];

  String _answer(String call, Object value) {
    calls.add(call);
    if (value is CredentialProblem) throw CredentialException(value);
    return value as String;
  }

  @override
  Future<String> googleIdToken({
    required String clientId,
    required String nonce,
  }) async => _answer('google $clientId $nonce', google);

  @override
  Future<String> getPasskey(String requestJson, {bool silent = false}) async =>
      _answer(silent ? 'getPasskey silent' : 'getPasskey', passkey);

  @override
  Future<String> createPasskey(String requestJson) async =>
      _answer('createPasskey', created);
}

/// The Worker: each route answers `routes[path]` (a JSON body, bytes, or a `(status, body)` record).
class FakeServer {
  final routes = <String, Object>{
    '/api/auth/app/google/options': {
      'clientId': 'web-client',
      'nonce': 'n1',
      'flow': 'f-g',
    },
    '/api/auth/app/google': {'token': 'tok-google', 'hasPasskey': false},
    '/api/auth/app/passkey/login/options': {
      'options': {'challenge': 'c'},
      'flow': 'f-l',
    },
    '/api/auth/app/passkey/login/verify': {'token': 'tok-passkey'},
    '/api/auth/app/passkey/register/options': {
      'options': {'challenge': 'r'},
      'flow': 'f-r',
    },
    '/api/auth/app/passkey/register/verify': {'registered': true},
    '/api/auth/sign-out': {'signedIn': false},
  };
  final requests = <http.Request>[];
  bool offline = false;

  late final client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('no network');
    final route = routes[request.url.path];
    if (route == null) return http.Response('{"error":"not_found"}', 404);
    final (status, body) = route is (int, Object) ? route : (200, route);
    if (body is List<int>) return http.Response.bytes(body, status);
    return http.Response(jsonEncode(body), status);
  });

  AuthClient get auth => AuthClient(client, Uri.parse('https://ankr.test'));

  Map<String, dynamic> bodyOf(String path) =>
      jsonDecode(requests.lastWhere((r) => r.url.path == path).body)
          as Map<String, dynamic>;
}
