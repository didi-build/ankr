// Looking back wired to data (the web's src/app/pages/DaysPage.tsx): the last four weeks through
// the cache (kept on the phone, so it draws at once), with this phone's waiting and just-sent
// logs added to today, so a log saved offline counts here too. Tapping a log on a day strip opens
// that day's bottom sheet on it (a swipe moves through the day's photos), which hides the nav while it is up; Android's back closes it.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../shell/app_shell.dart';
import '../../ui/day_strip.dart';
import '../../ui/entry_sheet.dart';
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

  /// The entry whose sheet is open.
  String? _openId;
  final _sheet = GlobalKey<EntrySheetState>();

  void _open(String id) {
    setState(() => _openId = id);
    final shell = ShellScope.of(context);
    shell.setOverlay(true);
    shell.setBack(() => _sheet.currentState?.close());
  }

  void _closing() {
    final shell = ShellScope.of(context);
    shell.setOverlay(false);
    shell.setBack(null);
  }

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
                  // The day holding the open log: its sheet swipes through all of that day.
                  final openDay = _openId == null
                      ? null
                      : days
                            .where((d) => d.entries.any((e) => e.id == _openId))
                            .firstOrNull;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      DaysScreen(
                        onRefresh: services.refresh,
                        tab: _tab,
                        loading: loaded is Loading,
                        week: buildWeek(days, today, zone, cutoff),
                        summary: buildSummary(
                          days,
                          today,
                          zone,
                          cutoff,
                          timing,
                        ),
                        photos: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final strip in buildStrips(
                              days,
                              today,
                              zone,
                              cutoff,
                            ))
                              Padding(
                                key: ValueKey(strip.label),
                                padding: const EdgeInsets.only(bottom: 10),
                                child: DayStrip(day: strip, onOpenLog: _open),
                              ),
                          ],
                        ),
                        onTab: (tab) => setState(() => _tab = tab),
                      ),
                      if (openDay != null)
                        EntrySheet(
                          key: _sheet,
                          sheet: buildDaySheet(openDay, _openId!, zone),
                          onClosing: _closing,
                          onClose: () => setState(() => _openId = null),
                        ),
                    ],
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
