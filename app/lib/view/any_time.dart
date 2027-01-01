// Going to the gym, getting ready, or anything else, at any time (ADR 0042): what can be started
// from the + button, and the runs that come of it. A run made here carries `once`, which keeps it
// apart from the ones the week's plan rings:
//
//   go now           a list with no set time, so nothing on it is late
//   later today      a run that hasn't rung yet (`rangAt` 0); the alarm plan rings it that day only
//   already went     only the time
//
// Steps ticked earlier that day stay ticked in the next list ([carriedTicks]), and each stays on
// the day where it was done.
//
// Pure: runs and routines in, run bodies and alarms out.

import '../alarms/phone_ready.dart' show eatStepId, packStepId;
import '../core/local_time.dart';
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import 'format.dart';
import 'rhythm_day.dart' show weekdayNames;
import 'routine_day.dart' show instantOf;

/// What a run made by hand is for.
enum OnceOf { commitment, routine, other }

/// A run's `once` (src/core/routines.ts).
class OnceRun {
  const OnceRun({
    required this.of,
    required this.timed,
    required this.endAt,
    this.aim,
  });

  final OnceOf of;

  /// Whether it was given a time.
  final bool timed;

  /// When its list closes by itself (UTC ms).
  final int endAt;

  /// On a routine started against a time (ADR 0044, ready_now.dart).
  final ReadyAim? aim;

  Map<String, Object?> toJson() => {
    'of': of.name,
    'timed': timed,
    'endAt': endAt,
    'aim': ?aim?.name,
  };

  static OnceRun? read(DayRun run) {
    if (run.body['once']
        case {
              'of': final String of,
              'timed': final bool timed,
              'endAt': final int endAt,
            } &&
            final Map<Object?, Object?> once) {
      final what = OnceOf.values.where((o) => o.name == of).firstOrNull;
      if (what != null) {
        return OnceRun(
          of: what,
          timed: timed,
          endAt: endAt,
          aim: ReadyAim.read(once['aim']),
        );
      }
    }
    return null;
  }
}

/// When a list with [body] was over with what it was for on: headed out, or its last step done
/// (ADR 0046), or arrived, on days before that and on what was logged by hand. Null if it wasn't.
int? wentAt(Map<String, Object?> body) =>
    body['arrivedAt'] as int? ?? body['leftAt'] as int?;

/// How [body] ended, in words: "Arrived 8:28", "Headed out 2:21", or "Ready 8:18" without a trip.
String? wentLine(Map<String, Object?> body, String zone) {
  final at = wentAt(body);
  if (at == null) return null;
  final clock = clockTime(at, zone);
  if (body['arrivedAt'] is int) return 'Arrived $clock';
  return switch (body['plan']) {
    {'leaveAt': int _} => 'Headed out $clock',
    _ => 'Ready $clock',
  };
}

/// How far a run made by hand has come.
enum OnceState {
  /// Set for later today, not started.
  planned,

  /// Its list is open.
  running,

  /// Off to the gym, or done getting ready.
  there,

  /// "Not today", or its time passed.
  gone,
}

OnceState onceState(DayRun run, OnceRun once, int now) {
  final body = run.body;
  if (wentAt(body) != null) return OnceState.there;
  if (body['skipped'] == true || now >= once.endAt) return OnceState.gone;
  return body['startedAt'] is int ? OnceState.running : OnceState.planned;
}

/// Something that can be started at any time.
class AnyTimeThing {
  const AnyTimeThing({
    required this.id,
    required this.name,
    required this.of,
    this.tasks = const [],
    this.bufferMinutes = 5,
    this.tripMinutes = 0,
    this.lengthMinutes = 60,
    this.style = AlertStyle.alarm,
    this.vibrate = true,
  });

  AnyTimeThing.commitment(Commitment c)
    : this(
        id: c.id,
        name: c.name,
        of: OnceOf.commitment,
        tasks: c.tasks,
        bufferMinutes: c.bufferMinutes,
        tripMinutes: c.tripMinutes,
        lengthMinutes: c.endMinutes - c.startMinutes,
        // Setting a time asks for an alarm, whatever the usual one does.
        style: c.style == AlertStyle.quiet ? AlertStyle.alarm : c.style,
        vibrate: c.vibrate,
      );

  /// [prepMinutes]: how long getting into it takes (lib/core/routines.dart).
  AnyTimeThing.routine(SharedRoutine r, {required int prepMinutes})
    : this(
        id: r.id,
        name: r.name,
        of: OnceOf.routine,
        tasks: withPrep(r.tasks, prepMinutes),
        bufferMinutes: 0,
      );

  /// "Something else": only a name.
  const AnyTimeThing.named(String name, {required String id})
    : this(id: id, name: name, of: OnceOf.other);

  /// A commitment's or routine's id, or one made for it.
  final String id;
  final String name;
  final OnceOf of;
  final List<RoutineTask> tasks;

  /// Minutes to spare before the start.
  final int bufferMinutes;

  /// Minutes to get there; 0 = no trip (ADR 0043).
  final int tripMinutes;
  final int lengthMinutes;
  final AlertStyle style;
  final bool vibrate;

  /// What there is to do, which can already be done from earlier. "Mental preparation" never is: each
  /// list has its own (ADR 0054).
  List<RoutineTask> get steps => withoutPrep(tasks);

  /// The steps not in [carried].
  List<RoutineTask> open(Map<String, int> carried) => [
    for (final t in tasks)
      if (!carried.containsKey(t.id)) t,
  ];

  int minutesLeft(Map<String, int> carried) =>
      taskMinutes(open(carried).map((t) => t.minutes));

  /// [ticks] as a new list of this starts with them. A routine done in full starts afresh: asking
  /// for it again means doing it again.
  Map<String, int> startingWith(Map<String, int> ticks) {
    final mine = {for (final t in steps) t.id: ?ticks[t.id]};
    return of == OnceOf.routine && mine.length == steps.length
        ? const {}
        : mine;
  }

  /// When to head out for a start at [startAt], or null without a trip.
  int? leaveAt(int startAt) => tripMinutes == 0
      ? null
      : startAt - (tripMinutes + bufferMinutes) * minuteMs;

  /// When its alarm rings for a start at [startAt]: the steps left before it is time to go. Getting
  /// ready alone rings at its own time, since that is when it starts.
  int ringAt(int startAt, Map<String, int> carried) => of == OnceOf.routine
      ? startAt
      : startAt -
            (minutesLeft(carried) + tripMinutes + bufferMinutes) * minuteMs;

  /// A list left open without a set time closes after this long.
  static const openFor = 4 * 60 * minuteMs;

  int _endAt(int startAt, {required bool timed}) =>
      timed && of != OnceOf.routine
      ? startAt + lengthMinutes * minuteMs
      : startAt + openFor;

  OnceRun _once(int startAt, {required bool timed}) => OnceRun(
    of: of,
    timed: timed,
    endAt: _endAt(startAt, timed: timed),
  );

  Map<String, Object?> _body({
    required OnceRun once,
    required int startAt,
    int? arrivedAt,
    List<Map<String, Object?>> events = const [],
    List<RoutineTask>? planned,
  }) => {
    'kind': 'commitment',
    'commitmentId': id,
    'rangAt': 0,
    'snoozedMinutes': 0,
    'startedAt': null,
    'arrivedAt': arrivedAt,
    'skipped': false,
    'tasks': events,
    'plan': {
      'name': name,
      'startAt': startAt,
      if (once.timed) 'leaveAt': ?leaveAt(startAt),
      'tasks': [
        for (final t in planned ?? tasks)
          {'id': t.id, 'name': t.name, 'minutes': t.minutes},
      ],
    },
    'once': once.toJson(),
  };

  /// The run of "Later today" at [startAt].
  Map<String, Object?> laterBody(int startAt) =>
      _body(once: _once(startAt, timed: true), startAt: startAt);

  /// The run of "I already went" at [at]. Getting ready ticks the steps not in [carried] at that
  /// time; a commitment keeps only the time, with no steps to fill in.
  Map<String, Object?> wentBody(int at, Map<String, int> carried) => _body(
    once: OnceRun(of: of, timed: false, endAt: at),
    startAt: at,
    arrivedAt: at,
    planned: of == OnceOf.routine ? steps : const [],
    events: [
      if (of == OnceOf.routine)
        for (final t in withoutPrep(open(startingWith(carried))))
          {
            'taskId': t.id,
            'name': t.name,
            'plannedMinutes': t.minutes,
            'status': 'done',
            'startedAt': null,
            'at': at,
          },
    ],
  );

  /// What the phone's alarm code starts or rings for run [runId] (CommitmentRun.java): a plan's
  /// commitment alarm, with `once` and the steps already done.
  Map<String, Object?> alarm({
    required String runId,
    required String day,
    required int startAt,
    required bool timed,
    required Map<String, int> ticks,
  }) {
    final carried = startingWith(ticks);
    final once = _once(startAt, timed: timed);
    return {
      'kind': 'commitment',
      'id': id,
      'name': name,
      'day': day,
      'at': ringAt(startAt, carried),
      'style': style.name,
      'vibrate': vibrate,
      'startAt': startAt,
      'endAt': once.endAt,
      if (timed) 'leaveAt': ?leaveAt(startAt),
      'tasks': tasksWithTicks(tasks, carried),
      'runId': runId,
      'once': once.toJson(),
    };
  }
}

/// [tasks] as an alarm carries them, `doneAt` on the ones [carried]. Only a log, at [ateAt], ticks the
/// eating step (ADR 0047): lunch isn't eaten because breakfast was.
List<Map<String, Object?>> tasksWithTicks(
  List<RoutineTask> tasks,
  Map<String, int> carried, {
  int? ateAt,
}) {
  int? doneAt(String id) => switch (id) {
    eatStepId => ateAt,
    packStepId => null,
    _ => carried[id],
  };
  return [
    for (final t in tasks) {...t.toJson(), 'doneAt': ?doneAt(t.id)},
  ];
}

/// The thing [run] was made for, as it is now in [routines]; from what the run kept once that is
/// gone.
AnyTimeThing thingOf(DayRun run, OnceRun once, Routines? routines) {
  final id = run.body['commitmentId'] as String? ?? '';
  switch (once.of) {
    case OnceOf.commitment:
      final c = routines?.commitments.where((c) => c.id == id).firstOrNull;
      if (c != null) return AnyTimeThing.commitment(c);
    case OnceOf.routine:
      final r = routines?.shared.where((r) => r.id == id).firstOrNull;
      if (r != null) {
        return AnyTimeThing.routine(r, prepMinutes: prepMinutesIn(routines!));
      }
    case OnceOf.other:
  }
  final plan = run.body['plan'];
  final tasks = plan is Map ? plan['tasks'] : null;
  return AnyTimeThing(
    id: id,
    name: plan is Map && plan['name'] is String
        ? plan['name'] as String
        : 'Commitment',
    of: once.of,
    tasks: [
      if (tasks is List)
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

/// When [run] planned to start, or null.
int? startOf(DayRun run) => switch (run.body['plan']) {
  {'startAt': final int at} => at,
  _ => null,
};

/// The steps ticked in the day's [runs] up to [before], by task id, with when: what the next list
/// starts with. Going somewhere uses them up, since what comes after is another outing. [except]
/// is the run asking.
Map<String, int> carriedTicks(
  Iterable<DayRun> runs, {
  String? except,
  required int before,
}) {
  final others = [
    for (final r in runs)
      if (r.kind == 'commitment' && !r.deleted && r.id != except) r,
  ];
  var since = 0;
  for (final r in others) {
    final of = OnceRun.read(r)?.of ?? OnceOf.commitment;
    if (wentAt(r.body) case final int at
        when of == OnceOf.commitment && at <= before && at > since) {
      since = at;
    }
  }
  final ticks = <String, int>{};
  for (final r in others) {
    for (final e in (r.body['tasks'] as List?) ?? const []) {
      if (e
          case {
            'taskId': final String id,
            'status': 'done' || 'later',
            'at': final int at,
          }
          when id != prepId &&
              at > since &&
              at <= before &&
              at > (ticks[id] ?? 0)) {
        ticks[id] = at;
      }
    }
  }
  return ticks;
}

/// Which of [tasks] something set just once starts with (ADR 0043): the very same steps ticked
/// earlier that day, by their words, even once the gym is over. Teeth stay brushed; getting dressed
/// for the gym isn't getting dressed for the movie.
Map<String, int> sameSteps(
  List<RoutineTask> tasks,
  Iterable<DayRun> runs, {
  String? except,
  required int before,
}) {
  final names = {for (final t in withoutPrep(tasks)) t.id: t.name};
  final ticks = <String, int>{};
  for (final r in runs) {
    if (r.kind != 'commitment' || r.deleted || r.id == except) continue;
    for (final e in (r.body['tasks'] as List?) ?? const []) {
      if (e
          case {
            'taskId': final String id,
            'name': final String name,
            'status': 'done' || 'later',
            'at': final int at,
          }
          when names[id] == name && at <= before && at > (ticks[id] ?? 0)) {
        ticks[id] = at;
      }
    }
  }
  return ticks;
}

/// Where [thing] stands today, for the + button: a [line] about it, the run whose list is open, and
/// the one set for later.
typedef ThingToday = ({String line, String? runningId, DayRun? planned});

ThingToday thingToday(
  AnyTimeThing thing, {
  Commitment? commitment,
  required List<DayRun> runs,
  required String day,
  required String zone,
  required int now,
}) {
  String? runningId;
  DayRun? planned;
  int? went;
  for (final r in runs) {
    final body = r.body;
    if (r.deleted || body['commitmentId'] != thing.id) continue;
    final once = OnceRun.read(r);
    final state = once != null
        ? onceState(r, once, now)
        : onceState(
            r,
            OnceRun(
              of: OnceOf.commitment,
              timed: true,
              // As long after its start as usual, if that was moved (ADR 0046).
              endAt: switch ((startOf(r), commitment)) {
                (final startAt?, final c?) =>
                  startAt + (c.endMinutes - c.startMinutes) * minuteMs,
                _ => instantOf(day, commitment?.endMinutes ?? 0, zone),
              },
            ),
            now,
          );
    switch (state) {
      case OnceState.running:
        runningId = r.id;
      case OnceState.planned when once != null:
        planned = r;
      case OnceState.there:
        final at = wentAt(body)!;
        if (went == null || at > went) went = at;
      default:
    }
  }
  final ticked = thing.of == OnceOf.routine
      ? carriedTicks(
          runs,
          before: now,
        ).keys.where((id) => thing.steps.any((t) => t.id == id)).length
      : 0;
  final String line;
  if (runningId != null) {
    line = thing.of == OnceOf.routine ? 'On now' : 'On your way';
  } else if (planned != null) {
    line = 'Today at ${clockTime(startOf(planned)!, zone)}';
  } else if (ticked > 0) {
    line = '$ticked of ${thing.steps.length} done today';
  } else if (went != null && thing.of == OnceOf.commitment) {
    line = 'Done today at ${clockTime(went, zone)}';
  } else if (commitment != null) {
    line = usualTime(commitment);
  } else {
    line = thing.steps.isEmpty
        ? 'No steps yet'
        : thing.steps.map((t) => t.name).join(', ');
  }
  return (line: line, runningId: runningId, planned: planned);
}

/// "Usually Mon, Thu at 8:30".
String usualTime(Commitment c) {
  if (!c.on || c.days == 0) return 'No usual time';
  final days = c.days == everyDay
      ? 'every day'
      : [
          for (var i = 0; i < 7; i++)
            if (c.days & (1 << i) != 0) weekdayNames[i].substring(0, 3),
        ].join(', ');
  return 'Usually $days at ${minuteAsClock(c.startMinutes).time}';
}

/// "this morning", or "earlier" once any of [times] is past noon.
String whenDone(Iterable<int> times, String zone) =>
    times.every((at) => localParts(at, zone).hour < 12)
    ? 'this morning'
    : 'earlier';

String stepCount(int n) => '$n ${n == 1 ? 'step' : 'steps'}';

/// "2 steps done this morning", or null.
String? carriedNote(Iterable<int> times, String zone) => times.isEmpty
    ? null
    : '${stepCount(times.length)} done ${whenDone(times, zone)}';
