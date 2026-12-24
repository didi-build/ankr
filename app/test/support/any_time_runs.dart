// Runs made by hand (ADR 0042) as the server and the phone hold them, for tests: Monday
// 2026-12-14 in Toronto.

import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';

const _day = '2026-12-14';

/// [clock] ("17:30") on that Monday, UTC ms.
int mondayAt(String clock) =>
    DateTime.parse('${_day}T${clock}Z').millisecondsSinceEpoch + 5 * 3600000;

final _names = {
  for (final t in defaultRoutines.commitments.single.tasks) t.id: t.name,
};

List<Map<String, Object?>> _ticks(Map<String, String> done) => [
  for (final MapEntry(:key, :value) in done.entries)
    {
      'taskId': key,
      'name': _names[key] ?? key,
      'plannedMinutes': 3,
      'status': 'done',
      'startedAt': null,
      'at': mondayAt(value),
    },
];

/// The usual gym (rings 8:00), with the steps in [done] ticked at their times.
DayRun usualGym({
  String id = 'usual',
  Map<String, String> done = const {},
  String? startedAt = '08:01',
  String? arrivedAt,
  bool skipped = false,
}) => DayRun(
  id: id,
  day: _day,
  updatedAt: 1,
  body: {
    'kind': 'commitment',
    'commitmentId': 'gym',
    'rangAt': mondayAt('08:00'),
    'snoozedMinutes': 0,
    'startedAt': startedAt == null ? null : mondayAt(startedAt),
    'arrivedAt': arrivedAt == null ? null : mondayAt(arrivedAt),
    'skipped': skipped,
    'tasks': _ticks(done),
  },
);

/// A run made by hand; the gym unless [of] says otherwise.
DayRun byHand({
  String id = 'hand',
  String of = 'commitment',
  String commitmentId = 'gym',
  String name = 'Gym',
  List<RoutineTask>? tasks,
  bool timed = true,
  String startAt = '17:30',
  String endAt = '18:30',
  String? startedAt,
  String? arrivedAt,
  bool skipped = false,
  Map<String, String> done = const {},
}) => DayRun(
  id: id,
  day: _day,
  updatedAt: 1,
  body: {
    'kind': 'commitment',
    'commitmentId': commitmentId,
    'rangAt': startedAt == null ? 0 : mondayAt(startedAt),
    'snoozedMinutes': 0,
    'startedAt': startedAt == null ? null : mondayAt(startedAt),
    'arrivedAt': arrivedAt == null ? null : mondayAt(arrivedAt),
    'skipped': skipped,
    'tasks': _ticks(done),
    'plan': {
      'name': name,
      'startAt': mondayAt(startAt),
      'tasks': [
        for (final t in tasks ?? defaultRoutines.commitments.single.tasks)
          {'id': t.id, 'name': t.name, 'minutes': t.minutes},
      ],
    },
    'once': {'of': of, 'timed': timed, 'endAt': mondayAt(endAt)},
  },
);

/// [run] as the server answers it.
Map<String, Object?> asAnswered(DayRun run) => {
  'id': run.id,
  'day': run.day,
  'updatedAt': run.updatedAt,
  'body': run.body,
};
