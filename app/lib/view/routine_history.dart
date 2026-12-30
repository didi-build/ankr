// The wake alarm and commitments on Looking back (ADR 0031; board screen 7, locked by Didi
// 2026-12-20). Week: each day's wake time and how each commitment went, as a tile among the
// meal photos ("3/5") with a caption and, on a tap, each task in the order it was done. Early or
// late is only on Trends (Didi, 2026-12-22), and always against the start planned that day.
// One that didn't happen isn't on the week, whether said or not (Didi, 2026-12-23; ADR 0038). What
// was ticked of a shared routine on the way is, under the routine's own name (ADR 0039).
// A run made by hand (ADR 0042) is a tile at its own time, with only the steps done on it, and what it
// started with as a note. Trends counts its steps' real times, but not whether it was on time: it had
// no usual time to keep.
// Trends: on time N of M this week, and how long getting ready really takes against the plan,
// with the one ~time most worth changing. A step's real times come from every list it was on, just
// once and "Get ready now" too (ADR 0043).
//
// Pure: the day's runs in (the phone's and the server's, newest copy of each), and the routines
// for names, start times and the plan.

import '../core/local_time.dart' show addDays;
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import 'any_time.dart';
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

  /// The tile's time: when it was ("8:30"), or a routine's last ticked step.
  String time,

  /// "3/5"; empty where no steps were kept.
  String count,

  /// "Gym at 8:28 · 5 of 5 tasks", "Getting ready · 2 of 3 tasks".
  String caption,

  /// In the order they were done, then the skipped and open ones.
  List<ReadyLine> tasks,

  /// "At the gym 8:28"; null on a routine without its commitment.
  String? arrival,

  /// "2 steps done this morning": done before this one, on a tile of their own.
  String? note,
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
  bool isRoutine(DayRun r) => OnceRun.read(r)?.of == OnceOf.routine;
  final commitments = [
    for (final r in runs)
      if (r.kind == 'commitment')
        if (isRoutine(r))
          ?_alone(day, r, runs, zone)
        else if (wentAt(r.body) != null)
          ?_commitment(day, r, runs, routines, zone)
        else
          ..._routines(day, r, runs, routines, zone),
  ]..sort((a, b) => a.hour.compareTo(b.hour));
  return (up: up, commitments: commitments);
}

double _hour(String day, int at, String zone) =>
    (at - instantOf(day, 0, zone)) / 3600000;

/// A routine done on its own, once a step of it was.
CommitmentDay? _alone(String day, DayRun run, List<DayRun> runs, String zone) {
  final plan = keptPlan(run);
  if (plan == null) return null;
  // Steps added along the way count too (ADR 0048).
  final lines = readyLines(plan.tasks, run.body, zone);
  final done = inDoneOrder([
    for (final l in lines)
      if (l.done) l,
  ]);
  final at = done.lastOrNull?.at;
  if (at == null) return null;
  return (
    id: run.id,
    run: run,
    name: plan.name,
    hour: _hour(day, at, zone),
    time: clockTime(at, zone),
    count: '${done.length}/${lines.length}',
    caption: '${plan.name} · ${stepCount(done.length)}',
    tasks: done,
    arrival: null,
    note: _note(run, plan.tasks, runs, zone),
  );
}

/// "2 steps done this morning", of [tasks], before [run].
String? _note(
  DayRun run,
  List<RoutineTask> tasks,
  List<DayRun> runs,
  String zone,
) => carriedNote(_before(run, tasks, runs).values, zone);

Map<String, int> _before(
  DayRun run,
  List<RoutineTask> tasks,
  List<DayRun> runs, {
  bool justOnce = false,
}) => switch (run.body['startedAt']) {
  final int startedAt => carriedInto(
    tasks,
    run.body,
    justOnce
        ? sameSteps(tasks, runs, except: run.id, before: startedAt)
        : carriedTicks(runs, except: run.id, before: startedAt),
  ),
  _ => const {},
};

/// What was ticked of each shared routine in [run], whose commitment didn't happen.
List<CommitmentDay> _routines(
  String day,
  DayRun run,
  List<DayRun> runs,
  Routines? routines,
  String zone,
) {
  final id = run.body['commitmentId'];
  // Been to later that day: the whole of the earlier try counts, not only its routine.
  final later = runs.any(
    (r) =>
        r.id != run.id &&
        r.body['commitmentId'] == id &&
        wentAt(r.body) != null,
  );
  final again = runs.any(
    (r) => (OnceRun.read(r)?.of ?? OnceOf.other) != OnceOf.other,
  );
  final c = routines?.commitments.where((c) => c.id == id).firstOrNull;
  if (routines == null || c == null) return const [];
  return [
    for (final r in (later ? allDone : routinesDone)(
      c,
      routines.shared,
      run.body,
      zone,
    ))
      if (inDoneOrder(r.done) case final lines)
        if (lines.last.at case final at?)
          (
            id: '${run.id}/${r.routineId}',
            run: run,
            name: r.name,
            hour: _hour(day, at, zone),
            time: clockTime(at, zone),
            count: again ? '${lines.length}' : '${lines.length}/${r.total}',
            caption: again
                ? '${r.name} · ${stepCount(lines.length)}'
                : '${r.name} · ${lines.length} of ${r.total} tasks',
            tasks: lines,
            arrival: null,
            note: null,
          ),
  ];
}

/// [run]'s commitment, once gone to.
CommitmentDay? _commitment(
  String day,
  DayRun run,
  List<DayRun> runs,
  Routines? routines,
  String zone,
) {
  final body = run.body;
  final ended = wentAt(body);
  if (ended == null) return null;
  final id = body['commitmentId'];
  final plan = planOfRun(
    run,
    routines?.commitments.where((c) => c.id == id).firstOrNull,
  );
  if (plan == null) return null;
  final name = plan.name;
  final place = inLine(name);
  final before = _before(run, plan.tasks, runs, justOnce: plan.oneTime);
  final lines = inDoneOrder(
    readyLines(
      [
        for (final t in plan.tasks)
          if (!before.containsKey(t.id)) t,
      ],
      body,
      zone,
    ),
  );
  final done = lines.where((l) => l.done).length + before.length;
  final total = lines.length + before.length;
  // Logged with only its time, there is nothing to count.
  final bare = (OnceRun.read(run) != null || plan.oneTime) && total == 0;
  final started = OnceRun.read(run)?.of == OnceOf.other;
  // Its own time, where the list only said when you left for it.
  final at = body['arrivedAt'] is int || OnceRun.read(run)?.timed == false
      ? ended
      : plan.startAt;
  final clock = clockTime(at, zone);
  return (
    id: run.id,
    run: run,
    name: name,
    hour: _hour(day, at, zone),
    time: clock,
    count: bare ? '' : '$done/$total',
    caption: bare
        ? '$name at $clock'
        : '$name at $clock · $done of $total tasks',
    tasks: lines,
    arrival: started
        ? 'Started $clock'
        : plan.oneTime || body['arrivedAt'] is! int
        ? wentLine(body, zone)
        : 'At the $place $clock',
    note: carriedNote(before.values, zone),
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

/// Real minutes a done task took: from becoming current to done. Null when nobody knows: never timed,
/// or ticked within seconds of the one before it, which is catching up on the list, not doing it.
int? _minutes(Map<String, Object?> event) {
  final startedAt = event['startedAt'];
  final at = event['at'];
  if (event['status'] != 'done' || startedAt is! int || at is! int) return null;
  if (at < startedAt) return null;
  final minutes = ((at - startedAt) / 60000).round();
  return minutes == 0 ? null : minutes;
}

String _words(String name) => name.trim().toLowerCase();

/// The real minutes of each of [c]'s tasks, by task id, from every list in [runs]. On [c]'s own a
/// task is known by its id, so renaming it keeps its times. On any other list, and for a step added
/// along the way, it is the same step when it has the same words: getting dressed for the movie
/// isn't putting on gym clothes.
Map<String, List<int>> _realMinutes(Commitment c, List<DayRun> runs) {
  final ids = {for (final t in c.tasks) t.id};
  final byWords = {for (final t in c.tasks) _words(t.name): t.id};
  final real = <String, List<int>>{};
  for (final r in runs) {
    if (r.kind != 'commitment' || r.deleted) continue;
    final own = r.body['commitmentId'] == c.id;
    for (final MapEntry(key: taskId, value: event) in taskEvents(
      r.body,
    ).entries) {
      final name = event['name'];
      final id = own && ids.contains(taskId)
          ? taskId
          : name is String
          ? byWords[_words(name)]
          : null;
      final minutes = _minutes(event);
      if (id != null && minutes != null) (real[id] ??= []).add(minutes);
    }
  }
  return real;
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
    // Something set just once (ADR 0043) has no usual way of going.
    if (c.date != null) continue;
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
        if (OnceRun.read(r) == null &&
            r.day.compareTo(week) >= 0 &&
            r.day.compareTo(today) <= 0)
          () {
            final at = wentAt(r.body);
            final plan = planOfRun(r, c);
            if (at == null || plan == null) return false;
            final due = r.body['arrivedAt'] is int
                ? plan.startAt
                : plan.leaveAt ?? plan.startAt;
            return at <= due;
          }(),
    ];

    final real = _realMinutes(c, runs);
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
