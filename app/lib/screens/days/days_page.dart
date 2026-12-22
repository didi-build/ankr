// Looking back wired to data (the web's src/app/pages/DaysPage.tsx): the last four weeks through
// the cache (kept on the phone, so it draws at once), with this phone's waiting and just-sent
// logs added to today, so a log saved offline counts here too. Tapping a log or the gym on a day
// strip opens it inside the day's card (lib/ui/day_strip.dart).
//
// The wake alarm and commitments join in (ADR 0031): each day's runs, the phone's and the
// server's, put "Up 7:52" and a gym tile on the Week strips, and the gym's trends on Trends,
// where its suggested ~time can be taken into the routines in one tap.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../data/routines_on_phone.dart';
import '../../ui/day_strip.dart';
import '../../ui/minute_tick.dart';
import '../../ui/routine_trend.dart';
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
                        local: [
                          ...services.outbox.delivered,
                          ...services.outbox.items,
                        ],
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
                              child: DayStrip(day: strip),
                            ),
                        ],
                      ),
                      routineTrend: trend == null
                          ? null
                          : RoutineTrendView(
                              trend: trend,
                              onChange: routines == null
                                  ? null
                                  : (taskId, minutes) => services.outbox
                                        .saveRoutines(
                                          withTaskMinutes(
                                            routines,
                                            trend.commitmentId,
                                            taskId,
                                            minutes,
                                          ),
                                        )
                                        .ignore(),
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

  /// Today's logs from this phone, merged into today's day (added if the server had none).
  static List<DayView> _withLocal(
    List<DayView> days, {
    required String today,
    required List<OutboxItem> local,
    required String zone,
    required int cutoff,
  }) {
    final index = days.indexWhere((d) => d.day == today);
    final server = index < 0
        ? DayView(day: today, closed: null, entries: const [])
        : days[index];
    final merged = withLocalLogs(
      server,
      local: local,
      zone: zone,
      cutoffMinutes: cutoff,
    );
    if (identical(merged, server)) return days;
    return index < 0
        ? [...days, merged]
        : [for (final d in days) d.day == today ? merged : d];
  }
}
