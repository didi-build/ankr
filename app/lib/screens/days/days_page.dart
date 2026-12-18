// Looking back wired to data (the web's src/app/pages/DaysPage.tsx): the last four weeks through
// the cache (kept on the phone, so it draws at once), with this phone's waiting and just-sent
// logs added to today, so a log saved offline counts here too.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../theme/rhythm.dart';
import '../../ui/minute_tick.dart';
import '../../view/days.dart';
import '../../view/local_logs.dart';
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
              return QueryBuilder<List<DayView>>(
                cache: services.cache,
                query: recentDaysQuery(services.api, today),
                builder: (context, loaded) {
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
                    tab: _tab,
                    loading: loaded is Loading,
                    week: buildWeek(days, today, zone, cutoff),
                    summary: buildSummary(days, today, zone, cutoff, timing),
                    // The photo day strips come with the next change.
                    photos: const _PhotosSoon(),
                    onTab: (tab) => setState(() => _tab = tab),
                  );
                },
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

class _PhotosSoon extends StatelessWidget {
  const _PhotosSoon();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(8),
    child: Text(
      'Photo strips are on their way.',
      style: TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: RhythmColors.inkMuted,
      ),
    ),
  );
}
