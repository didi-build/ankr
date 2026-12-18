// My rhythm wired to data (the web's src/app/pages/SettingsPage.tsx, ADR 0027). The nudge
// settings come with the settings answer (kept on the phone, so they draw at once); each change
// shows straight away and is saved at once (`PUT /api/alerts`), in order. If a change doesn't save,
// the screen goes back to the last saved settings and says so. Today and the nudge plan read the
// timings from the same settings answer, which is refreshed after each save.
//
// Still to come: the Account sheet behind the person button (next PR) and Android's permission
// step for Notifications and Alarms (phase 5).

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/api.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/queries.dart';
import '../../shell/app_shell.dart';
import '../../shell/routes.dart';
import '../../view/rhythm.dart';
import 'settings_screen.dart';

const couldNotSave = 'Couldn’t save that just now. Please try again.';
const cannotReach =
    'Can’t reach Ankr. Your settings show once you’re back online.';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// What the screen shows while changes are on their way; null shows the loaded settings.
  AlertSettings? _draft;

  /// The last settings the server took, to go back to when a save fails.
  AlertSettings? _saved;
  String? _notice;
  Future<void> _queue = Future.value();

  void _save(AlertSettings next) {
    setState(() {
      _draft = next;
      _notice = null;
    });
    final services = AppScope.of(context);
    _queue = _queue.then((_) async {
      try {
        await services.api.putAlerts(next);
        _saved = next;
        unawaited(
          services.cache
              .load(settingsQuery(services.api))
              .then((_) {}, onError: (_) {}),
        );
      } on SignedOutException {
        // The app is already on its way back to sign-in.
      } on Object {
        if (!mounted) return;
        setState(() {
          _draft = _saved;
          _notice = couldNotSave;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final shell = ShellScope.of(context);
    return QueryBuilder<AccountView>(
      cache: services.cache,
      query: accountQuery(services.api),
      builder: (context, account) => QueryBuilder<SettingsView>(
        cache: services.cache,
        query: settingsQuery(services.api),
        builder: (context, settings) {
          final loaded = settings is Ready<SettingsView> ? settings.data : null;
          _saved ??= loaded?.alerts;
          final alerts = _draft ?? loaded?.alerts;
          final who = account is Ready<AccountView> ? account.data : null;
          final cutoff = loaded?.dayCutoffMinutes ?? defaultDayCutoffMinutes;
          return SettingsScreen(
            person: (
              name: who?.name ?? who?.email ?? '',
              pictureUrl: who?.pictureUrl,
            ),
            rhythm: RhythmView(alerts ?? defaultAlerts),
            day: (
              gym: '8:30 to 9:30',
              firstMeal: 'around 9:30',
              gentleAim: '3 meals, 2 snacks',
              bedOfferAfter: minuteClock(goingToBedFromMinutes, short: true),
              newDayAt: minuteClock(cutoff),
            ),
            saveNotice:
                _notice ??
                (settings is Failed<SettingsView> ? cannotReach : null),
            onBack: () => shell.go(AppPage.today),
            onToggle: alerts == null
                ? null
                : (which) => _save(toggled(alerts, which)),
            onStep: alerts == null
                ? null
                : (nudgeAfter, delta) => _save(
                    stepTiming(
                      alerts,
                      nudgeAfter
                          ? TimingStepper.nudgeAfter
                          : TimingStepper.softReminder,
                      delta,
                    ),
                  ),
          );
        },
      ),
    );
  }
}
