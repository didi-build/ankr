// Seam: AppServices wiring, with fakes for the account sheet and the Worker. A 401 from a data
// request must send the app back to sign-in and forget what the phone kept.

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/sign_in.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/api.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/data/queries.dart';
import 'package:ankr/links/app_links.dart';
import 'package:ankr/shell/routes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  // The phone's link channel is listened to at start (a channel needs the binding).
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late MemoryTokenStore tokens;
  late MemoryAnswerStore answers;
  late AppServices services;
  String? phoneLink;
  VoidCallback? linkChanged;

  setUp(() {
    phoneLink = null;
    linkChanged = null;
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
      takeLink: () async {
        final link = phoneLink;
        phoneLink = null;
        return link;
      },
      listenLinks: (changed) => linkChanged = changed,
    );
  });

  test('a nudge link the app opened with waits for the shell', () async {
    phoneLink = 'ankr://app/add';
    await services.start();
    expect(services.links.take(), const AppLink(AppPage.add));
    expect(services.links.take(), isNull, reason: 'a link opens its page once');
  });

  test(
    'a link that comes while the app runs is taken when the phone says so',
    () async {
      await services.start();
      expect(services.links.hasLink, isFalse);
      phoneLink = 'ankr://app/?bed=2026-12-17';
      linkChanged!();
      await Future<void>.delayed(Duration.zero);
      expect(
        services.links.take(),
        const AppLink(AppPage.today, bedDay: '2026-12-17'),
      );
    },
  );

  test('the open time and frame counts go to the phone', () async {
    final phone = FakePhoneAlarms();
    final withPhone = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: tokens,
      answers: answers,
      takeLink: () async => null,
      listenLinks: (_) {},
      phoneAlarms: phone,
    );
    withPhone.firstScreenShown();
    withPhone.speed
      ..addFrame(5000)
      ..addFrame(30000);
    withPhone.paused();
    await Future<void>.delayed(Duration.zero);
    expect(phone.opens, 1);
    expect(phone.reported, [(frames: 2, slow: 1, worstMs: 30)]);
  });

  test('Going to bed from a nudge closes the day through the outbox', () async {
    await services.start();
    services.linkOpened(const AppLink(AppPage.today, bedDay: '2026-12-17'));
    await Future<void>.delayed(Duration.zero);
    final outbox = services.outbox;
    expect(
      [
        ...outbox.items,
        ...outbox.delivered,
      ].whereType<CloseDayItem>().map((item) => item.day),
      contains('2026-12-17'),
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
