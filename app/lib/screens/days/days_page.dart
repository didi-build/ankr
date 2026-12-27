// Looking back wired to data (the web's src/app/pages/DaysPage.tsx): the last four weeks through
// the cache (kept on the phone, so it draws at once), with this phone's waiting and just-sent
// logs added to their day, so a log saved offline counts here too; so do notes changed and logs
// deleted on this phone (ADR 0040). Tapping a log or the gym on a day
// strip opens it inside the day's card (lib/ui/day_strip.dart).
//
// The wake alarm and commitments join in (ADR 0031): each day's runs, the phone's and the
// server's, put "Up 7:52" and a gym tile on the Week strips, and the gym's trends on Trends,
// where its suggested ~time can be taken into the routines in one tap.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../data/routines_on_phone.dart';
import '../../ui/day_strip.dart';
import '../../ui/edit_sheets.dart';
import '../../ui/minute_tick.dart';
import '../../ui/routine_trend.dart';
import '../../view/format.dart' show inLine;
import '../../view/days.dart';
import '../../view/local_logs.dart';
import '../../view/routine_day.dart' show newestRuns;
import '../../view/routine_history.dart';
import 'days_screen.dart';

class DaysPage extends StatefulWidget {
  const DaysPage({super.key});

  @override
  State<DaysPage> createState() => _DaysPageState();
}

class _DaysPageState extends State<DaysPage> {
  DaysTab _tab = DaysTab.photos;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([services.zone, services.outbox]),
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
              final today = dayFor(now, zone, cutoff);
              return QueryBuilder<List<DayRun>>(
                cache: services.cache,
                query: recentRunsQuery(services.api, today),
                builder: (context, runsLoaded) => QueryBuilder<List<DayView>>(
                  cache: services.cache,
                  query: recentDaysQuery(services.api, today),
                  builder: (context, loaded) {
                    final routines = routinesOnPhone(
                      cache: services.cache,
                      api: services.api,
                      outbox: services.outbox,
                    );
                    final runs = newestRuns([
                      ...runsOnPhone(services.outbox),
                      if (runsLoaded case Ready(:final data)) ...data,
                    ]);
                    final history = buildRoutineHistory(runs, routines, zone);
                    final trend = buildCommitmentTrend(
                      runs,
                      routines,
                      today,
                      zone,
                    );
                    final days = switch (loaded) {
                      Ready(:final data) => _withLocal(
                        data,
                        today: today,
                        local: services.outbox.local,
                        zone: zone,
                        cutoff: cutoff,
                      ),
                      _ => const <DayView>[],
                    };
                    return DaysScreen(
                      onRefresh: services.refresh,
                      tab: _tab,
                      loading: loaded is Loading,
                      week: buildWeek(days, today, zone, cutoff),
                      summary: buildSummary(days, today, zone, cutoff, timing),
                      photos: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final strip in buildStrips(
                            days,
                            today,
                            zone,
                            cutoff,
                            routine: history,
                          ))
                            Padding(
                              key: ValueKey(strip.label),
                              padding: const EdgeInsets.only(bottom: 10),
                              child: DayStrip(
                                day: strip,
                                onEditLog: (log) =>
                                    _edit(services, log, strip.label),
                                onEditCommitment: (c) =>
                                    _editCommitment(services, c, strip.label),
                              ),
                            ),
                        ],
                      ),
                      routineTrend: trend == null
                          ? null
                          : RoutineTrendView(
                              trend: trend,
                              onChange: routines == null
                                  ? null
                                  : (taskId, minutes) {
                                      // Undo would put back the settings from before this.
                                      services.edits.settle().ignore();
                                      services.outbox
                                          .saveRoutines(
                                            withTaskMinutes(
                                              routines,
                                              trend.commitmentId,
                                              taskId,
                                              minutes,
                                            ),
                                          )
                                          .ignore();
                                    },
                            ),
                      onTab: (tab) => setState(() => _tab = tab),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// A log's sheet: its note, and Delete.
  Future<void> _edit(AppServices services, DayLog log, String day) async {
    final choice = await showLogSheet(
      context,
      name: log.name,
      when: '$day · ${log.time}',
      note: log.note,
    );
    switch (choice) {
      case SaveNote(:final note):
        await services.edits.saveNote(log.id, note);
      case DeleteLog():
        await services.edits.deleteEntry(
          log.id,
          name: log.name,
          photoIds: [for (final p in log.photos) ?p.id],
        );
      case null:
    }
  }

  Future<void> _editCommitment(
    AppServices services,
    CommitmentDay c,
    String day,
  ) async {
    if (await showRunSheet(
      context,
      title: c.name,
      when: switch (c.arrival) {
        final arrival? => '$day · ${inLine(arrival)}',
        null => day,
      },
      name: c.name,
    )) {
      await services.edits.deleteRun(c.run, name: c.name);
    }
  }

  /// This phone's logs and changes, merged into their days (today added if the server had none).
  static List<DayView> _withLocal(
    List<DayView> days, {
    required String today,
    required List<OutboxItem> local,
    required String zone,
    required int cutoff,
  }) => [
    for (final day in [
      ...days,
      if (!days.any((d) => d.day == today))
        DayView(day: today, closed: null, entries: const []),
    ])
      withLocalLogs(day, local: local, zone: zone, cutoffMinutes: cutoff),
  ];
}
