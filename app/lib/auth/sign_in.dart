// Signing in on the app (ADR 0012, ADR 0029): Google the first time on a phone, then the offer to
// save a passkey, then the passkey on later sign-ins. The steps and words follow the web sign-in
// page (src/app/pages/SignInPage.tsx).
//
// On start: a stored token means signed in. Otherwise the app asks Android silently for a passkey
// (one made on the website works too, since both are for ankr.didi.build); if the phone has one,
// the fingerprint or face prompt shows straight away, as "Welcome back". With none, it shows the
// Google step.

import 'package:flutter/foundation.dart';

import 'auth_client.dart';
import 'credentials.dart';
import 'token_store.dart';

enum SignInStep {
  /// Looking for a stored token or a passkey; draws nothing yet.
  checking,

  /// Google, the first time on this phone.
  first,

  /// After Google: save a passkey for next time?
  passkey,

  /// A passkey prompt is showing.
  returning,

  /// Done: the app's screens take over.
  signedIn,
}

/// The words shown in place of a step's quiet line when something went wrong.
abstract final class SignInNotices {
  static const notAllowed =
      'That Google account isn’t the one Ankr is set up for.';
  static const expired = 'That took a little too long. Please try again.';
  static const googleCancelled = 'Google sign-in was cancelled.';
  static const googleFailed =
      'Google sign-in didn’t go through. Please try again.';
  static const passkeyFailed = 'That didn’t work. Try Google instead.';
  static const passkeyCancelled = 'Passkey sign-in was cancelled.';
  static const unreachable =
      'Sign-in isn’t reachable right now. Please try again soon.';
  static const passkeyNotSaved =
      'The passkey wasn’t saved. You can add one later.';
}

class SignInFlow extends ChangeNotifier {
  SignInFlow({
    required this._client,
    required this._credentials,
    required this._tokens,
  });

  final AuthClient _client;
  final Credentials _credentials;
  final TokenStore _tokens;

  SignInStep _step = SignInStep.checking;
  String? _notice;
  bool _busy = false;
  String? _token;

  SignInStep get step => _step;
  String? get notice => _notice;

  /// A request is running; buttons wait.
  bool get busy => _busy;

  /// The session token once signed in.
  String? get token => _token;

  void _show(SignInStep step, [String? notice]) {
    _step = step;
    _notice = notice;
    notifyListeners();
  }

  Future<T?> _guard<T>(Future<T> Function() work) async {
    if (_busy) return null;
    _busy = true;
    notifyListeners();
    try {
      return await work();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Decides the first step. Call once when the app opens.
  Future<void> start() async {
    final stored = await _tokens.read();
    if (stored != null) {
      _token = stored;
      _show(SignInStep.signedIn);
      return;
    }
    await _passkeySignIn(silent: true);
  }

  Future<void> _passkeySignIn({required bool silent}) async {
    try {
      final options = await _client.passkeyLoginOptions();
      if (!silent) _show(SignInStep.returning);
      final assertion = await _credentials.getPasskey(
        options.optionsJson,
        silent: silent,
      );
      _show(SignInStep.returning);
      await _signedIn(await _client.passkeyLogin(options.flow, assertion));
    } on CredentialException catch (error) {
      switch (error.problem) {
        case CredentialProblem.none when silent:
          _show(SignInStep.first);
        case CredentialProblem.cancelled:
          _show(
            silent ? SignInStep.first : SignInStep.returning,
            SignInNotices.passkeyCancelled,
          );
        case _:
          _show(SignInStep.first, silent ? null : SignInNotices.passkeyFailed);
      }
    } on AuthServerException catch (error) {
      _show(
        SignInStep.first,
        error.status == 0 || error.status >= 500
            ? SignInNotices.unreachable
            : SignInNotices.passkeyFailed,
      );
    }
  }

  Future<void> _signedIn(String token) async {
    await _tokens.write(token);
    _token = token;
    _show(SignInStep.signedIn);
  }

  /// "Continue with Google".
  Future<void> google() => _guard(() async {
    try {
      final options = await _client.googleOptions();
      final google = await _credentials.googleIdToken(
        clientId: options.clientId,
        nonce: options.nonce,
      );
      final answer = await _client.google(
        google.idToken,
        options.flow,
        pictureUrl: google.pictureUrl,
      );
      await _tokens.write(answer.token);
      _token = answer.token;
      _show(answer.hasPasskey ? SignInStep.signedIn : SignInStep.passkey);
    } on CredentialException catch (error) {
      _show(
        SignInStep.first,
        error.problem == CredentialProblem.cancelled
            ? SignInNotices.googleCancelled
            : SignInNotices.googleFailed,
      );
    } on AuthServerException catch (error) {
      _show(SignInStep.first, switch (error.code) {
        'not_allowed' => SignInNotices.notAllowed,
        'expired' => SignInNotices.expired,
        'offline' => SignInNotices.unreachable,
        _ when error.status >= 500 => SignInNotices.unreachable,
        _ => SignInNotices.googleFailed,
      });
    }
  });

  /// "Save passkey" after Google.
  Future<void> savePasskey() => _guard(() async {
    final token = _token;
    if (token == null) return;
    try {
      final options = await _client.passkeyRegisterOptions(token);
      final attestation = await _credentials.createPasskey(options.optionsJson);
      await _client.passkeyRegister(token, options.flow, attestation);
      _show(SignInStep.signedIn);
    } on CredentialException catch (error) {
      if (error.problem == CredentialProblem.cancelled) {
        _show(SignInStep.passkey);
      } else {
        _show(SignInStep.passkey, SignInNotices.passkeyNotSaved);
      }
    } on AuthServerException {
      _show(SignInStep.passkey, SignInNotices.passkeyNotSaved);
    }
  });

  /// "Not now" on the passkey offer.
  void notNow() => _show(SignInStep.signedIn);

  /// "Continue" on Welcome back: try the passkey again.
  Future<void> retryPasskey() => _guard(() => _passkeySignIn(silent: false));

  /// "Use Google instead".
  void useGoogle() => _show(SignInStep.first);

  /// The server no longer knows the token (a 401: expired, or signed out on another phone).
  Future<void> sessionEnded() async {
    _token = null;
    await _tokens.clear();
    _show(SignInStep.first);
  }

  /// Signs out: ends the server session (best effort) and forgets the token.
  Future<void> signOut() async {
    final token = _token;
    _token = null;
    await _tokens.clear();
    if (token != null) {
      try {
        await _client.signOut(token);
      } on AuthServerException {
        // The token is gone from the phone; the server session ends on its own in 30 days.
      }
    }
    _show(SignInStep.first);
  }
}
