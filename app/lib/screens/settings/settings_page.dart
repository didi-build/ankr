// My rhythm wired to data (the web's src/app/pages/SettingsPage.tsx, ADR 0027). The nudge
// settings come with the settings answer (kept on the phone, so they draw at once); each change
// shows straight away and is saved at once (`PUT /api/alerts`), in order. If a change doesn't save,
// the screen goes back to the last saved settings and says so. Today and the nudge plan read the
// timings from the same settings answer, which is refreshed after each save.
//
// The person button opens the Account sheet: Export my data saves the server's zip to the phone's
// Downloads; Privacy opens the web page; Sign out is one tap; Delete account is staged and, once
// the server has deleted, forgets everything this phone kept (unsent logs too). Either way the app
// goes back to sign-in. Android's back closes the sheet first.
//
// On the phone, turning Notifications or Alarms on without Android's permission asks Android first
// (PermissionActivity); when the app comes back, the switch turns on if Android said yes. A channel
// that is on but lost its permission shows Grant permission. The Account sheet's Developer section
// has the app version, Test nudge and the Developer log.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../alarms/phone_alarms.dart';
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
import '../../ui/account_sheet.dart';
import '../../ui/toast.dart';
import '../../view/rhythm.dart';
import 'settings_screen.dart';

const couldNotSave = 'Couldn’t save that just now. Please try again.';
const notDeleted = 'That didn’t finish. Please try again to remove the rest.';
const notExported = 'Couldn’t export just now. Please try again.';
const testNudgeSet =
    'Test nudge in 10 seconds. Lock the phone to see it full screen.';
const cannotReach =
    'Can’t reach Ankr. Your settings show once you’re back online.';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// What Android allows (null off a phone, or until known).
  PhonePerms? _perms;

  /// "v1.0.0 (24)" inside the Android app.
  String? _version;

  /// A tap waiting on Android's answer, and the permission it asked for.
  (RhythmSwitch, PhonePermission)? _pendingTap;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _backFromAndroid);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final phone = AppScope.of(context).phoneAlarms;
      final version = await phone.version();
      if (mounted) setState(() => _version = version);
      await _readPerms();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<PhonePerms?> _readPerms() async {
    final perms = await AppScope.of(context).phoneAlarms.perms();
    if (mounted) setState(() => _perms = perms);
    return perms;
  }

  /// Back in the app (from Android's permission page, or anywhere): read what Android allows, and
  /// make the waiting tap if Android said yes to what it asked for. Another permission the
  /// channel still lacks then shows as its own line.
  Future<void> _backFromAndroid() async {
    final pending = _pendingTap;
    _pendingTap = null;
    final perms = await _readPerms();
    final alerts = _draft ?? _saved;
    if (pending == null || perms == null || alerts == null || !mounted) return;
    final (tap, asked) = pending;
    if (perms.contains(asked.name)) _save(toggled(alerts, tap));
  }

  void _toggle(AlertSettings alerts, RhythmSwitch which) {
    final permission = permissionToAsk(alerts, which, _perms);
    if (permission == null) {
      _save(toggled(alerts, which));
      return;
    }
    _pendingTap = (which, permission);
    AppScope.of(context).phoneAlarms.ask(permission).ignore();
  }

  void _testNudge() {
    AppScope.of(context).phoneAlarms.testNudge().ignore();
    setState(() => _toast = testNudgeSet);
  }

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

  // The Account sheet.
  bool _sheetOpen = false;
  final _sheet = GlobalKey<AccountSheetState>();
  bool _exporting = false;
  bool _signingOut = false;
  bool _deleting = false;
  String? _deleteNotice;
  String? _toast;

  void _openSheet() {
    setState(() {
      _sheetOpen = true;
      _toast = null;
      _deleteNotice = null;
    });
    ShellScope.of(context).setBack(() => _sheet.currentState?.close());
  }

  void _sheetClosing() {
    ShellScope.of(context).setBack(null);
    setState(() => _toast = null);
  }

  Future<void> _export() async {
    final services = AppScope.of(context);
    setState(() {
      _exporting = true;
      _toast = null;
    });
    String message;
    try {
      final file = await services.api.exportData();
      final where = await services.saveDownload(
        file.name,
        'application/zip',
        file.bytes,
      );
      message = 'Saved ${file.name} to $where.';
    } on SignedOutException {
      return;
    } on Object {
      message = notExported;
    }
    if (mounted) {
      setState(() {
        _exporting = false;
        _toast = message;
      });
    }
  }

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    await AppScope.of(context).signOut();
  }

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _deleteNotice = null;
    });
    try {
      await AppScope.of(context).deleteAccount();
    } on SignedOutException {
      // Signed out meanwhile: the app is already back at sign-in.
    } on Object {
      if (mounted) {
        setState(() {
          _deleting = false;
          _deleteNotice = notDeleted;
        });
      }
    }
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
          final name = who?.name ?? who?.email ?? '';
          final screen = SettingsScreen(
            onRefresh: services.refresh,
            onOpenAccount: _openSheet,
            rhythm: RhythmView(alerts ?? defaultAlerts, perms: _perms),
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
            onToggle: alerts == null ? null : (which) => _toggle(alerts, which),
            onGrant: (permission) =>
                services.phoneAlarms.ask(permission).ignore(),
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
          return Stack(
            fit: StackFit.expand,
            children: [
              screen,
              if (_sheetOpen)
                AccountSheet(
                  key: _sheet,
                  name: name,
                  onClosing: _sheetClosing,
                  onClose: () => setState(() => _sheetOpen = false),
                  exporting: _exporting,
                  onExport: _export,
                  onPrivacy: () => services.openUrl(
                    services.api.baseUrl.resolve('/privacy'),
                  ),
                  signingOut: _signingOut,
                  onSignOut: _signOut,
                  deleting: _deleting,
                  deleteNotice: _deleteNotice,
                  onDelete: _delete,
                  appVersion: _version,
                  onTestNudge: _testNudge,
                  onDevLog: () => services.phoneAlarms.openDevLog().ignore(),
                ),
              if (_toast case final toast?)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  child: RhythmToast(message: toast),
                ),
            ],
          );
        },
      ),
    );
  }
}
