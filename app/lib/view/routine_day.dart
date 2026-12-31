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
// A commitment that didn't happen, by "Not today" or by its time passing with no word, isn't
// shown (Didi, 2026-12-23; ADR 0038). What was ticked of a shared routine on the way stays, under
// the routine's own name: "Getting ready · 2 of 3" (ADR 0039).
//
// A run the user deleted (ADR 0040) takes its rows with it, plan and all: that day didn't have it.
//
// Runs made by hand (ADR 0042) have rows of their own, each at the time it happened: a list started
// later that day is another block, with only the steps ticked on it, and "2 steps done this morning"
// for the ones it started with. Every row says when it is ([RoutineRow.at]), so Today can put it
// among the food (day_parts.dart).
//
// Pure: the plan comes from the routines (lib/core/routines.dart), what happened from the day's
// runs (the phone's outbox, then the server's).

import '../core/local_time.dart';
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import 'any_time.dart';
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
  const RoutineRow({required this.time, required this.at});

  /// "7:45"; empty with no set time.
  final String time;

  /// Where it goes on the day (UTC ms).
  final int at;
}

/// The wake alarm: "Up", "Wake alarm · up at 7:52".
final class WakeRow extends RoutineRow {
  const WakeRow({
    required super.time,
    required super.at,
    required this.line,
    this.upAt,
    this.run,
  });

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
    required super.at,
    required this.id,
    required this.title,
    required this.status,
    required this.tasks,
    this.progress,
    this.active = false,
    this.finished = false,
    this.runId,
    this.name = '',
    this.ended,
    this.run,
    this.note,
    this.planned,
  });

  /// The commitment's id, with the routine's on a routine kept without its commitment; a run's own
  /// id when made by hand.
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

  /// "Arrived 8:28", "Headed out 2:21" or "Ready 8:18", once gone.
  final String? ended;

  /// "2 steps done this morning": what it started with.
  final String? note;

  /// Getting ready alone, set for later today: a tap offers to start, move or take it off.
  final DayRun? planned;
}

/// The commitment itself: "Gym", "8:30 to 9:30 · commitment" or "Arrived 8:28".
final class CommitmentRow extends RoutineRow {
  const CommitmentRow({
    required super.time,
    required super.at,
    required this.id,
    required this.name,
    required this.line,
    this.over = false,
    this.run,
    this.planned,
    this.edits = false,
  });

  /// The commitment's id, or a run's own when made by hand.
  final String id;

  final String name;
  final String line;

  /// Just once (ADR 0043), and still to come: a tap opens its set-up page.
  final bool edits;

  /// Gone to: drawn quieter.
  final bool over;

  /// What Delete removes, where no get-ready block above it does.
  final DayRun? run;

  /// Set for later today: a tap offers to start, move or take it off.
  final DayRun? planned;
}

/// The trip to a commitment (ADR 0043): "Head out", "30 min trip", then "Headed out", which ends its
/// list (ADR 0046).
final class HeadOutRow extends RoutineRow {
  const HeadOutRow({
    required super.time,
    required super.at,
    required this.id,
    required this.line,
    this.left = false,
    this.over = false,
  });

  /// The commitment's id.
  final String id;

  final String line;

  /// Said so on the list.
  final bool left;

  /// Gone to: drawn quieter.
  final bool over;
}

/// Something set just once for tomorrow, on Today from the evening before (ADR 0043).
class NextOnce {
  const NextOnce({required this.id, required this.title, required this.line});

  final String id;

  /// "Movie at 3:00"
  final String title;

  /// "Alarm 2:05 · head out 2:25"
  final String line;
}

/// Tomorrow's shows from this hour on.
const nextOnceFromHour = 17;

/// What is set just once for the day after [day], once the evening is here, soonest first.
List<NextOnce> _tomorrow(Routines routines, String day, String zone, int now) {
  if (now < instantOf(day, nextOnceFromHour * 60, zone)) return const [];
  final next = addDays(day, 1);
  String clock(int minutes) => minuteAsClock(minutes).time;
  return [
    for (final c in commitmentsOn(routines, next))
      if (c.date != null)
        NextOnce(
          id: c.id,
          title: '${c.name} at ${clock(c.startMinutes)}',
          line: [
            if (rings(routines, c.style)) 'Alarm ${clock(ringMinutes(c))}',
            if (c.tripMinutes > 0) 'head out ${clock(leaveMinutes(c))}',
          ].join(' · '),
        ),
  ];
}

/// Today's headline while a checklist runs.
class ReadyHead {
  const ReadyHead({
    required this.runId,
    required this.headline,
    required this.sub,
  });

  final String runId;

  /// "22 min until gym", "3 min late for gym", "Off to the gym", "Getting ready".
  final String headline;

  /// "2 of 5 ready · 3 min ahead", "2 of 5 ready".
  final String sub;
}

class RoutineDay {
  const RoutineDay({this.rows = const [], this.head, this.tomorrow = const []});

  final List<RoutineRow> rows;
  final ReadyHead? head;
  final List<NextOnce> tomorrow;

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
  final byHand = [
    for (final r in runs)
      if (!r.deleted)
        if (OnceRun.read(r) case final once?)
          (run: r, once: once, state: onceState(r, once, now)),
  ];

  /// Whether commitment [id] is on its way or done today by hand.
  bool goneTo(String id) => byHand.any(
    (h) =>
        h.once.of == OnceOf.commitment &&
        h.run.body['commitmentId'] == id &&
        (h.state == OnceState.running || h.state == OnceState.there),
  );

  /// Whether the day got ready more than once, so each block counts its own steps.
  final again = byHand.any(
    (h) => h.once.of != OnceOf.other && h.state != OnceState.gone,
  );

  final wake = newest((r) => r.kind == 'wake');
  final wakeAt = wakeMinutesFor(routines, day);
  if (wakesOn(routines, day) && !wake.deleted) {
    final run = wake.run;
    final upAt = run?.body['upAt'];
    final rangAt = run?.body['rangAt'];
    rows.add(
      WakeRow(
        time: clockOf(wakeAt),
        at: at(wakeAt),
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
      (r) =>
          r.kind == 'commitment' &&
          r.body['commitmentId'] == c.id &&
          OnceRun.read(r) == null,
    );
    if (deleted) continue;
    // Gone another way today: the usual time has nothing left to say.
    if (run == null && goneTo(c.id)) continue;
    final body = run?.body ?? const <String, Object?>{};
    // Once it has rung, the start it rang for: a new time set later today doesn't make this
    // going early or late.
    final plan = run == null ? null : keptPlan(run);
    final startAt = plan?.startAt ?? at(c.startMinutes);
    final justOnce = c.date != null;
    // Its name is the user's own words for one thing ("Sam's party").
    final place = justOnce ? c.name : inLine(c.name);
    final before = body['startedAt'] as int? ?? now;
    final carried = carriedInto(
      c.tasks,
      body,
      justOnce
          ? sameSteps(c.tasks, runs, except: run?.id, before: before)
          : carriedTicks(runs, except: run?.id, before: before),
    );
    final lines = readyLines(
      [
        for (final t in c.tasks)
          if (!carried.containsKey(t.id)) t,
      ],
      body,
      zone,
    );
    final total = lines.length + carried.length;
    final done = lines.where((l) => l.done).length + carried.length;
    final rangAt = body['rangAt'];
    final startedAt = body['startedAt'];
    final ended = wentLine(body, zone);
    final went = ended != null;
    // As long after its start as usual, if that was moved on the list (ADR 0046).
    final endAt = startAt + (c.endMinutes - c.startMinutes) * minuteMs;
    final didNotHappen = !went && (body['skipped'] == true || now >= endAt);
    if (didNotHappen) {
      final kept = goneTo(c.id) || _plannedFor(byHand, c.id)
          ? allDone(c, routines.shared, body, zone)
          : routinesDone(c, routines.shared, body, zone);
      for (final r in kept) {
        rows.add(
          ReadyBlock(
            time: clockOf(ringMinutes(c)),
            at: at(ringMinutes(c)),
            id: '${c.id}/${r.routineId}',
            title: r.name,
            status: again
                ? stepCount(r.done.length)
                : '${r.done.length} of ${r.total}',
            tasks: r.done,
            finished: true,
            name: r.name,
            run: run,
          ),
        );
      }
      continue;
    }
    final running = startedAt is int && !went;

    final String status;
    if (went || running) {
      status = '$done of $total';
    } else if (rangAt is int) {
      status = 'Rang ${clockTime(rangAt, zone)}';
    } else {
      status =
          '~${taskMinutes([for (final t in c.tasks)
            if (!carried.containsKey(t.id)) t.minutes])} min';
    }

    if (total > 0 || !justOnce) {
      rows.add(
        ReadyBlock(
          time: clockOf(ringMinutes(c)),
          at: at(ringMinutes(c)),
          note: carriedNote(carried.values, zone),
          id: c.id,
          title: went ? 'Ready for $place' : 'Get ready for $place',
          status: status,
          tasks: lines,
          progress: running && total > 0 ? done / total : null,
          active: running,
          finished: went,
          runId: running ? run!.id : null,
          name: c.name,
          ended: ended,
          run: went ? run : null,
        ),
      );
    }
    final leaveAt =
        plan?.leaveAt ?? (c.tripMinutes > 0 ? at(leaveMinutes(c)) : null);
    final leftAt = body['leftAt'];
    if (leaveAt != null) {
      rows.add(
        HeadOutRow(
          time: clockTime(leftAt is int ? leftAt : leaveAt, zone),
          at: leftAt is int ? leftAt : leaveAt,
          id: c.id,
          left: leftAt is int,
          over: went,
          line: '${c.tripMinutes} min trip',
        ),
      );
    }
    rows.add(
      CommitmentRow(
        time: clockTime(startAt, zone),
        at: startAt,
        id: c.id,
        name: c.name,
        over: went,
        // Heading out has a row of its own above.
        line: went && (body['arrivedAt'] is int || leaveAt == null)
            ? ended
            : justOnce
            ? [
                'Just once',
                if (rings(routines, c.style))
                  rangAt is int
                      ? 'rang ${clockTime(rangAt, zone)}'
                      : 'alarm at ${clockOf(ringMinutes(c))}',
              ].join(' · ')
            : '${clockTime(startAt, zone)} to ${clockTime(endAt, zone)} · commitment',
        edits: justOnce && !went,
        // Without steps no block above it can be deleted.
        run: went && justOnce && total == 0 ? run : null,
      ),
    );

    if (running && head == null && leaveAt != null) {
      head = _tripHead(
        runId: run!.id,
        until: minutesUntil(leaveAt, now),
        ready: total > 0 ? '$done of $total ready' : null,
        there: '${c.name} at ${clockTime(startAt, zone)}',
      );
    } else if (running && head == null) {
      final left = minutesUntil(startAt, now);
      final open = [
        for (final t in c.tasks)
          if (!carried.containsKey(t.id) && !taskEvents(body).containsKey(t.id))
            t.minutes,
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
  for (final h in byHand) {
    final made = _byHand(h.run, h.once, h.state, routines, runs, zone, now);
    rows.addAll(made.rows);
    head ??= made.head;
  }
  return RoutineDay(
    rows: rows,
    head: head,
    tomorrow: _tomorrow(routines, day, zone, now),
  );
}

/// The headline with a trip ahead (ADR 0043): it counts down to leaving, not to the start.
ReadyHead _tripHead({
  required String runId,
  required int until,
  required String? ready,
  required String there,
}) => ReadyHead(
  runId: runId,
  headline: until > 0 ? '$until min until you leave' : 'Time to leave',
  sub: ready ?? there,
);

typedef _Made = ({DayRun run, OnceRun once, OnceState state});

bool _plannedFor(List<_Made> byHand, String commitmentId) => byHand.any(
  (h) =>
      h.state == OnceState.planned &&
      h.run.body['commitmentId'] == commitmentId,
);

/// Which of [tasks] a run with [body] started with, of the [ticks] made before it: the ones it has
/// nothing to say about itself.
Map<String, int> carriedInto(
  List<RoutineTask> tasks,
  Map<String, Object?> body,
  Map<String, int> ticks,
) {
  final events = taskEvents(body);
  return {
    for (final t in tasks)
      if (ticks[t.id] case final at? when !events.containsKey(t.id)) t.id: at,
  };
}

/// The rows of [run], made by hand.
RoutineDay _byHand(
  DayRun run,
  OnceRun once,
  OnceState state,
  Routines routines,
  List<DayRun> runs,
  String zone,
  int now,
) {
  final body = run.body;
  final thing = thingOf(run, once, routines);
  final plan = keptPlan(run);
  if (plan == null) return const RoutineDay();
  final alone = once.of == OnceOf.routine;
  final startAt = plan.startAt;
  final startedAt = body['startedAt'] as int?;
  final went = wentAt(body);
  final before = startedAt ?? went ?? now;
  final ticks = carriedTicks(runs, except: run.id, before: before);
  // Still to come: as My rhythm has it now. Else as it was when it started.
  final tasks = state == OnceState.planned ? thing.tasks : plan.tasks;
  final carried = carriedInto(
    tasks,
    body,
    state == OnceState.planned ? thing.startingWith(ticks) : ticks,
  );
  final lines = readyLines(
    [
      for (final t in tasks)
        if (!carried.containsKey(t.id)) t,
    ],
    body,
    zone,
  );
  final ticked = inDoneOrder([
    for (final l in lines)
      if (l.done) l,
  ]);
  final aim = once.aim;
  // Against a time, a step left out isn't one to do (ADR 0044).
  final total =
      lines.where((l) => aim == null || !l.skipped).length + carried.length;
  final done = ticked.length + carried.length;
  final note = carriedNote(carried.values, zone);
  final name = plan.name;
  final place = inLine(name);

  /// What was ticked on this list, once it is over.
  ReadyBlock over(String title, List<ReadyLine> lines, {bool there = false}) {
    final at = startedAt ?? went ?? startAt;
    return ReadyBlock(
      time: clockTime(at, zone),
      at: at,
      id: run.id,
      title: title,
      status: stepCount(lines.length),
      tasks: lines,
      note: there ? note : null,
      finished: true,
      name: there ? name : title,
      ended: there ? wentLine(body, zone) : null,
      run: run,
    );
  }

  switch (state) {
    case OnceState.gone:
      if (alone) {
        return RoutineDay(rows: [if (ticked.isNotEmpty) over(name, ticked)]);
      }
      final c = routines.commitments.where((c) => c.id == thing.id).firstOrNull;
      return RoutineDay(
        rows: [
          if (c != null)
            for (final r in routinesDone(c, routines.shared, body, zone))
              over(r.name, inDoneOrder(r.done)),
        ],
      );

    case OnceState.there when aim != null:
      final arrived = body['arrivedAt'] is int;
      final leftAt = body['leftAt'];
      // Left in time to be there, on a list that ends there (ADR 0046).
      final early = minutesUntil(
        arrived ? startAt : plan.leaveAt ?? startAt,
        went!,
      );
      return RoutineDay(
        rows: [
          if (ticked.isNotEmpty) over(name, ticked),
          CommitmentRow(
            time: clockTime(went, zone),
            at: went,
            id: run.id,
            name: aim == ReadyAim.ready
                ? 'Ready'
                : arrived
                ? 'Got there'
                : 'Headed out',
            over: true,
            // Late is not said on the day.
            line: [
              if (arrived && leftAt is int) 'Left ${clockTime(leftAt, zone)}',
              if (early > 0) '$early min early',
              if (early <= 0 || !arrived)
                '${arrived ? 'For' : 'To be there by'} ${clockTime(startAt, zone)}',
            ].join(' · '),
            run: ticked.isEmpty ? run : null,
          ),
        ],
      );

    case OnceState.there:
      if (alone) {
        return RoutineDay(rows: [if (ticked.isNotEmpty) over(name, ticked)]);
      }
      final clock = clockTime(went!, zone);
      return RoutineDay(
        rows: [
          if (ticked.isNotEmpty) over('Ready for $place', ticked, there: true),
          CommitmentRow(
            time: clock,
            at: went,
            id: run.id,
            name: name,
            over: true,
            line: once.of == OnceOf.other
                ? 'Started $clock'
                : startedAt == null
                ? 'Went at $clock'
                : total == 0
                ? wentLine(body, zone)!
                : '${wentLine(body, zone)} · $done of $total ready',
            run: ticked.isEmpty ? run : null,
          ),
        ],
      );

    case OnceState.running:
      final left = taskMinutes([
        for (final t in tasks)
          if (!carried.containsKey(t.id) && !taskEvents(body).containsKey(t.id))
            t.minutes,
      ]);
      final timed = once.timed && !alone;
      final until = minutesUntil(startAt, now);
      final pace = until - left;
      return RoutineDay(
        rows: [
          ReadyBlock(
            time: clockTime(startedAt!, zone),
            at: startedAt,
            id: run.id,
            title: alone ? name : 'Get ready for $place',
            status: '$done of $total',
            tasks: lines,
            note: note,
            progress: total > 0 ? done / total : null,
            active: true,
            runId: run.id,
            name: name,
          ),
          if (!alone)
            CommitmentRow(
              time: timed ? clockTime(startAt, zone) : '',
              at: timed && startAt > now ? startAt : now + left * minuteMs,
              id: run.id,
              name: name,
              line: timed ? 'Today only' : 'Today only · no set time',
            ),
        ],
        head: aim == ReadyAim.ready
            ? ReadyHead(
                runId: run.id,
                headline: until > 0
                    ? '$until min left to get ready'
                    : 'Time to be ready',
                sub:
                    '$done of $total done · '
                    '${pace >= 0 ? '$pace min ahead' : '${-pace} min behind'}',
              )
            : (timed || aim != null) && plan.leaveAt != null
            ? _tripHead(
                runId: run.id,
                until: minutesUntil(plan.leaveAt!, now),
                ready: total > 0 ? '$done of $total ready' : null,
                there: aim == null
                    ? '$name at ${clockTime(startAt, zone)}'
                    : 'There by ${clockTime(startAt, zone)}',
              )
            : ReadyHead(
                runId: run.id,
                headline: alone
                    ? name
                    : !timed
                    ? 'Off to the $place'
                    : until >= 0
                    ? '$until min until $place'
                    : '${-until} min late for $place',
                sub: !timed
                    ? '$done of $total ready'
                    : '$done of $total ready · '
                          '${pace >= 0 ? '$pace min ahead' : '${-pace} min behind'}',
              ),
      );

    case OnceState.planned:
      final rangAt = body['rangAt'];
      final rang = rangAt is int && rangAt > 0;
      final ringAt = rang ? rangAt : thing.ringAt(startAt, carried);
      final alarm = rang
          ? 'rang ${clockTime(ringAt, zone)}'
          : 'alarm at ${clockTime(ringAt, zone)}';
      return RoutineDay(
        rows: [
          if (once.of != OnceOf.other)
            ReadyBlock(
              time: clockTime(ringAt, zone),
              at: ringAt,
              id: run.id,
              title: alone ? name : 'Get ready for $place',
              status:
                  '~${taskMinutes(thing.open(carried).map((t) => t.minutes))} min left',
              tasks: lines,
              note: note,
              name: name,
              planned: alone ? run : null,
            ),
          if (!alone)
            CommitmentRow(
              time: clockTime(startAt, zone),
              at: startAt,
              id: run.id,
              name: name,
              line: 'Today only · $alarm',
              planned: run,
            ),
        ],
      );
  }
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

/// Every step ticked in a run of [c], as one list: what a missed time keeps on a day [c] is still on,
/// since a later list starts from all of it.
List<RoutineDone> allDone(
  Commitment c,
  List<SharedRoutine> shared,
  Map<String, Object?> body,
  String zone,
) {
  final lines = readyLines(c.tasks, body, zone);
  final done = [
    for (final l in lines)
      if (l.done) l,
  ];
  final id = c.tasks.map((t) => t.link?.routineId).nonNulls.firstOrNull;
  return [
    if (done.isNotEmpty)
      (
        routineId: id ?? 'all',
        name:
            shared.where((r) => r.id == id).firstOrNull?.name ??
            'Getting ready',
        total: lines.length,
        done: done,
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
typedef RunPlan = ({
  String name,
  int startAt,
  List<RoutineTask> tasks,

  /// When to head out (UTC ms); null without a trip (ADR 0043).
  int? leaveAt,

  /// Set for just that day (ADR 0043).
  bool oneTime,
});

/// The plan [run] kept from when it rang; null on runs from before 2026-12-22.
RunPlan? keptPlan(DayRun run) {
  if (run.body['plan']
      case {
            'name': final String name,
            'startAt': final int startAt,
            'tasks': final List<Object?> tasks,
          } &&
          final Map<Object?, Object?> plan) {
    final leaveAt = plan['leaveAt'];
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
      leaveAt: leaveAt is int ? leaveAt : null,
      oneTime: plan['oneTime'] == true,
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
  // From before "Mental preparation" (ADR 0054), too.
  final tasks = withoutPrep(today?.tasks ?? const []);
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
    leaveAt: null,
    oneTime: false,
  );
}
