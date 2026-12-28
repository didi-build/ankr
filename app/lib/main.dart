// Ankr for Android, in Flutter (ADR 0029). The splash shows until sign-in has decided where the
// app opens: on sign-in until a session token is stored, then on the frame. Today is ported; the
// other pages are placeholders until their PRs land.

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'app_scope.dart';
import 'app_services.dart';
import 'auth/sign_in.dart';
import 'screens/add/add_page.dart';
import 'screens/days/days_page.dart';
import 'links/app_links.dart';
import 'screens/ready/ready_over_app.dart';
import 'screens/ready/ready_page.dart';
import 'screens/settings/settings_page.dart';
import 'screens/sign_in_screen.dart';
import 'screens/today/today_page.dart';
import 'shell/app_shell.dart';
import 'shell/routes.dart';
import 'splash/splash.dart';
import 'startup_log.dart';
import 'theme/rhythm.dart';
import 'ui/edit_notice.dart';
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

  final _navigator = GlobalKey<NavigatorState>();

  SignInFlow get signIn => widget.services.signIn;

  /// Setup pages and sheets go, so what was asked for isn't left underneath them.
  void _toShell() => _navigator.currentState?.popUntil((r) => r.isFirst);

  void _openList(String runId) {
    _toShell();
    widget.services.readyRun.value = runId;
  }

  /// The shell may take a link while it builds: pages close just after.
  void _linkOpened(AppLink link) {
    scheduleMicrotask(_toShell);
    widget.services.linkOpened(link);
  }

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
          navigatorKey: _navigator,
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
                if (child != null)
                  Positioned.fill(
                    child: ReadyOverApp(
                      services: widget.services,
                      onOpen: _openList,
                      child: child,
                    ),
                  ),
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
                ? _OverApp(
                    services: widget.services,
                    child: AppShell(
                      links: widget.services.links,
                      onLink: _linkOpened,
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

/// Over the app: what was just changed or deleted, with its Undo (ADR 0040), and the get-ready
/// checklist in full (ADR 0031). Back shrinks it into the header (ReadyOverApp, ADR 0045).
class _OverApp extends StatelessWidget {
  const _OverApp({required this.services, required this.child});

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
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: EditNoticeBar(edits: services.edits),
          ),
          if (run != null)
            Positioned.fill(
              child: ReadyPage(key: ValueKey(run), runId: run, onClose: close),
            ),
        ],
      );
    },
  );
}
