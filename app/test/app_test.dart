// Widget seam: the app opens on sign-in, then on Today once signed in, in the Rhythm look.

import 'package:ankr/auth/credentials.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/main.dart';
import 'package:ankr/theme/rhythm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('opens on sign-in, then the Today page after Google', (
    tester,
  ) async {
    final server = FakeServer();
    final sheet = FakeCredentials()..passkey = CredentialProblem.none;
    final services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: sheet,
      tokens: MemoryTokenStore(),
      // No phone here: no nudge link to take.
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    server.routes['/api/auth/app/google'] = {'token': 't', 'hasPasskey': true};

    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await tester.runAsync(services.start);
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.tap(find.text('Continue with Google'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    // No day from the (fake) server: Today says it can't reach Ankr, in the Rhythm look.
    expect(find.text('Can’t reach Ankr'), findsOneWidget);
    final theme = Theme.of(tester.element(find.text('Can’t reach Ankr')));
    expect(theme.scaffoldBackgroundColor, RhythmColors.ground);
    expect(theme.textTheme.bodyMedium?.fontFamily, RhythmType.family);
  });

  testWidgets('the splash words use the app\'s text style, with no underline', (
    tester,
  ) async {
    final services = AppServices(
      client: FakeServer().client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore(),
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await tester.pumpWidget(AnkrApp(services: services));
    await tester.pump(const Duration(milliseconds: 100));
    for (final words in ['Ankr', 'Anchor your day']) {
      final text = tester.widget<RichText>(
        find.descendant(of: find.text(words), matching: find.byType(RichText)),
      );
      expect(text.text.style?.decoration, TextDecoration.none, reason: words);
      expect(text.text.style?.fontFamily, RhythmType.family, reason: words);
    }
    // Let the splash finish so no timers are left.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 20),
    );
  });
}
