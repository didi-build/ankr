// The wake alarm and commitments as the phone knows them (ADR 0031): the newest ones saved here
// and not yet confirmed by the server win; otherwise the server's last answer, kept on the phone.
// Null until one of them is known, so nothing is planned from a guess.

import '../core/routines.dart';
import 'api.dart';
import 'data_cache.dart';
import 'models.dart' show DayRun;
import 'outbox.dart';
import 'queries.dart';

Routines? routinesOnPhone({
  required DataCache cache,
  required AnkrApi api,
  required Outbox outbox,
}) => outbox.latestRoutines ?? cache.peek(routinesQuery(api)).data;

/// The alarm runs this phone holds: waiting to send, or just sent (the server may not answer
/// with them yet).
List<DayRun> runsOnPhone(Outbox outbox) => [
  for (final item in [...outbox.delivered, ...outbox.items])
    if (item is RunItem)
      DayRun(
        id: item.runId,
        day: item.day,
        updatedAt: item.updatedAt,
        body: item.body,
      ),
];
