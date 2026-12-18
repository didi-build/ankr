// Fakes for the sign-in seam: the phone's account sheet and the Worker's /api/auth/app routes.

import 'dart:convert';

import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/alarms/speed_meter.dart';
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

  /// The account photo the phone reports beside the token.
  String? googlePicture;

  @override
  Future<GoogleCredential> googleIdToken({
    required String clientId,
    required String nonce,
  }) async => (
    idToken: _answer('google $clientId $nonce', google),
    pictureUrl: googlePicture,
  );

  @override
  Future<String> getPasskey(String requestJson, {bool silent = false}) async =>
      _answer(silent ? 'getPasskey silent' : 'getPasskey', passkey);

  @override
  Future<String> createPasskey(String requestJson) async =>
      _answer('createPasskey', created);
}

/// The Worker: each route answers `routes['METHOD path']` or else `routes[path]` (a JSON body, bytes,
/// or a `(status, body)` record), with `headers[path]` if any.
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
  final headers = <String, Map<String, String>>{};
  final requests = <http.Request>[];
  bool offline = false;

  late final client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('no network');
    final route =
        routes['${request.method} ${request.url.path}'] ??
        routes[request.url.path];
    if (route == null) return http.Response('{"error":"not_found"}', 404);
    final (status, body) = route is (int, Object) ? route : (200, route);
    final extra = headers[request.url.path] ?? const <String, String>{};
    if (body is List<int>) {
      return http.Response.bytes(body, status, headers: extra);
    }
    return http.Response(jsonEncode(body), status, headers: extra);
  });

  AuthClient get auth => AuthClient(client, Uri.parse('https://ankr.test'));

  Map<String, dynamic> bodyOf(String path) =>
      jsonDecode(requests.lastWhere((r) => r.url.path == path).body)
          as Map<String, dynamic>;
}

/// The phone's alarms, as My rhythm and the Account sheet ask them (AlarmsChannel.kt).
class FakePhoneAlarms implements PhoneAlarms {
  FakePhoneAlarms({this.allowed, this.appVersion});

  /// What Android allows; null plays "not on a phone".
  PhonePerms? allowed;
  String? appVersion;
  final asked = <AlertChannel>[];
  int testNudges = 0;
  int devLogs = 0;

  @override
  Future<PhonePerms?> perms() async => allowed;

  @override
  Future<void> ask(AlertChannel channel) async => asked.add(channel);

  @override
  Future<void> testNudge() async => testNudges++;

  @override
  Future<void> openDevLog() async => devLogs++;

  @override
  Future<String?> version() async => appVersion;

  int opens = 0;
  final reported = <FrameStats>[];

  @override
  Future<void> opened() async => opens++;

  @override
  Future<void> frames(FrameStats stats) async => reported.add(stats);
}
