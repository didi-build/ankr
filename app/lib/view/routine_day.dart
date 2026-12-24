// The wake alarm and time commitments on Today (ADR 0031; board screen 5, locked by Didi
// 2026-12-20): the morning's routine rows above the food timeline, and the headline while getting
// ready.
//
//   7:45  Up           Wake alarm · up at 7:52
//   8:00  Get ready for gym              2 of 5   (tap: each task with its done time)
//   8:30  Gym          8:30 to 9:30 · commitment
//
// Once there: "Ready for gym · 5 of 5" and "Gym · Arrived 8:28" (early or late is only on Trends). While
// the checklist runs (until the commitment is over, ADR 0038), the headline is "22 min until gym" with "2 of 5 ready · 3 min ahead".
//
// A commitment that didn't happen, by "Not today" or by its time passing with no arrival, isn't
// shown (Didi, 2026-12-23; ADR 0038). What was ticked of a shared routine on the way stays, under
// the routine's own name: "Getting ready · 2 of 3" (ADR 0039).
//
// A run the user deleted (ADR 0040) takes its rows with it, plan and all: that day didn't have it.
//
// Pure: the plan comes from the routines (lib/core/routines.dart), what happened from the day's
// runs (the phone's outbox, then the server's).

import '../core/local_time.dart';
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import 'format.dart';
import 'get_ready.dart' show minutesUntil;

/// One copy of each run, the newest `updatedAt` (the phone's or the server's); a deleted one stays
/// deleted, whatever comes later.
List<DayRun> newestRuns(Iterable<DayRun> runs) {
  final byId = <String, DayRun>{};
  for (final r in runs) {
    final had = byId[r.id];
    if (had == null ||
        (r.deleted && !had.deleted) ||
        (r.deleted == had.deleted && r.updatedAt > had.updatedAt)) {
      byId[r.id] = r;
    }
  }
  return byId.values.toList();
}

/// The runs of [day], newest copy of each.
List<DayRun> runsOfDay(String day, Iterable<DayRun> runs) =>
    newestRuns(runs.where((r) => r.day == day));

/// A row of the morning, above the food timeline.
sealed class RoutineRow {
  const RoutineRow({required this.time});

  /// "7:45"
  final String time;
}

/// The wake alarm: "Up", "Wake alarm · up at 7:52".
final class WakeRow extends RoutineRow {
  const WakeRow({required super.time, required this.line, this.upAt, this.run});

  final String line;

  /// "7:52", once up.
  final String? upAt;

  /// Up (filled dot) or still to come (ring).
  bool get up => upAt != null;

  /// What Delete removes, once up.
  final DayRun? run;
}

/// One get-ready task inside the block.
class ReadyLine {
  const ReadyLine({
    required this.name,
    required this.trailing,
    this.done = false,
    this.skipped = false,
    this.at,
  });

  final String name;

  /// Its done time ("8:05"), "skipped", or "~5 min".
  final String trailing;
  final bool done;
  final bool skipped;

  /// When it was done (UTC ms); null unless [done].
  final int? at;
}

/// The get-ready block before a commitment; it opens to show each task.
final class ReadyBlock extends RoutineRow {
  const ReadyBlock({
    required super.time,
    required this.id,
    required this.title,
    required this.status,
    required this.tasks,
    this.progress,
    this.active = false,
    this.finished = false,
    this.runId,
    this.name = '',
    this.arrivedAt,
    this.run,
  });

  /// The commitment's id, with the routine's on a routine kept without its commitment.
  final String id;

  /// "Get ready for gym", "Ready for gym", "Getting ready".
  final String title;

  /// "~20 min", "Rang 8:00", "2 of 5".
  final String status;

  /// Done over all, while the checklist runs; null otherwise.
  final double? progress;

  /// The checklist is running: the block is outlined and opens the checklist.
  final bool active;

  /// Arrived, or a routine kept without its commitment.
  final bool finished;
  final List<ReadyLine> tasks;

  /// The run to open the checklist on, while it runs.
  final String? runId;

  /// What Delete calls it ("Gym", "Getting ready") and removes, once [finished].
  final String name;
  final DayRun? run;

  /// "8:28", once there.
  final String? arrivedAt;
}

/// The commitment itself: "Gym", "8:30 to 9:30 · commitment" or "Arrived 8:28".
final class CommitmentRow extends RoutineRow {
  const CommitmentRow({
    required super.time,
    required this.name,
    required this.line,
    this.over = false,
  });

  final String name;
  final String line;

  /// Arrived: drawn quieter.
  final bool over;
}

/// Today's headline while a checklist runs.
class ReadyHead {
  const ReadyHead({
    required this.runId,
    required this.headline,
    required this.sub,
  });

  final String runId;

  /// "22 min until gym", "3 min late for gym".
  final String headline;

  /// "2 of 5 ready · 3 min ahead"
  final String sub;
}

class RoutineDay {
  const RoutineDay({this.rows = const [], this.head});

  final List<RoutineRow> rows;
  final ReadyHead? head;

  bool get isEmpty => rows.isEmpty;
}

/// The morning of [day] from [routines] and the day's [runs], at [now] in [zone].
RoutineDay buildRoutineDay({
  required Routines? routines,
  required String day,
  required List<DayRun> runs,
  required String zone,
  required int now,
}) {
  if (routines == null) return const RoutineDay();
  int at(int minutes) => instantOf(day, minutes, zone);

  String clockOf(int minutes) => minuteAsClock(minutes).time;

  /// The newest run that fits, and whether the only ones that do were deleted.
  ({DayRun? run, bool deleted}) newest(bool Function(DayRun) test) {
    DayRun? best;
    var deleted = false;
    for (final r in runs.where(test)) {
      if (r.deleted) {
        deleted = true;
      } else if (best == null || r.updatedAt > best.updatedAt) {
        best = r;
      }
    }
    return (run: best, deleted: deleted && best == null);
  }

  final rows = <RoutineRow>[];
  ReadyHead? head;

  final wake = newest((r) => r.kind == 'wake');
  if (wakesOn(routines, day) && !wake.deleted) {
    final run = wake.run;
    final upAt = run?.body['upAt'];
    final rangAt = run?.body['rangAt'];
    rows.add(
      WakeRow(
        time: clockOf(wakeMinutesOn(routines.wake, isoWeekday(day))),
        upAt: upAt is int ? clockTime(upAt, zone) : null,
        run: upAt is int ? run : null,
        line: upAt is int
            ? 'Wake alarm · up at ${clockTime(upAt, zone)}'
            : rangAt is int
            ? 'Wake alarm · rang ${clockTime(rangAt, zone)}'
            : 'Wake alarm',
      ),
    );
  }

  for (final c in commitmentsOn(routines, day)) {
    final (:run, :deleted) = newest(
      (r) => r.kind == 'commitment' && r.body['commitmentId'] == c.id,
    );
    if (deleted) continue;
    final body = run?.body ?? const <String, Object?>{};
    // Once it has rung, the start it rang for: a new time set later today doesn't make this
    // arrival early or late.
    final startAt = run == null
        ? at(c.startMinutes)
        : keptPlan(run)?.startAt ?? at(c.startMinutes);
    final place = inLine(c.name);
    final lines = readyLines(c.tasks, body, zone);
    final total = lines.length;
    final done = lines.where((l) => l.done).length;
    final rangAt = body['rangAt'];
    final startedAt = body['startedAt'];
    final arrivedAt = body['arrivedAt'];
    final arrived = arrivedAt is int;
    final didNotHappen =
        !arrived && (body['skipped'] == true || now >= at(c.endMinutes));
    if (didNotHappen) {
      for (final r in routinesDone(c, routines.shared, body, zone)) {
        rows.add(
          ReadyBlock(
            time: clockOf(ringMinutes(c)),
            id: '${c.id}/${r.routineId}',
            title: r.name,
            status: '${r.done.length} of ${r.total}',
            tasks: r.done,
            finished: true,
            name: r.name,
            run: run,
          ),
        );
      }
      continue;
    }
    final running = startedAt is int && !arrived;

    final String status;
    if (arrivedAt is int) {
      status = '$done of $total';
    } else if (running) {
      status = '$done of $total';
    } else if (rangAt is int) {
      status = 'Rang ${clockTime(rangAt, zone)}';
    } else {
      status = '~${taskMinutes(c.tasks.map((t) => t.minutes))} min';
    }

    rows.add(
      ReadyBlock(
        time: clockOf(ringMinutes(c)),
        id: c.id,
        title: arrivedAt is int ? 'Ready for $place' : 'Get ready for $place',
        status: status,
        tasks: lines,
        progress: running && total > 0 ? done / total : null,
        active: running,
        finished: arrived,
        runId: running ? run!.id : null,
        name: c.name,
        arrivedAt: arrivedAt is int ? clockTime(arrivedAt, zone) : null,
        run: arrived ? run : null,
      ),
    );
    rows.add(
      CommitmentRow(
        time: clockOf(c.startMinutes),
        name: c.name,
        over: arrived,
        line: arrivedAt is int
            ? 'Arrived ${clockTime(arrivedAt, zone)}'
            : '${clockOf(c.startMinutes)} to ${clockOf(c.endMinutes)} · commitment',
      ),
    );

    if (running && head == null) {
      final left = minutesUntil(startAt, now);
      final open = [
        for (final (i, t) in c.tasks.indexed)
          if (!lines[i].done && !lines[i].skipped) t.minutes,
      ];
      final pace = paceMinutes(left < 0 ? 0 : left, open);
      head = ReadyHead(
        runId: run!.id,
        headline: left >= 0
            ? '$left min until $place'
            : '${-left} min late for $place',
        sub:
            '$done of $total ready · ${pace >= 0 ? '$pace min ahead' : '${-pace} min behind'}',
      );
    }
  }
  return RoutineDay(rows: rows, head: head);
}

/// [day]'s [minutes] after local midnight in [zone], as an instant.
int instantOf(String day, int minutes, String zone) {
  final d = parseDayKey(day);
  return zonedTimeToUtc(
    LocalParts(
      year: d.year,
      month: d.month,
      day: d.day,
      hour: minutes ~/ 60,
      minute: minutes % 60,
    ),
    zone,
  );
}

/// A commitment run's task events (`body.tasks`) by task id.
Map<String, Map<String, Object?>> taskEvents(Map<String, Object?> body) => {
  for (final e in (body['tasks'] as List?) ?? const [])
    if (e is Map && e['taskId'] is String)
      e['taskId'] as String: e.cast<String, Object?>(),
};

/// The planned [tasks] in order with what the run did to each, then any task the run did that
/// the plan no longer has (renamed or removed since).
List<ReadyLine> readyLines(
  List<RoutineTask> tasks,
  Map<String, Object?> body,
  String zone,
) {
  final events = taskEvents(body);
  return [
    for (final t in tasks) _line(t.name, t.minutes, events.remove(t.id), zone),
    for (final e in events.values)
      _line(
        e['name'] as String? ?? '',
        (e['plannedMinutes'] as int?) ?? 0,
        e,
        zone,
      ),
  ];
}

/// A shared routine's part of a checklist: its ticked steps, of how many it has there.
typedef RoutineDone = ({
  String routineId,
  String name,
  int total,
  List<ReadyLine> done,
});

/// The [shared] routines with a step ticked in a run of [c], in the order [c] has them. What a day
/// keeps of a commitment that didn't happen: the commitment's own tasks go with it. Goes by
/// today's settings, since a run doesn't keep which routine a task came from.
List<RoutineDone> routinesDone(
  Commitment c,
  List<SharedRoutine> shared,
  Map<String, Object?> body,
  String zone,
) {
  final events = taskEvents(body);
  final ids = {for (final t in c.tasks) ?t.link?.routineId};
  return [
    for (final id in ids)
      for (final routine in shared.where((r) => r.id == id))
        if ([
              for (final t in c.tasks)
                if (t.link?.routineId == id)
                  _line(t.name, t.minutes, events[t.id], zone),
            ]
            case final lines when lines.any((l) => l.done))
          (
            routineId: id,
            name: routine.name,
            total: lines.length,
            done: [
              for (final l in lines)
                if (l.done) l,
            ],
          ),
  ];
}

ReadyLine _line(
  String name,
  int minutes,
  Map<String, Object?>? event,
  String zone,
) {
  final status = event?['status'];
  final at = event?['at'];
  if (status == 'done' && at is int) {
    return ReadyLine(
      name: name,
      trailing: clockTime(at, zone),
      done: true,
      at: at,
    );
  }
  if (status == 'skipped') {
    return ReadyLine(name: name, trailing: 'skipped', skipped: true);
  }
  if (status == 'later') {
    return ReadyLine(
      name: name,
      trailing: at is int ? 'done later ${clockTime(at, zone)}' : 'later',
      done: true,
      at: at is int ? at : null,
    );
  }
  return ReadyLine(name: name, trailing: '~$minutes min');
}

/// [lines] as they happened: done ones by the time they were done, then skipped ones, then any
/// left open, both in the plan's order.
List<ReadyLine> inDoneOrder(List<ReadyLine> lines) {
  final done =
      [
        for (final (i, l) in lines.indexed)
          if (l.done) (i, l),
      ]..sort((a, b) {
        final byTime = (a.$2.at ?? 0).compareTo(b.$2.at ?? 0);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
  return [
    for (final (_, l) in done) l,
    for (final l in lines)
      if (l.skipped) l,
    for (final l in lines)
      if (!l.done && !l.skipped) l,
  ];
}

/// A commitment as it was planned on the day it rang.
typedef RunPlan = ({String name, int startAt, List<RoutineTask> tasks});

/// The plan [run] kept from when it rang; null on runs from before 2026-12-22.
RunPlan? keptPlan(DayRun run) {
  if (run.body['plan'] case {
    'name': final String name,
    'startAt': final int startAt,
    'tasks': final List<Object?> tasks,
  }) {
    return (
      name: name,
      startAt: startAt,
      tasks: [
        for (final t in tasks)
          if (t case {
            'id': final String id,
            'name': final String name,
            'minutes': final int minutes,
          })
            RoutineTask(id: id, name: name, minutes: minutes),
      ],
    );
  }
  return null;
}

/// The plan [run] rang for, so changing the gym's time or tasks in My rhythm leaves past days as
/// they were. Null when the run has no ring time.
///
/// For runs that didn't keep it, the start is worked back from the ring
/// (an alarm rings its tasks and buffer before the start), and the names and tasks come from
/// [today], the commitment as it is now. An alarm that rang late (planned after its ring time)
/// then gets a slightly later start than it had.
RunPlan? planOfRun(DayRun run, Commitment? today) {
  if (keptPlan(run) case final kept?) return kept;
  final body = run.body;
  final rangAt = body['rangAt'];
  if (rangAt is! int) return null;
  final tasks = today?.tasks ?? const <RoutineTask>[];
  final events = taskEvents(body);
  var minutes = today?.bufferMinutes ?? 0;
  for (final t in tasks) {
    minutes += (events.remove(t.id)?['plannedMinutes'] as int?) ?? t.minutes;
  }
  for (final e in events.values) {
    minutes += (e['plannedMinutes'] as int?) ?? 0;
  }
  return (
    name: today?.name ?? 'Commitment',
    startAt: rangAt + minutes * 60000,
    tasks: tasks,
  );
}
