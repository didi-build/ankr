// Today as the phone knows it, for the planners that run beside the screens (the nudge alarms,
// the home screen widget): My rhythm's settings and today's day from the kept answers, merged with
// the logs saved here and a Going to bed still waiting to send. Null until both the settings and
// today's day are known (from the server, or kept on the phone), so nothing is planned over logs
// the phone hasn't seen.

import '../core/day_rules.dart';
import '../core/types.dart';
import '../view/local_logs.dart';
import 'api.dart';
import 'data_cache.dart';
import 'models.dart';
import 'outbox.dart';
import 'queries.dart';

typedef PhoneToday = ({
  DayView view,
  SettingsView settings,
  String zone,
  int now,
  int? pendingCloseAt,
});

PhoneToday? todayOnPhone({
  required DataCache cache,
  required AnkrApi api,
  required Outbox outbox,
  required String zone,
  required Clock clock,
}) {
  final settings = cache.peek(settingsQuery(api));
  if (!settings.hasData) return null;
  final known = settings.data!;
  final cutoff = known.dayCutoffMinutes;
  final now = clock.now();
  final day = dayFor(now, zone, cutoff);
  final server = cache.peek(dayQuery(api, day));
  if (!server.hasData) return null;
  final local = [...outbox.delivered, ...outbox.items];
  final merged = withLocalLogs(
    server.data!,
    local: local,
    zone: zone,
    cutoffMinutes: cutoff,
  );
  final bed = local
      .whereType<CloseDayItem>()
      .where((item) => item.day == day)
      .firstOrNull;
  return (
    view: merged,
    settings: known,
    zone: zone,
    now: now,
    pendingCloseAt: bed?.createdAt,
  );
}
