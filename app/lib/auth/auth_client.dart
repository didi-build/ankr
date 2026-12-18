// The Worker's sign-in routes for the app (src/worker/auth-routes.ts, "The Flutter app"). Each
// method is one request; the flow value from an options call goes back with its verify call.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// The server answered with an error (`{ error }`), or not at all.
class AuthServerException implements Exception {
  const AuthServerException(this.status, this.code);

  /// The HTTP status; 0 when the request never got an answer.
  final int status;
  final String code;

  @override
  String toString() => 'AuthServerException($status, $code)';
}

typedef Json = Map<String, dynamic>;

class AuthClient {
  AuthClient(this._http, this.baseUrl);

  final http.Client _http;
  final Uri baseUrl;

  Future<Json> _post(String path, [Json body = const {}, String? token]) async {
    final http.Response answer;
    try {
      answer = await _http.post(
        baseUrl.resolve(path),
        headers: {
          'content-type': 'application/json',
          if (token != null) 'authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
    } on Exception {
      throw const AuthServerException(0, 'offline');
    }
    Json decoded;
    try {
      decoded = jsonDecode(answer.body) as Json;
    } on Object {
      decoded = const {};
    }
    if (answer.statusCode >= 400) {
      throw AuthServerException(
        answer.statusCode,
        decoded['error'] as String? ?? 'error',
      );
    }
    return decoded;
  }

  /// `{ clientId, nonce, flow }` for Google's account sheet.
  Future<({String clientId, String nonce, String flow})> googleOptions() async {
    final j = await _post('/api/auth/app/google/options');
    return (
      clientId: j['clientId'] as String,
      nonce: j['nonce'] as String,
      flow: j['flow'] as String,
    );
  }

  /// Trades a Google ID token for a session token. [pictureUrl] is the account's photo as the
  /// phone knows it; the server keeps it only when the token carries none.
  Future<({String token, bool hasPasskey})> google(
    String idToken,
    String flow, {
    String? pictureUrl,
  }) async {
    final j = await _post('/api/auth/app/google', {
      'idToken': idToken,
      'flow': flow,
      'pictureUrl': ?pictureUrl,
    });
    return (token: j['token'] as String, hasPasskey: j['hasPasskey'] as bool);
  }

  /// WebAuthn request options (as JSON text) and their flow.
  Future<({String optionsJson, String flow})> passkeyLoginOptions() async {
    final j = await _post('/api/auth/app/passkey/login/options');
    return (optionsJson: jsonEncode(j['options']), flow: j['flow'] as String);
  }

  /// Trades a passkey assertion for a session token.
  Future<String> passkeyLogin(String flow, String credentialJson) async {
    final j = await _post('/api/auth/app/passkey/login/verify', {
      'flow': flow,
      'credential': jsonDecode(credentialJson),
    });
    return j['token'] as String;
  }

  /// WebAuthn creation options (as JSON text) for the signed-in user, and their flow.
  Future<({String optionsJson, String flow})> passkeyRegisterOptions(
    String token,
  ) async {
    final j = await _post(
      '/api/auth/app/passkey/register/options',
      const {},
      token,
    );
    return (optionsJson: jsonEncode(j['options']), flow: j['flow'] as String);
  }

  /// Stores the passkey the phone made.
  Future<void> passkeyRegister(
    String token,
    String flow,
    String credentialJson,
  ) async {
    await _post('/api/auth/app/passkey/register/verify', {
      'flow': flow,
      'credential': jsonDecode(credentialJson),
    }, token);
  }

  /// Ends the session on the server. Passkeys stay.
  Future<void> signOut(String token) async {
    await _post('/api/auth/sign-out', const {}, token);
  }
}
