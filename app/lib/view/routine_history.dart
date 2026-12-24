// The wake alarm and commitments on Looking back (ADR 0031; board screen 7, locked by Didi
// 2026-12-20). Week: each day's wake time and how each commitment went, as a tile among the
// meal photos ("3/5") with a caption and, on a tap, each task in the order it was done. Early or
// late is only on Trends (Didi, 2026-12-22), and always against the start planned that day.
// One that didn't happen isn't on the week, whether said or not (Didi, 2026-12-23; ADR 0038). What
// was ticked of a shared routine on the way is, under the routine's own name (ADR 0039).
// Trends: on time N of M this week, and how long getting ready really takes against the plan,
// with the one ~time most worth changing.
//
// Pure: the day's runs in (the phone's and the server's, newest copy of each), and the routines
// for names, start times and the plan.

import '../core/local_time.dart' show addDays;
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import 'format.dart';
import 'routine_day.dart';

/// One commitment on one day, or a routine done for one that didn't happen.
typedef CommitmentDay = ({
  /// The run's id, with the routine's on a routine without its commitment.
  String id,

  /// What Delete removes (ADR 0040).
  DayRun run,

  /// "Gym", "Getting ready"
  String name,

  /// Where its tile sits on the day strip: hours since the day's midnight.
  double hour,

  /// The tile's time: the arrival ("8:28"), or a routine's last ticked step.
  String time,

  /// "3/5"
  String count,

  /// "Gym at 8:28 · 5 of 5 tasks", "Getting ready · 2 of 3 tasks".
  String caption,

  /// In the order they were done, then the skipped and open ones.
  List<ReadyLine> tasks,

  /// "At the gym 8:28"; null on a routine without its commitment.
  String? arrival,
});

/// One day's routine on Looking back.
typedef RoutineHistoryDay = ({
  /// "Up 7:52", or null.
  String? up,
  List<CommitmentDay> commitments,
});

/// Each day's wake time and commitments from [runs] (already the newest copy of each).
Map<String, RoutineHistoryDay> buildRoutineHistory(
  List<DayRun> runs,
  Routines? routines,
  String zone,
) {
  final byDay = <String, List<DayRun>>{};
  for (final r in runs) {
    if (!r.deleted) (byDay[r.day] ??= []).add(r);
  }
  return {
    for (final MapEntry(key: day, value: dayRuns) in byDay.entries)
      day: _day(day, dayRuns, routines, zone),
  };
}

RoutineHistoryDay _day(
  String day,
  List<DayRun> runs,
  Routines? routines,
  String zone,
) {
  String? up;
  for (final r in runs) {
    final upAt = r.body['upAt'];
    if (r.kind == 'wake' && upAt is int) up = 'Up ${clockTime(upAt, zone)}';
  }
  final commitments = [
    for (final r in runs)
      if (r.kind == 'commitment')
        if (r.body['arrivedAt'] is int)
          ?_commitment(day, r, routines, zone)
        else
          ..._routines(day, r, routines, zone),
  ]..sort((a, b) => a.hour.compareTo(b.hour));
  return (up: up, commitments: commitments);
}

/// What was ticked of each shared routine in [run], whose commitment didn't happen.
List<CommitmentDay> _routines(
  String day,
  DayRun run,
  Routines? routines,
  String zone,
) {
  final id = run.body['commitmentId'];
  final c = routines?.commitments.where((c) => c.id == id).firstOrNull;
  if (routines == null || c == null) return const [];
  return [
    for (final r in routinesDone(c, routines.shared, run.body, zone))
      if (inDoneOrder(r.done) case final lines)
        if (lines.last.at case final at?)
          (
            id: '${run.id}/${r.routineId}',
            run: run,
            name: r.name,
            hour: (at - instantOf(day, 0, zone)) / 3600000,
            time: clockTime(at, zone),
            count: '${lines.length}/${r.total}',
            caption: '${r.name} · ${lines.length} of ${r.total} tasks',
            tasks: lines,
            arrival: null,
          ),
  ];
}

/// [run]'s commitment, once arrived at.
CommitmentDay? _commitment(
  String day,
  DayRun run,
  Routines? routines,
  String zone,
) {
  final body = run.body;
  final arrivedAt = body['arrivedAt'];
  if (arrivedAt is! int) return null;
  final id = body['commitmentId'];
  final plan = planOfRun(
    run,
    routines?.commitments.where((c) => c.id == id).firstOrNull,
  );
  if (plan == null) return null;
  final name = plan.name;
  final place = inLine(name);
  final lines = inDoneOrder(readyLines(plan.tasks, body, zone));
  final done = lines.where((l) => l.done).length;
  final tasks = '$done of ${lines.length} tasks';
  final clock = clockTime(arrivedAt, zone);
  return (
    id: run.id,
    run: run,
    name: name,
    hour: (arrivedAt - instantOf(day, 0, zone)) / 3600000,
    time: clock,
    count: '$done/${lines.length}',
    caption: '$name at $clock · $tasks',
    tasks: lines,
    arrival: 'At the $place $clock',
  );
}

/// One task's real time against its plan.
typedef TaskTrend = ({String id, String name, int planned, int? real});

/// Trends › the commitment.
typedef CommitmentTrend = ({
  String commitmentId,

  /// "Gym"
  String name,

  /// Arrived on time, late, or not at all, on each day of the last week it rang, oldest first.
  List<bool> onTime,

  /// "~28 min", or null before any task has a real time.
  String? realTotal,
  int plannedTotal,
  List<TaskTrend> tasks,

  /// The task whose ~time is furthest under its real time (by 2 min or more), to change.
  TaskTrend? suggest,
});

/// Real minutes a done task took: from becoming current to done.
int? _minutes(Map<String, Object?> event) {
  final startedAt = event['startedAt'];
  final at = event['at'];
  if (event['status'] != 'done' || startedAt is! int || at is! int) return null;
  if (at < startedAt) return null;
  return ((at - startedAt) / 60000).round();
}

/// The first commitment with runs in [runs] (the last four weeks), against [routines].
CommitmentTrend? buildCommitmentTrend(
  List<DayRun> runs,
  Routines? routines,
  String today,
  String zone,
) {
  if (routines == null) return null;
  for (final c in routines.commitments) {
    final mine = [
      for (final r in runs)
        if (r.kind == 'commitment' &&
            r.body['commitmentId'] == c.id &&
            !r.deleted)
          r,
    ]..sort((a, b) => a.day.compareTo(b.day));
    if (mine.isEmpty) continue;

    final week = addDays(today, -6);
    final onTime = [
      for (final r in mine)
        if (r.day.compareTo(week) >= 0 && r.day.compareTo(today) <= 0)
          () {
            final arrivedAt = r.body['arrivedAt'];
            final plan = planOfRun(r, c);
            return arrivedAt is int &&
                plan != null &&
                arrivedAt <= plan.startAt;
          }(),
    ];

    final real = <String, List<int>>{};
    for (final r in mine) {
      for (final MapEntry(:key, :value) in taskEvents(r.body).entries) {
        final m = _minutes(value);
        if (m != null) (real[key] ??= []).add(m);
      }
    }
    final tasks = [
      for (final t in c.tasks)
        (
          id: t.id,
          name: t.name,
          planned: t.minutes,
          real: real[t.id] == null
              ? null
              : (real[t.id]!.reduce((a, b) => a + b) / real[t.id]!.length)
                    .round(),
        ),
    ];
    final known = tasks.where((t) => t.real != null);
    TaskTrend? suggest;
    for (final t in known) {
      final over = t.real! - t.planned;
      if (over >= 2 &&
          (suggest == null || over > suggest.real! - suggest.planned)) {
        suggest = t;
      }
    }
    return (
      commitmentId: c.id,
      name: c.name,
      onTime: onTime,
      realTotal: known.isEmpty
          ? null
          : '~${tasks.fold(0, (sum, t) => sum + (t.real ?? t.planned))} min',
      plannedTotal: taskMinutes(c.tasks.map((t) => t.minutes)),
      tasks: tasks,
      suggest: suggest,
    );
  }
  return null;
}

/// [routines] with commitment [commitmentId]'s task [taskId] at [minutes].
Routines withTaskMinutes(
  Routines routines,
  String commitmentId,
  String taskId,
  int minutes,
) => routines.copyWith(
  commitments: [
    for (final c in routines.commitments)
      c.id != commitmentId
          ? c
          : c.copyWith(
              tasks: [
                for (final t in c.tasks)
                  t.id == taskId ? t.copyWith(minutes: minutes) : t,
              ],
            ),
  ],
);
