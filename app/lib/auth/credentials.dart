// Android's account sheet (Credential Manager), behind an interface so sign-in is tested with a
// fake. The real one talks to CredentialsChannel.kt over a method channel (ADR 0029, decision 4):
// Google's ID token for Ankr's web client, and passkeys for ankr.didi.build in WebAuthn JSON.

import 'dart:convert';

import 'package:flutter/services.dart';

/// What Google's account sheet gives: the ID token, and the account's photo address as the phone
/// knows it. The photo is a fallback for tokens without a `picture` claim (some Workspace accounts).
typedef GoogleCredential = ({String idToken, String? pictureUrl});

/// Why the account sheet gave no credential.
enum CredentialProblem {
  /// The person closed the sheet.
  cancelled,

  /// No matching credential on this phone (no passkey yet, or no Google account).
  none,

  /// Anything else: Play services missing, a setup error, a network failure.
  failed,
}

class CredentialException implements Exception {
  const CredentialException(this.problem, [this.detail]);

  final CredentialProblem problem;

  /// A developer-facing reason, never shown on screen.
  final String? detail;

  @override
  String toString() => 'CredentialException(${problem.name}, $detail)';
}

abstract interface class Credentials {
  /// A Google ID token for [clientId], carrying [nonce]. Shows Google's account sheet.
  Future<GoogleCredential> googleIdToken({
    required String clientId,
    required String nonce,
  });

  /// Signs [requestJson] (WebAuthn request options) with a passkey; answers the assertion JSON.
  /// With [silent], shows nothing and fails with [CredentialProblem.none] when no passkey is
  /// ready on the phone.
  Future<String> getPasskey(String requestJson, {bool silent = false});

  /// Makes a passkey for [requestJson] (WebAuthn creation options); answers the attestation JSON.
  Future<String> createPasskey(String requestJson);
}

/// The phone's Credential Manager, through CredentialsChannel.kt.
class PlatformCredentials implements Credentials {
  const PlatformCredentials();

  static const _channel = MethodChannel('build.didi.ankr/credentials');

  Future<String> _call(String method, Map<String, Object?> arguments) async {
    try {
      final answer = await _channel.invokeMethod<String>(method, arguments);
      if (answer == null) {
        throw const CredentialException(CredentialProblem.failed);
      }
      return answer;
    } on PlatformException catch (error) {
      final problem = switch (error.code) {
        'cancelled' => CredentialProblem.cancelled,
        'none' => CredentialProblem.none,
        _ => CredentialProblem.failed,
      };
      throw CredentialException(problem, error.message);
    }
  }

  @override
  Future<GoogleCredential> googleIdToken({
    required String clientId,
    required String nonce,
  }) async {
    final answer = await _call('googleIdToken', {
      'clientId': clientId,
      'nonce': nonce,
    });
    final j = jsonDecode(answer) as Map<String, Object?>;
    return (
      idToken: j['idToken'] as String,
      pictureUrl: j['pictureUrl'] as String?,
    );
  }

  @override
  Future<String> getPasskey(String requestJson, {bool silent = false}) =>
      _call('getPasskey', {'requestJson': requestJson, 'silent': silent});

  @override
  Future<String> createPasskey(String requestJson) =>
      _call('createPasskey', {'requestJson': requestJson});
}
