// Widget seam: the app opens on sign-in, then on the frame once signed in, in the Rhythm look.

import 'package:ankr/auth/credentials.dart';
import 'package:ankr/auth/sign_in.dart';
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
    final flow = SignInFlow(
      client: server.auth,
      credentials: sheet,
      tokens: MemoryTokenStore(),
    );
    server.routes['/api/auth/app/google'] = {'token': 't', 'hasPasskey': true};

    await tester.pumpWidget(AnkrApp(signIn: flow, splash: false));
    await tester.runAsync(flow.start);
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.tap(find.text('Continue with Google'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('TODAY'), findsOneWidget);
    final theme = Theme.of(tester.element(find.text('TODAY')));
    expect(theme.scaffoldBackgroundColor, RhythmColors.ground);
    expect(theme.textTheme.bodyMedium?.fontFamily, RhythmType.family);
  });
}
