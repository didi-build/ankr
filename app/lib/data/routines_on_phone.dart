// The wake alarm and commitments as the phone knows them (ADR 0031): the newest ones saved here
// and not yet confirmed by the server win; otherwise the server's last answer, kept on the phone.
// Null until one of them is known, so nothing is planned from a guess.

import '../core/routines.dart';
import 'api.dart';
import 'data_cache.dart';
import 'models.dart' show DayRun;
import 'outbox.dart';
import 'queries.dart';
import '../view/routine_day.dart' show runsOfDay;

Routines? routinesOnPhone({
  required DataCache cache,
  required AnkrApi api,
  required Outbox outbox,
}) => outbox.latestRoutines ?? cache.peek(routinesQuery(api)).data;

/// The alarm runs this phone holds: waiting to send, just sent (the server may not answer with
/// them yet), or the mark of one being deleted.
List<DayRun> runsOnPhone(Outbox outbox) => [
  for (final item in outbox.local.whereType<RunItem>()) item.run,
];

/// Every run of [day] known here, the newest copy of each: this phone's, and the server's last
/// answer.
List<DayRun> runsToday({
  required DataCache cache,
  required AnkrApi api,
  required Outbox outbox,
  required String day,
}) => runsOfDay(day, [
  ...runsOnPhone(outbox),
  ...cache.peek(runsQuery(api, day)).data ?? const [],
]);
