// My rhythm wired to data (ADR 0032: the day timeline and the pages its stops open; ADR 0027 for
// the food nudge settings). The nudge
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
import 'package:material_ui/material_ui.dart' show TimeOfDay, showTimePicker;
import 'package:uuid/uuid.dart';

import '../../alarms/phone_alarms.dart';
import '../../alarms/routine_plan.dart' show testAlarmFor;
import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/alerts.dart';
import '../../core/routines.dart';
import '../../data/api.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/queries.dart';
import '../../data/routines_on_phone.dart';
import '../../shell/app_shell.dart';
import '../../shell/routes.dart';
import '../../ui/account_sheet.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/next_one_sheet.dart';
import '../../ui/toast.dart';
import '../../update/app_updater.dart';
import '../../view/format.dart' show inLine;
import '../../view/rhythm.dart';
import '../../view/rhythm_day.dart';
import '../../view/routine_settings.dart';
import '../../view/next_one.dart';
import '../../view/update.dart';
import '../any_time.dart' show dayAndMinute;
import '../commitment_setup.dart';
import 'routine_sections.dart';
import 'settings_screen.dart';
import 'routine_page.dart';
import 'routine_sheet.dart';
import 'stop_pages.dart';
import 'task_sheet.dart';

const couldNotSave = 'Couldn’t save that just now. Please try again.';
const notDeleted = 'That didn’t finish. Please try again to remove the rest.';
const notExported = 'Couldn’t export just now. Please try again.';
const testNudgeSet =
    'Test nudge in 10 seconds. Lock the phone to see it full screen.';
String testCommitmentSet(String name) =>
    'Test $name alarm in 10 seconds. It won’t show in your history.';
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

  /// "v0.30.139" inside the Android app.
  String? _version;

  /// Each alarm's sound name, from the phone (null off a phone).
  Map<AlarmSoundKind, String>? _sounds;

  /// A change waiting on Android's answer, and the permission it asked for.
  (AlertSettings Function(AlertSettings), PhonePermission)? _pendingTap;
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
      await _readSounds();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _readSounds() async {
    final sounds = await AppScope.of(context).phoneAlarms.sounds();
    if (mounted) setState(() => _sounds = sounds);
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
    // Back from the sound list, maybe with a new sound.
    _readSounds().ignore();
    final perms = await _readPerms();
    final alerts = _draft ?? _saved;
    if (pending == null || perms == null || alerts == null || !mounted) return;
    final (change, asked) = pending;
    if (perms.contains(asked.name)) _save(change(alerts));
  }

  void _toggle(AlertSettings alerts, RhythmSwitch which) =>
      _changeAlerts(alerts, (a) => toggled(a, which));

  /// Saves [change], asking Android first for a permission a channel it turns on needs.
  void _changeAlerts(
    AlertSettings alerts,
    AlertSettings Function(AlertSettings) change,
  ) {
    final permission = permissionBetween(alerts, change(alerts), _perms);
    if (permission == null) {
      _save(change(alerts));
      return;
    }
    _pendingTap = (change, permission);
    AppScope.of(context).phoneAlarms.ask(permission).ignore();
  }

  void _testCommitment(Commitment c) {
    final services = AppScope.of(context);
    final alarm = testAlarmFor(
      c,
      zone: services.zone.value,
      now: services.clock.now(),
    );
    services.phoneAlarms.testCommitment(alarm).ignore();
    setState(() => _toast = testCommitmentSet(c.name));
  }

  /// The update row: gets the newer build once one is known, else looks for one.
  void _update(AppUpdater updater) {
    final act = updater.step == UpdateStep.none
        ? updater.check
        : updater.update;
    act().ignore();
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

  // Wake up and Commitments (ADR 0031). Saved on the phone first (the outbox), so the alarms
  // move at once, with or without signal.

  /// What the screen shows after this visit's taps; null shows what the phone knows.
  Routines? _routines;
  static const _uuid = Uuid();

  Routines? _knownRoutines(AppServices services) => routinesOnPhone(
    cache: services.cache,
    api: services.api,
    outbox: services.outbox,
  );

  /// Shows [next] at once and saves it; null (a tap past a limit) changes nothing.
  void _change(Routines? next) {
    if (next == null) return;
    final services = AppScope.of(context);
    // Undo puts all the settings back, so the next change ends it and loses nothing.
    services.edits.settle().ignore();
    setState(() => _routines = next);
    services.outbox.saveRoutines(next).ignore();
  }

  /// [_change] with [said] ("Gym deleted") and Undo, which works from any page.
  void _takeAway(Routines Function() current, Routines? next, String said) {
    if (next == null) return;
    final AppServices(:edits, :outbox) = AppScope.of(context);
    final before = current();
    _change(next);
    edits
        .offerUndo(
          said,
          () =>
              mounted ? _change(before) : outbox.saveRoutines(before).ignore(),
        )
        .ignore();
  }

  Future<int?> _pickTime(int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }

  RoutineActions _routineActions(Routines Function() current) => RoutineActions(
    day: (id, day) => _change(toggleDay(current(), id, day)),
    start: (id) async {
      final c = current().commitments.firstWhere((c) => c.id == id);
      final minutes = await _pickTime(c.startMinutes);
      if (minutes != null && mounted) _change(setStart(current(), id, minutes));
    },
    end: (id) async {
      final c = current().commitments.firstWhere((c) => c.id == id);
      final minutes = await _pickTime(c.endMinutes);
      if (minutes != null && mounted) _change(setEnd(current(), id, minutes));
    },
    rename: (id, name) => _change(renameCommitment(current(), id, name)),
    buffer: (id, delta) => _change(stepBuffer(current(), id, delta)),
    trip: (id, delta) => _change(stepTrip(current(), id, delta)),
    taskOpen: _openTask,
    taskAdd: (id) => _addTask(current, id),
    routineAdd: _openRoutines,
    taskMove: (id, from, to) => _change(moveTask(current(), id, from, to)),
    test: (id) =>
        _testCommitment(current().commitments.firstWhere((c) => c.id == id)),
  );

  /// Adds a task to a commitment or a routine, and opens it to be named.
  void _addTask(Routines Function() current, String ownerId) {
    final taskId = _uuid.v4();
    final added = addTask(current(), ownerId, taskId);
    if (added == null) return;
    _change(added);
    _openTask(ownerId, taskId, isNew: true);
  }

  TaskActions _taskActions(
    Routines Function() current,
    String id,
    RoutineTask task, {
    String? leaveOutOf,
  }) => TaskActions(
    rename: (name) => _change(renameTask(current(), id, task.id, name)),
    step: (delta) => _change(stepTask(current(), id, task.id, delta)),
    remove: () {
      // Once the sheet has slid away, so it doesn't vanish from under the finger.
      _afterTask = () {
        _takeAway(
          current,
          removeTask(current(), id, task.id),
          leaveOutOf == null
              ? '${task.name} deleted'
              : '${task.name} left out of ${inLine(leaveOutOf)}',
        );
      };
      _taskSheet.currentState?.close();
    },
    itemAdd: (item) => _change(addTaskItem(current(), id, task.id, item)),
    itemRename: (index, item) =>
        _change(renameTaskItem(current(), id, task.id, index, item)),
    itemRemove: (index) => _takeAway(
      current,
      removeTaskItem(current(), id, task.id, index),
      '${tasksOf(current(), id)!.firstWhere((t) => t.id == task.id).items[index]} deleted',
    ),
    itemMove: (from, to) =>
        _change(moveTaskItem(current(), id, task.id, from, to)),
  );

  WakeActions _wakeActions(Routines Function() current) => WakeActions(
    on: (on) => _change(setWakeOn(current(), on)),
    timeHere: () async {
      final weekday = isoWeekday(_day!);
      final minutes = await _pickTime(wakeMinutesOn(current().wake, weekday));
      if (minutes != null && mounted) {
        _change(setWakeTimeOn(current(), weekday, minutes));
      }
    },
    usualTime: () async {
      final minutes = await _pickTime(current().wake.minutes);
      if (minutes != null && mounted) {
        _change(setUsualWakeTime(current(), minutes));
      }
    },
    day: (day) => _change(toggleWakeDay(current(), day)),
    style: (style) => _change(setWakeStyle(current(), style)),
    vibrate: (on) => _change(setWakeVibrate(current(), on)),
  );

  // Which day the strip shows (today at first) and which stop's page is open.
  String? _day;
  StopPage? _open;

  void _openStop(StopPage page) {
    setState(() {
      _open = page;
      _toast = null;
    });
    ShellScope.of(context).setBack(_closeStop);
  }

  /// A stop of the shown day: something set just once opens its set-up page (ADR 0043), anything
  /// else its page.
  void _openOnDay(StopPage page) {
    final routines = _routines ?? _knownRoutines(AppScope.of(context));
    final once = page is CommitmentStop
        ? routines?.commitments
              .where((c) => c.id == page.id && c.date != null)
              .firstOrNull
        : null;
    once == null ? _openStop(page) : _setUp(edit: once);
  }

  /// What a stop's next one is, from the shown day on.
  NextOne? _nextOf(Routines r, StopPage stop) {
    final now = dayAndMinute(AppScope.of(context));
    return switch (stop) {
      WakeStop() => nextWake(r, _day!, now),
      CommitmentStop(:final id) => switch (_commitment(r, id)) {
        final c? => nextCommitment(r, c, _day!, now),
        null => null,
      },
      _ => null,
    };
  }

  Commitment? _commitment(Routines r, String id) =>
      r.commitments.where((c) => c.id == id).firstOrNull;

  /// Asks to skip a stop's next one, give it another time or put it back (ADR 0049, 0050).
  Future<void> _changeNext(Routines Function() current, StopPage stop) async {
    final before = current();
    final next = _nextOf(before, stop);
    if (next == null) return;
    final c = stop is CommitmentStop ? _commitment(before, stop.id) : null;
    final now = dayAndMinute(AppScope.of(context));
    final sheet = NextOneSheet(before, c, next, now);
    final change = await showNextOneSheet(context, sheet);
    if (change == null || !mounted) return;
    _takeAway(
      current,
      c == null
          ? changeWake(current(), next, change, now.day)
          : changeCommitment(current(), c.id, next, change, now.day),
      sheet.said(change),
    );
  }

  /// The set-up page, for a new weekly commitment on [day] or to change [edit]. What it saves shows
  /// here at once, on its own day.
  void _setUp({String? day, Commitment? edit}) => openCommitmentSetup(
    context,
    AppScope.of(context),
    day: day,
    edit: edit,
    weekly: edit == null,
    backLabel: 'MY RHYTHM',
    save: (next, {required before, required text}) {
      final date = next.commitments
          .where((c) => c.date != null && !before.commitments.contains(c))
          .firstOrNull
          ?.date;
      if (date != null) _day = date;
      _takeAway(() => before, next, text);
    },
  ).ignore();

  void _closeStop() {
    ShellScope.of(context).setBack(null);
    setState(() => _open = null);
  }

  // The sheet of a task, over the page of its commitment or routine.
  ({String ownerId, String taskId, bool isNew})? _task;
  final _taskSheet = GlobalKey<DragSheetState>();

  /// What to do once the task's sheet is gone (remove the task).
  VoidCallback? _afterTask;

  void _openTask(String id, String taskId, {bool isNew = false}) {
    setState(() => _task = (ownerId: id, taskId: taskId, isNew: isNew));
    ShellScope.of(context).setBack(() => _taskSheet.currentState?.close());
  }

  /// Back closes the page again.
  void _pageSheetClosing() => ShellScope.of(context).setBack(_closeStop);

  Widget? _taskSheetFor(Routines? routines, Routines Function() current) {
    final open = _task;
    if (open == null || routines == null) return null;
    final task = tasksOf(
      routines,
      open.ownerId,
    )?.where((t) => t.id == open.taskId).firstOrNull;
    if (task == null) return null;
    final commitment = routines.commitments
        .where((c) => c.id == open.ownerId)
        .firstOrNull;
    final routine = routineOf(routines, task);
    final leaveOutOf = routine == null ? null : commitment?.name;
    return TaskSheet(
      sheetKey: _taskSheet,
      task: task,
      isNew: open.isNew,
      actions: _taskActions(
        current,
        open.ownerId,
        task,
        leaveOutOf: leaveOutOf,
      ),
      about: switch ((commitment, routine)) {
        (null, _) =>
          usersOf(routines, open.ownerId).isEmpty
              ? null
              : '${usedByLabel(routines, open.ownerId)}. A change here reaches '
                    'every plan.',
        (final c?, final x?) =>
          '${usualName(routines, task) ?? 'From ${x.name}'}. '
              'Changes here are just for ${c.name}.',
        _ when task.id == prepId =>
          'Every list starts with this, so getting into it is timed too.',
        _ => null,
      },
      fixed: task.id == prepId,
      onUsual: task.link?.changed.isEmpty ?? true
          ? null
          : () => _change(useUsual(current(), open.ownerId, open.taskId)),
      onRoutine: routine == null
          ? null
          : () {
              _afterTask = () => _openStop(RoutineStop(routine.id));
              _taskSheet.currentState?.close();
            },
      leaveOutOf: leaveOutOf,
      onClosing: _pageSheetClosing,
      onClose: () {
        final after = _afterTask;
        setState(() {
          _task = null;
          _afterTask = null;
        });
        after?.call();
      },
    );
  }

  // The sheet that adds a routine to a commitment, over the commitment's page.
  String? _routinesFor;
  final _routineSheet = GlobalKey<DragSheetState>();

  void _openRoutines(String commitmentId) {
    setState(() => _routinesFor = commitmentId);
    ShellScope.of(context).setBack(() => _routineSheet.currentState?.close());
  }

  Widget? _routineSheetFor(Routines? routines, Routines Function() current) {
    final id = _routinesFor;
    final commitment = routines?.commitments
        .where((c) => c.id == id)
        .firstOrNull;
    if (routines == null || id == null || commitment == null) return null;
    return RoutineSheet(
      sheetKey: _routineSheet,
      commitment: commitment,
      shared: routines.shared,
      onToggle: (routineId) {
        if (usesRoutine(commitment, routineId)) {
          final name = routines.shared
              .firstWhere((x) => x.id == routineId)
              .name;
          _takeAway(
            current,
            stopUsingRoutine(current(), id, routineId),
            '$name left out of ${inLine(commitment.name)}',
          );
        } else {
          _change(useRoutine(current(), id, routineId));
        }
      },
      onMake: (taskIds, name) =>
          _change(makeRoutine(current(), id, taskIds, name, _uuid.v4())),
      onClosing: _pageSheetClosing,
      onClose: () => setState(() => _routinesFor = null),
    );
  }

  // The Account sheet.
  bool _sheetOpen = false;
  final _sheet = GlobalKey<DragSheetState>();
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
    return QueryBuilder<AccountView>(
      cache: services.cache,
      query: accountQuery(services.api),
      builder: (context, account) => QueryBuilder<SettingsView>(
        cache: services.cache,
        query: settingsQuery(services.api),
        builder: (context, settings) => QueryBuilder<Routines>(
          cache: services.cache,
          query: routinesQuery(services.api),
          builder: (context, _) => ListenableBuilder(
            listenable: Listenable.merge([services.outbox, services.updater]),
            builder: (context, _) => _build(context, account, settings),
          ),
        ),
      ),
    );
  }

  Widget _build(
    BuildContext context,
    Loaded<AccountView> account,
    Loaded<SettingsView> settings,
  ) {
    final services = AppScope.of(context);
    final shell = ShellScope.of(context);
    final routines = _routines ?? _knownRoutines(services);
    final loaded = settings is Ready<SettingsView> ? settings.data : null;
    _saved ??= loaded?.alerts;
    final alerts = _draft ?? loaded?.alerts;
    final shownAlerts = alerts ?? defaultAlerts;
    final who = account is Ready<AccountView> ? account.data : null;
    final name = who?.name ?? who?.email ?? '';
    final now = dayAndMinute(services);
    final today = now.day;
    // The strip starts today, also when the day turns while it is open.
    final day = _day = switch (_day) {
      final day? when day.compareTo(today) >= 0 => day,
      _ => today,
    };
    final weekday = isoWeekday(day);
    final notice =
        _notice ?? (settings is Failed<SettingsView> ? cannotReach : null);
    Routines current() => _routines ?? _knownRoutines(services)!;
    VoidCallback? pick(AlarmSoundKind kind) => _sounds == null
        ? null
        : () => services.phoneAlarms.pickSound(kind).ignore();
    final rhythm = RhythmView(shownAlerts, perms: _perms);
    final open = _open;
    final Widget screen = switch (open) {
      WakeStop() when routines != null => WakePage(
        wake: routines.wake,
        weekday: weekday,
        actions: _wakeActions(current),
        sound: _sounds?[AlarmSoundKind.wake],
        onSound: pick(AlarmSoundKind.wake),
        next: _nextOf(routines, open),
        onNext: () => _changeNext(current, open).ignore(),
        onBack: _closeStop,
        notice: notice,
      ),
      CommitmentStop(:final id)
          when routines != null &&
              routines.commitments.any((c) => c.id == id) =>
        CommitmentPage(
          key: ValueKey('page:$id'),
          commitment: routines.commitments.firstWhere((c) => c.id == id),
          routines: routines,
          actions: _routineActions(current),
          sound: _sounds?[AlarmSoundKind.commitment],
          onSound: pick(AlarmSoundKind.commitment),
          next: _nextOf(routines, open),
          onNext: () => _changeNext(current, open).ignore(),
          onStyle: (style) => _change(setCommitmentStyle(current(), id, style)),
          onVibrate: (on) => _change(setCommitmentVibrate(current(), id, on)),
          onRemove: () {
            final gone = current().commitments.firstWhere((c) => c.id == id);
            _takeAway(
              current,
              removeCommitment(current(), id),
              '${gone.name} deleted',
            );
            _closeStop();
          },
          onBack: _closeStop,
          notice: notice,
        ),
      RoutineStop(:final id)
          when routines != null && routines.shared.any((x) => x.id == id) =>
        RoutinePage(
          key: ValueKey('page:$id'),
          routine: routines.shared.firstWhere((x) => x.id == id),
          routines: routines,
          onRename: (name) => _change(renameRoutine(current(), id, name)),
          onOpen: (taskId) => _openTask(id, taskId),
          onMove: (from, to) => _change(moveTask(current(), id, from, to)),
          onAdd: () => _addTask(current, id),
          onCommitment: (commitmentId) =>
              _openStop(CommitmentStop(commitmentId)),
          onRemove: () {
            final gone = current().shared.firstWhere((x) => x.id == id);
            _takeAway(
              current,
              removeRoutine(current(), id),
              '${gone.name} deleted',
            );
            _closeStop();
          },
          onBack: _closeStop,
          notice: notice,
        ),
      FoodStop() => FoodPage(
        rhythm: rhythm,
        style: foodStyle(shownAlerts),
        sound: _sounds?[AlarmSoundKind.food],
        onSound: pick(AlarmSoundKind.food),
        onToggle: alerts == null ? null : (which) => _toggle(alerts, which),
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
        onStyle: alerts == null
            ? null
            : (style) => _changeAlerts(alerts, (a) => withFoodStyle(a, style)),
        onGrant: (permission) => services.phoneAlarms.ask(permission).ignore(),
        onBack: _closeStop,
        notice: notice,
      ),
      _ => SettingsScreen(
        day: day,
        strip: routines == null ? null : dayStrip(routines, today),
        // Before the routines are known (first open, offline), the food stops still show, so the
        // nudge settings stay reachable; wake and commitments wait for the routines.
        stops: [
          for (final stop in dayStops(
            routines ?? defaultRoutines,
            shownAlerts,
            day,
            now: now,
            wakeSound: _sounds?[AlarmSoundKind.wake],
            commitmentSound: _sounds?[AlarmSoundKind.commitment],
            foodSound: _sounds?[AlarmSoundKind.food],
          ))
            if (routines != null || stop.opens is! WakeStop) stop,
        ],
        others: routines == null
            ? const []
            : otherCommitments(routines, weekday),
        later: routines == null ? const [] : laterOn(routines, today),
        paused: routines?.paused ?? false,
        canCopy:
            routines != null &&
            routines.wake.on &&
            wakeDiffersOn(routines, weekday),
        canAdd:
            routines != null &&
            withoutPast(routines, today).commitments.length < maxCommitments,
        saveNotice: notice,
        onBack: () => shell.go(AppPage.today),
        onOpenAccount: _openSheet,
        onRefresh: services.refresh,
        onDay: (day) => setState(() => _day = day),
        onStop: _openOnDay,
        onHold: (stop) => _changeNext(current, stop).ignore(),
        onCopy: () => _change(copyWakeToAll(current(), weekday)),
        onAdd: () => _setUp(day: day),
        routines: routines,
        onNewRoutine: routines == null || routines.shared.length >= maxShared
            ? null
            : () {
                final id = _uuid.v4();
                final added = addRoutine(current(), id);
                if (added == null) return;
                _change(added);
                _openStop(RoutineStop(id));
              },
        missing: missingPermissions(routines, shownAlerts, _perms),
        onGrant: (permission) => services.phoneAlarms.ask(permission).ignore(),
        onPause: routines == null
            ? null
            : () => _change(setPaused(current(), !current().paused)),
      ),
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        screen,
        ?_taskSheetFor(routines, current),
        ?_routineSheetFor(routines, current),
        if (_sheetOpen)
          AccountSheet(
            sheetKey: _sheet,
            name: name,
            onClosing: _sheetClosing,
            onClose: () => setState(() => _sheetOpen = false),
            exporting: _exporting,
            onExport: _export,
            onPrivacy: () =>
                services.openUrl(services.api.baseUrl.resolve('/privacy')),
            signingOut: _signingOut,
            onSignOut: _signOut,
            deleting: _deleting,
            deleteNotice: _deleteNotice,
            onDelete: _delete,
            appVersion: _version,
            update: updateRow(services.updater),
            onUpdate: () => _update(services.updater),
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
  }
}
