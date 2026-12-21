// Ankr for Android, in Flutter (ADR 0029). The splash shows until sign-in has decided where the
// app opens: on sign-in until a session token is stored, then on the frame. Today is ported; the
// other pages are placeholders until their PRs land.

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'app_scope.dart';
import 'app_services.dart';
import 'auth/sign_in.dart';
import 'screens/add/add_page.dart';
import 'screens/days/days_page.dart';
import 'screens/ready/ready_page.dart';
import 'screens/settings/settings_page.dart';
import 'screens/sign_in_screen.dart';
import 'screens/today/today_page.dart';
import 'shell/app_shell.dart';
import 'shell/routes.dart';
import 'splash/splash.dart';
import 'startup_log.dart';
import 'theme/rhythm.dart';
import 'ui/photo.dart';

/// The server the app talks to. `--dart-define=ANKR_BASE_URL=...` points a build elsewhere.
const baseUrl = String.fromEnvironment(
  'ANKR_BASE_URL',
  defaultValue: 'https://ankr.didi.build',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  startupStep('main started');
  final AppServices services;
  try {
    services = await AppServices.open(Uri.parse(baseUrl));
  } on Object catch (error) {
    // Without this the launch screen just stays, with nothing in the Developer log.
    startupStep('could not start: $error');
    rethrow;
  }
  AppLifecycleListener(onResume: services.resumed, onPause: services.paused);
  SchedulerBinding.instance.addTimingsCallback(services.speed.addTimings);
  runApp(AnkrApp(services: services));
  startupStep('app running');
  await services.start();
  startupStep('started');
}

class AnkrApp extends StatefulWidget {
  const AnkrApp({super.key, required this.services, this.splash = true});

  final AppServices services;

  /// Draw the splash over the first screen (off in widget tests).
  final bool splash;

  @override
  State<AnkrApp> createState() => _AnkrAppState();
}

class _AnkrAppState extends State<AnkrApp> {
  late bool _splash = widget.splash;

  /// The first screen is ready once sign-in has decided which one it is.
  late final _ready = ValueNotifier(false);

  SignInFlow get signIn => widget.services.signIn;

  @override
  void initState() {
    super.initState();
    signIn.addListener(_signInChanged);
    _signInChanged();
  }

  void _signInChanged() {
    if (signIn.step != SignInStep.checking) _ready.value = true;
  }

  @override
  void dispose() {
    signIn.removeListener(_signInChanged);
    _ready.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: widget.services,
      child: PhotoScope(
        store: widget.services.photos,
        child: MaterialApp(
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
          // Screens and the splash draw on plain widgets, not Material, so they need their text
          // default here (otherwise Flutter marks every text with its red and yellow "no style"
          // look).
          builder: (context, child) => DefaultTextStyle(
            style: const TextStyle(
              fontFamily: RhythmType.family,
              color: RhythmColors.ink,
              decoration: TextDecoration.none,
            ),
            child: Stack(
              children: [
                ?child,
                if (_splash)
                  Positioned.fill(
                    child: Splash(
                      ready: _ready,
                      onDone: () {
                        setState(() => _splash = false);
                        widget.services.firstScreenShown();
                      },
                    ),
                  ),
              ],
            ),
          ),
          home: ListenableBuilder(
            listenable: signIn,
            builder: (context, _) => signIn.step == SignInStep.signedIn
                ? _WithChecklist(
                    services: widget.services,
                    child: AppShell(
                      links: widget.services.links,
                      onLink: widget.services.linkOpened,
                      pageBuilder: (context, page) => switch (page) {
                        AppPage.today => const TodayPage(),
                        AppPage.add => const AddPage(),
                        AppPage.days => const DaysPage(),
                        AppPage.settings => const SettingsPage(),
                      },
                    ),
                  )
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
        ),
      ),
    );
  }
}

/// The get-ready checklist over the app while a commitment alarm's run is open (ADR 0031). Back
/// closes it.
class _WithChecklist extends StatelessWidget {
  const _WithChecklist({required this.services, required this.child});

  final AppServices services;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: services.readyRun,
    builder: (context, run, _) {
      void close() => services.readyRun.value = null;
      return Stack(
        children: [
          child,
          if (run != null)
            Positioned.fill(
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) close();
                },
                child: ReadyPage(
                  key: ValueKey(run),
                  runId: run,
                  onClose: close,
                ),
              ),
            ),
        ],
      );
    },
  );
}
