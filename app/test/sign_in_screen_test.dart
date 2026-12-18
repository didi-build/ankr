// Widget seam: each sign-in step draws the web page's words and wires its buttons.

import 'package:ankr/auth/sign_in.dart';
import 'package:ankr/screens/sign_in_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(SignInScreen screen) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(400, 860)),
    child: screen,
  ),
);

void main() {
  testWidgets('first time: title, lede, Google button and hint', (
    tester,
  ) async {
    var pressed = 0;
    await tester.pumpWidget(
      _host(SignInScreen(step: SignInStep.first, onGoogle: () => pressed++)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ankr'), findsOneWidget);
    expect(find.text('A quiet place to notice your day.'), findsOneWidget);
    expect(
      find.text('Only needed the first time on this phone.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Continue with Google'));
    expect(pressed, 1);
  });

  testWidgets('a notice replaces the hint', (tester) async {
    await tester.pumpWidget(
      _host(
        const SignInScreen(
          step: SignInStep.first,
          notice: SignInNotices.notAllowed,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(SignInNotices.notAllowed), findsOneWidget);
    expect(
      find.text('Only needed the first time on this phone.'),
      findsNothing,
    );
  });

  testWidgets('passkey offer: Save passkey and Not now', (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      _host(
        SignInScreen(
          step: SignInStep.passkey,
          onSavePasskey: () => pressed.add('save'),
          onNotNow: () => pressed.add('not now'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Next time, just a glance'), findsOneWidget);
    await tester.tap(find.text('Save passkey'));
    await tester.tap(find.text('Not now'));
    expect(pressed, ['save', 'not now']);
  });

  testWidgets('busy buttons wait', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      _host(
        SignInScreen(
          step: SignInStep.passkey,
          busy: true,
          onSavePasskey: () => pressed++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save passkey'));
    expect(pressed, 0);
  });

  testWidgets('welcome back: spinner, Continue and Use Google instead', (
    tester,
  ) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      _host(
        SignInScreen(
          step: SignInStep.returning,
          onContinue: () => pressed.add('continue'),
          onUseGoogle: () => pressed.add('google'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Opening with your passkey…'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.tap(find.text('Use Google instead'));
    expect(pressed, ['continue', 'google']);
  });
}
