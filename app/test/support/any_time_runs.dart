// Runs made by hand (ADR 0042) as the server and the phone hold them, for tests: Monday
// 2026-12-14 in Toronto.

import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';

/// The starter settings without "Mental preparation" (ADR 0054), for rules that don't touch it: the
/// gym's five tasks are 25 minutes, and it rings at 8:00.
Routines get bareRoutines => defaultRoutines.copyWith(
  commitments: [
    for (final c in defaultRoutines.commitments)
      c.copyWith(tasks: withoutPrep(c.tasks)),
  ],
);

const _day = '2026-12-14';

/// [clock] ("17:30") on that Monday, UTC ms.
int mondayAt(String clock) =>
    DateTime.parse('${_day}T${clock}Z').millisecondsSinceEpoch + 5 * 3600000;

final _names = {
  for (final t in bareRoutines.commitments.single.tasks) t.id: t.name,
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
  String? aim,
  String? leaveAt,
  String? leftAt,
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
      if (leaveAt != null) 'leaveAt': mondayAt(leaveAt),
      'tasks': [
        for (final t in tasks ?? bareRoutines.commitments.single.tasks)
          {'id': t.id, 'name': t.name, 'minutes': t.minutes},
      ],
    },
    if (leftAt != null) 'leftAt': mondayAt(leftAt),
    'once': {'of': of, 'timed': timed, 'endAt': mondayAt(endAt), 'aim': ?aim},
  },
);

/// [run] as the server answers it.
Map<String, Object?> asAnswered(DayRun run) => {
  'id': run.id,
  'day': run.day,
  'updatedAt': run.updatedAt,
  'body': run.body,
};

/// Set just once (ADR 0043) for Tuesday 2026-12-15 or [date]: a movie at 3:00 pm, 30 min away, there 5
/// min early, with "Getting ready" and a bag to pack. Leaves at 2:25, rings at 2:12.
Commitment movie({
  String date = '2026-12-15',
  List<String> skips = const [],
  int? wakeMinutes,
}) => Commitment(
  id: 'movie',
  name: 'Movie',
  startMinutes: 15 * 60,
  endMinutes: 16 * 60,
  days: 0,
  bufferMinutes: 5,
  on: true,
  tripMinutes: 30,
  date: date,
  skips: skips,
  wakeMinutes: wakeMinutes,
  tasks: [
    bareRoutines.commitments.single.tasks.first,
    const RoutineTask(id: 'dress', name: 'Get dressed', minutes: 5),
    const RoutineTask(id: 'snacks', name: 'Pack snacks', minutes: 5),
  ],
);

/// The run of [movie] on that Monday.
DayRun movieRun({
  String startedAt = '14:12',
  String? leftAt,
  String? arrivedAt,
  Map<String, String> done = const {},
}) => DayRun(
  id: 'movie-run',
  day: _day,
  updatedAt: 1,
  body: {
    'kind': 'commitment',
    'commitmentId': 'movie',
    'rangAt': mondayAt('14:12'),
    'snoozedMinutes': 0,
    'startedAt': mondayAt(startedAt),
    'leftAt': ?(leftAt == null ? null : mondayAt(leftAt)),
    'arrivedAt': arrivedAt == null ? null : mondayAt(arrivedAt),
    'skipped': false,
    'tasks': _ticks(done),
    'plan': {
      'name': 'Movie',
      'startAt': mondayAt('15:00'),
      'leaveAt': mondayAt('14:25'),
      'oneTime': true,
      'tasks': [
        for (final t in movie().tasks)
          {'id': t.id, 'name': t.name, 'minutes': t.minutes},
      ],
    },
  },
);
