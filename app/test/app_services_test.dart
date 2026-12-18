// Seam: AppServices wiring, with fakes for the account sheet and the Worker. A 401 from a data
// request must send the app back to sign-in and forget what the phone kept.

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/sign_in.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/api.dart';
import 'package:ankr/data/queries.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  late FakeServer server;
  late MemoryTokenStore tokens;
  late MemoryAnswerStore answers;
  late AppServices services;

  setUp(() {
    server = FakeServer();
    tokens = MemoryTokenStore()..token = 'kept';
    answers = MemoryAnswerStore()
      ..answers['settings'] = (
        json: '{"tz":null,"dayCutoffMinutes":240,"alerts":{}}',
        fetchedAt: 1,
      );
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: tokens,
      answers: answers,
    );
  });

  test('opens signed in with the kept answers already there', () async {
    await services.start();
    expect(services.signIn.step, SignInStep.signedIn);
    expect(
      services.cache.peek(settingsQuery(services.api)).data?.dayCutoffMinutes,
      240,
    );
  });

  test(
    'a 401 goes back to sign-in and forgets the token and answers',
    () async {
      await services.start();
      server.routes['/api/settings'] = (401, {'error': 'signed_out'});
      await expectLater(
        services.cache.load(settingsQuery(services.api)),
        throwsA(isA<SignedOutException>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(services.signIn.step, SignInStep.first);
      expect(tokens.token, isNull);
      expect(answers.answers, isEmpty);
    },
  );

  test('sign out forgets the answers too', () async {
    await services.start();
    await services.signOut();
    expect(answers.answers, isEmpty);
    expect(services.signIn.step, SignInStep.first);
  });

  test(
    'a log saved while signed out of the server is sent after signing in again',
    () async {
      await services.start();
      server.routes['/api/entries/x'] = {};
      tokens.token = null;
      await services.signIn.sessionEnded();
      final id = await services.outbox.saveLog(startedAt: 5, tz: 'UTC');
      await services.outbox.flush();
      expect(services.outbox.waiting, 1);

      server.routes['/api/entries/$id'] = {'id': id};
      server.routes['/api/auth/app/google'] = {
        'token': 'again',
        'hasPasskey': true,
      };
      await services.signIn.google();
      await services.outbox.flush();
      expect(services.outbox.waiting, 0);
      expect(
        server.requests
            .where((r) => r.url.path == '/api/entries/$id')
            .last
            .headers['authorization'],
        'Bearer again',
      );
    },
  );
}
