// Ankr for Android, in Flutter (ADR 0029). The app opens on sign-in until a session token is
// stored, then on the frame; screens and the local database arrive in the following PRs.

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'auth/auth_client.dart';
import 'auth/credentials.dart';
import 'auth/sign_in.dart';
import 'auth/token_store.dart';
import 'screens/sign_in_screen.dart';
import 'theme/rhythm.dart';

/// The server the app talks to. `--dart-define=ANKR_BASE_URL=...` points a build elsewhere.
const baseUrl = String.fromEnvironment(
  'ANKR_BASE_URL',
  defaultValue: 'https://ankr.didi.build',
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final flow = SignInFlow(
    client: AuthClient(http.Client(), Uri.parse(baseUrl)),
    credentials: const PlatformCredentials(),
    tokens: const SecureTokenStore(),
  );
  runApp(AnkrApp(signIn: flow));
  flow.start();
}

class AnkrApp extends StatelessWidget {
  const AnkrApp({super.key, required this.signIn});

  final SignInFlow signIn;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ankr',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: RhythmType.family,
        scaffoldBackgroundColor: RhythmColors.ground,
        colorScheme: ColorScheme.fromSeed(
          seedColor: RhythmColors.accent,
          primary: RhythmColors.accentText,
          surface: RhythmColors.surface,
          onSurface: RhythmColors.ink,
        ),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      home: ListenableBuilder(
        listenable: signIn,
        builder: (context, _) => signIn.step == SignInStep.signedIn
            ? const _Frame()
            : SignInScreen(
                step: signIn.step,
                notice: signIn.notice,
                busy: signIn.busy,
                onGoogle: signIn.google,
                onSavePasskey: signIn.savePasskey,
                onNotNow: signIn.notNow,
                onContinue: signIn.retryPasskey,
                onUseGoogle: signIn.useGoogle,
              ),
      ),
    );
  }
}

/// A placeholder Today until the real screen is ported.
class _Frame extends StatelessWidget {
  const _Frame();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('TODAY', style: RhythmType.kick),
              SizedBox(height: 6),
              Text(
                'Ankr',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  color: RhythmColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
