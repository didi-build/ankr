// Unit seam: SignInFlow against a fake account sheet and a fake Worker (no widgets, no platform).

import 'package:ankr/auth/credentials.dart';
import 'package:ankr/auth/sign_in.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  late FakeServer server;
  late FakeCredentials sheet;
  late MemoryTokenStore tokens;
  late SignInFlow flow;

  setUp(() {
    server = FakeServer();
    sheet = FakeCredentials();
    tokens = MemoryTokenStore();
    flow = SignInFlow(client: server.auth, credentials: sheet, tokens: tokens);
  });

  group('start', () {
    test('a stored token signs in without asking anything', () async {
      tokens.token = 'kept';
      await flow.start();
      expect(flow.step, SignInStep.signedIn);
      expect(flow.token, 'kept');
      expect(server.requests, isEmpty);
      expect(sheet.calls, isEmpty);
    });

    test(
      'a passkey on the phone signs in silently and stores the token',
      () async {
        await flow.start();
        expect(sheet.calls, ['getPasskey silent']);
        expect(flow.step, SignInStep.signedIn);
        expect(tokens.token, 'tok-passkey');
        expect(server.bodyOf('/api/auth/app/passkey/login/verify'), {
          'flow': 'f-l',
          'credential': {'id': 'cred'},
        });
      },
    );

    test('no passkey shows the Google step without a notice', () async {
      sheet.passkey = CredentialProblem.none;
      await flow.start();
      expect(flow.step, SignInStep.first);
      expect(flow.notice, isNull);
    });

    test(
      'offline shows the Google step and says sign-in is unreachable',
      () async {
        server.offline = true;
        await flow.start();
        expect(flow.step, SignInStep.first);
        expect(flow.notice, SignInNotices.unreachable);
      },
    );
  });

  group('Google', () {
    setUp(() => sheet.passkey = CredentialProblem.none);

    test('the first time offers a passkey and keeps the token', () async {
      await flow.start();
      await flow.google();
      expect(sheet.calls.last, 'google web-client n1');
      expect(server.bodyOf('/api/auth/app/google'), {
        'idToken': 'google-id-token',
        'flow': 'f-g',
      });
      expect(flow.step, SignInStep.passkey);
      expect(tokens.token, 'tok-google');
    });

    test('passes on the phone\'s account photo when it has one', () async {
      sheet.googlePicture = 'https://lh3.googleusercontent.com/a/me';
      await flow.start();
      await flow.google();
      expect(server.bodyOf('/api/auth/app/google'), {
        'idToken': 'google-id-token',
        'flow': 'f-g',
        'pictureUrl': 'https://lh3.googleusercontent.com/a/me',
      });
    });

    test('with a passkey already saved, goes straight in', () async {
      server.routes['/api/auth/app/google'] = {
        'token': 't',
        'hasPasskey': true,
      };
      await flow.google();
      expect(flow.step, SignInStep.signedIn);
    });

    test('another Google account is turned away with its own words', () async {
      server.routes['/api/auth/app/google'] = (403, {'error': 'not_allowed'});
      await flow.google();
      expect(flow.step, SignInStep.first);
      expect(flow.notice, SignInNotices.notAllowed);
      expect(tokens.token, isNull);
    });

    test('closing the sheet says it was cancelled', () async {
      sheet.google = CredentialProblem.cancelled;
      await flow.google();
      expect(flow.notice, SignInNotices.googleCancelled);
    });

    test('a slow sign-in says to try again', () async {
      server.routes['/api/auth/app/google'] = (400, {'error': 'expired'});
      await flow.google();
      expect(flow.notice, SignInNotices.expired);
    });
  });

  group('passkey offer', () {
    setUp(() async {
      sheet.passkey = CredentialProblem.none;
      await flow.google();
    });

    test('Save passkey registers it with the bearer token', () async {
      await flow.savePasskey();
      final verify = server.requests.last;
      expect(verify.url.path, '/api/auth/app/passkey/register/verify');
      expect(verify.headers['authorization'], 'Bearer tok-google');
      expect(server.bodyOf(verify.url.path)['flow'], 'f-r');
      expect(flow.step, SignInStep.signedIn);
    });

    test('a failed save stays on the offer with a notice', () async {
      sheet.created = CredentialProblem.failed;
      await flow.savePasskey();
      expect(flow.step, SignInStep.passkey);
      expect(flow.notice, SignInNotices.passkeyNotSaved);
    });

    test('Not now goes in without a passkey', () {
      flow.notNow();
      expect(flow.step, SignInStep.signedIn);
    });
  });

  test(
    'Welcome back: Continue shows the prompt again, Use Google goes back',
    () async {
      sheet.passkey = CredentialProblem.cancelled;
      await flow.start();
      expect(flow.step, SignInStep.first);
      expect(flow.notice, SignInNotices.passkeyCancelled);

      sheet.passkey = '{"id":"cred"}';
      await flow.retryPasskey();
      expect(sheet.calls.last, 'getPasskey');
      expect(flow.step, SignInStep.signedIn);

      flow.useGoogle();
      expect(flow.step, SignInStep.first);
    },
  );

  test('sign out forgets the token and ends the server session', () async {
    tokens.token = 'kept';
    await flow.start();
    await flow.signOut();
    expect(tokens.token, isNull);
    expect(flow.step, SignInStep.first);
    expect(server.requests.single.headers['authorization'], 'Bearer kept');
  });
}
