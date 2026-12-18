// Today wired to data: the day a log right now counts for, drawn at once from the cache (kept on
// the phone, so even a cold open with no signal shows the last known day) and refreshed behind
// it, re-shaped each minute so the countdown moves (the web's src/app/pages/TodayPage.tsx).
//
// Going to bed goes through the outbox, so the day closes on screen at once, with or without
// signal; the close is remembered here until the server's answer has it too, so the screen never
// steps back to "Winding down" in between.

import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/alerts.dart';
import '../../core/entry_rules.dart';
import '../../core/day_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/outbox.dart';
import '../../data/queries.dart';
import '../../shell/app_shell.dart';
import '../../shell/routes.dart';
import '../../ui/minute_tick.dart';
import '../../view/format.dart';
import '../../view/local_logs.dart';
import '../../view/today.dart';
import 'today_screen.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  /// Going to bed tapped on this phone, by day, until the server's answer shows the close.
  final _bedAt = <String, int>{};

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final shell = ShellScope.of(context);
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
              final day = dayFor(now, zone, cutoff);
              return QueryBuilder<DayView>(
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
                    ),
                  Failed() => TodayScreen(
                    dateLabel: dayLabel(day),
                    headline: 'Can’t reach Ankr',
                    sub: 'Check your connection. Ankr tries again when you come back to it.',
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
                  ),
                },
              );
            },
          );
        },
      ),
    );
  }

  /// Whether this phone holds logs of [day] that the server hasn't answered with.
  bool _savedHere(AppServices services, String day, String zone, int cutoff) =>
      withLocalLogs(
        DayView(day: day, closed: null, entries: const []),
        local: [...services.outbox.delivered, ...services.outbox.items],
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
  }) {
    if (data.closed != null) _bedAt.remove(data.day);
    final outbox = services.outbox;
    // Logs saved on this phone show at once, before the server has them (ADR 0010).
    final day = withLocalLogs(
      data,
      local: [...outbox.delivered, ...outbox.items],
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
    return TodayScreen(
      dateLabel: view.dateLabel,
      headline: view.headline,
      countdown: view.countdown,
      sub: view.sub,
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
