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
}
