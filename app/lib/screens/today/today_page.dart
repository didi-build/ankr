// Today wired to data: the day a log right now counts for, drawn at once from the cache (kept on
// the phone, so even a cold open with no signal shows the last known day) and refreshed behind
// it, re-shaped each minute so the countdown moves (the web's src/app/pages/TodayPage.tsx).
//
// The wake alarm and commitments show above the food (ADR 0031): planned from the routines on the
// phone, filled in from the day's runs, the phone's first and the server's after. While a
// get-ready checklist runs, its countdown is the headline.
//
// Going to bed goes through the outbox, so the day closes on screen at once, with or without
// signal; the close is remembered here until the server's answer has it too, so the screen never
// steps back to "Winding down" in between.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/alerts.dart';
import '../../core/entry_rules.dart';
import '../../core/local_time.dart';
import '../../core/day_rules.dart';
import '../../core/routines.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../data/routines_on_phone.dart';
import '../../shell/app_shell.dart';
import '../../shell/routes.dart';
import '../../ui/edit_sheets.dart';
import '../../ui/minute_tick.dart';
import '../../ui/update_toast.dart';
import '../../view/format.dart';
import '../../view/local_logs.dart';
import '../../view/routine_day.dart';
import '../../view/today.dart';
import '../../view/update.dart';
import '../any_time.dart';
import '../commitment_setup.dart';
import 'today_screen.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  /// Going to bed tapped on this phone, by day, until the server's answer shows the close.
  final _bedAt = <String, int>{};

  final _screen = GlobalKey<TodayScreenState>();

  /// An opened entry's sheet: its note, and Delete, which closes the entry first.
  Future<void> _editEntry(AppServices services, PagerEntry entry) async {
    final choice = await showLogSheet(
      context,
      name: entry.name,
      when: 'Today · ${entry.time}',
      note: entry.note,
    );
    switch (choice) {
      case SaveNote(:final note):
        await services.edits.saveNote(entry.id, note);
      case DeleteLog():
        await _screen.currentState?.closePager();
        await services.edits.deleteEntry(
          entry.id,
          name: entry.name,
          photoIds: [for (final p in entry.photos) ?p.id],
        );
      case null:
    }
  }

  Future<void> _editWake(AppServices services, WakeRow row) async {
    final WakeRow(:run, :upAt, :time) = row;
    if (run == null || upAt == null) return;
    if (await showRunSheet(
      context,
      title: 'Up at $upAt',
      when: 'Today · wake alarm at $time',
      name: 'Wake-up',
    )) {
      await services.edits.deleteRun(run, name: 'Wake-up');
    }
  }

  Future<void> _editReady(AppServices services, ReadyBlock block) async {
    final ReadyBlock(:run, :name, :arrivedAt) = block;
    if (run == null) return;
    if (await showRunSheet(
      context,
      title: name,
      when: arrivedAt == null ? 'Today' : 'Today · arrived $arrivedAt',
      name: name,
    )) {
      await services.edits.deleteRun(run, name: name);
    }
  }

  /// A commitment kept with only its time (ADR 0042).
  Future<void> _editCommitment(AppServices services, CommitmentRow row) async {
    final CommitmentRow(:run, :name, :line) = row;
    if (run == null) return;
    if (await showRunSheet(
      context,
      title: name,
      when: 'Today · ${inLine(line)}',
      name: name,
    )) {
      await services.edits.deleteRun(run, name: name);
    }
  }

  /// Opens commitment [id], set just once (ADR 0043).
  void _change(AppServices services, String id) {
    final c = routinesNow(services)?.commitments
        .where((c) => c.id == id)
        .firstOrNull;
    if (c == null) return;
    openCommitmentSetup(
      context,
      services,
      edit: c,
      backLabel: 'TODAY',
    ).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final shell = ShellScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.zone,
        services.outbox,
        services.updater,
      ]),
      builder: (context, _) => QueryBuilder<SettingsView>(
        cache: services.cache,
        query: settingsQuery(services.api),
        builder: (context, settings) {
          final known = settings is Ready<SettingsView> ? settings.data : null;
          final cutoff = known?.dayCutoffMinutes ?? defaultDayCutoffMinutes;
          final timing = nudgeTiming(known?.alerts ?? defaultAlerts);
          return MinuteTick(
            clock: services.clock,
            builder: (context, now) {
              final zone = services.zone.value;
              final day = dayFor(now, zone, cutoff);
              // Alarms belong to the calendar day (the phone rings by the clock), so before the
              // day cutoff Today still shows this morning's alarms under last night's food.
              final here = localParts(now, zone);
              return _Routine(
                services: services,
                day: toDayKey(here.year, here.month, here.day),
                now: now,
                builder: (routine) => QueryBuilder<DayView>(
                  cache: services.cache,
                  query: dayQuery(services.api, day),
                  builder: (context, loaded) => switch (loaded) {
                    Loading() => TodayScreen(
                      dateLabel: dayLabel(day),
                      loading: true,
                      onSettings: () => shell.go(AppPage.settings),
                      onRefresh: services.refresh,
                    ),
                    // Nothing from the server yet, but logs saved here: the day from those.
                    Failed() when _savedHere(services, day, zone, cutoff) =>
                      _ready(
                        DayView(day: day, closed: null, entries: const []),
                        zone: zone,
                        cutoff: cutoff,
                        timing: timing,
                        now: now,
                        services: services,
                        shell: shell,
                        routine: routine,
                      ),
                    Failed() => TodayScreen(
                      dateLabel: dayLabel(day),
                      headline: 'Can’t reach Ankr',
                      sub: 'Check your connection. Ankr tries again when you come back to it.',
                      toast: _updateToast(services),
                      onSettings: () => shell.go(AppPage.settings),
                      onRefresh: services.refresh,
                    ),
                    Ready(:final data) => _ready(
                      data,
                      zone: zone,
                      cutoff: cutoff,
                      timing: timing,
                      now: now,
                      services: services,
                      shell: shell,
                      routine: routine,
                    ),
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// The newer Ankr to download, if one is out.
  Widget _updateToast(AppServices services) => UpdateToast(
    view: updateToast(services.updater),
    onAction: () => services.updater.update().ignore(),
    onClose: services.updater.hide,
  );

  /// Whether this phone holds logs of [day] that the server hasn't answered with.
  bool _savedHere(AppServices services, String day, String zone, int cutoff) =>
      withLocalLogs(
        DayView(day: day, closed: null, entries: const []),
        local: services.outbox.local,
        zone: zone,
        cutoffMinutes: cutoff,
      ).entries.isNotEmpty;

  Widget _ready(
    DayView data, {
    required String zone,
    required int cutoff,
    required NudgeTiming timing,
    required int now,
    required AppServices services,
    required ShellScope shell,
    required RoutineDay routine,
  }) {
    if (data.closed != null) _bedAt.remove(data.day);
    final outbox = services.outbox;
    // Logs saved on this phone show at once, before the server has them (ADR 0010).
    final day = withLocalLogs(
      data,
      local: outbox.local,
      zone: zone,
      cutoffMinutes: cutoff,
    );
    final waiting = outbox.items
        .whereType<CloseDayItem>()
        .where((item) => item.day == data.day)
        .firstOrNull;
    final view = buildToday(
      day,
      zone,
      cutoff,
      FixedClock(now),
      timing: timing,
      pendingCloseAt: _bedAt[data.day] ?? waiting?.createdAt,
      onPhone: waitingEntryIds(outbox.items),
    );
    // Every photo of the day, so the cards and the pager draw them without waiting.
    services.photos.prefetch([
      for (final entry in data.entries)
        for (final photo in entry.photos)
          if (photo.url case final url?) (photo.id, url),
    ]);
    final head = data.closed == null ? routine.head : null;
    void openReady(String runId) => services.readyRun.value = runId;
    return TodayScreen(
      key: _screen,
      dateLabel: view.dateLabel,
      toast: _updateToast(services),
      headline: head?.headline ?? view.headline,
      countdown: head == null ? view.countdown : null,
      sub: head?.sub ?? view.sub,
      onHeadline: head == null ? null : () => openReady(head.runId),
      routine: routine.rows,
      onOpenReady: openReady,
      onEditWake: (row) => _editWake(services, row),
      onEditReady: (block) => _editReady(services, block),
      onEditCommitment: (row) => _editCommitment(services, row),
      onPlanned: (run) => openPlanned(context, services, run).ignore(),
      onChange: (id) => _change(services, id),
      tomorrow: routine.tomorrow,
      onEditEntry: (entry) => _editEntry(services, entry),
      showBed: view.showBed,
      rows: view.rows,
      pages: view.pages,
      onOverlay: shell.setOverlay,
      onLogFood: () => shell.go(AppPage.add),
      onSettings: () => shell.go(AppPage.settings),
      onRefresh: services.refresh,
      onGoingToBed: () {
        final at = AppScope.of(context).clock.now();
        setState(() => _bedAt[data.day] = at);
        outbox.closeDay(data.day).ignore();
      },
    );
  }
}

/// The day's routine rows: the routines on the phone, and the day's runs from the phone's outbox
/// and the server (a failed or missing answer is just no runs from there).
class _Routine extends StatelessWidget {
  const _Routine({
    required this.services,
    required this.day,
    required this.now,
    required this.builder,
  });

  final AppServices services;
  final String day;
  final int now;
  final Widget Function(RoutineDay routine) builder;

  @override
  Widget build(BuildContext context) {
    return QueryBuilder<Routines>(
      cache: services.cache,
      query: routinesQuery(services.api),
      builder: (context, _) => QueryBuilder<List<DayRun>>(
        cache: services.cache,
        query: runsQuery(services.api, day),
        builder: (context, loaded) {
          final outbox = services.outbox;
          final server = loaded is Ready<List<DayRun>>
              ? loaded.data
              : const <DayRun>[];
          return builder(
            buildRoutineDay(
              routines: routinesOnPhone(
                cache: services.cache,
                api: services.api,
                outbox: outbox,
              ),
              day: day,
              runs: runsOfDay(day, [...runsOnPhone(outbox), ...server]),
              zone: services.zone.value,
              now: now,
            ),
          );
        },
      ),
    );
  }
}
