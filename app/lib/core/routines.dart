// The wake alarm and time commitments (ADR 0031): what Settings › My rhythm sets up, and the
// rules that turn it into alarm times. The Dart twin of src/core/routines.ts;
// test/fixtures/core-cases.json (area `routines`) checks they agree (ADR 0029, decision 6).
//
// A commitment is something at a fixed time (the gym at 8:30). Its alarm rings early enough to do
// every get-ready task and the trip there: start − tasks − buffer − trip. The wake alarm is separate
// and only gets you up. A commitment is weekly, or just once, on its `date` (ADR 0043).
//
// Days are a 7-bit mask, bit 0 = Monday … bit 6 = Sunday. Times of day are minutes after local
// midnight.
//
// Pure: no I/O.

import 'dart:math';

class RoutineTask {
  const RoutineTask({
    required this.id,
    required this.name,
    required this.minutes,
    this.items = const [],
    this.link,
  });

  /// Made on the phone; stays when the task is renamed, so history can follow it.
  final String id;
  final String name;

  /// Rough minutes it takes ("~5 min").
  final int minutes;

  /// Small things that go with it, too quick for a line of their own ("Grab a protein bar"):
  /// shown under the task while it's current, ticked there one by one (ADR 0035), with no time.
  final List<String> items;

  /// Set when the step came from a shared routine (ADR 0033); null on a commitment's own.
  final TaskLink? link;

  RoutineTask copyWith({
    String? name,
    int? minutes,
    List<String>? items,
    TaskLink? link,
  }) => RoutineTask(
    id: id,
    name: name ?? this.name,
    minutes: minutes ?? this.minutes,
    items: items ?? this.items,
    link: link ?? this.link,
  );

  /// The same task as the commitment's own, tied to no routine.
  RoutineTask unlinked() =>
      RoutineTask(id: id, name: name, minutes: minutes, items: items);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'minutes': minutes,
    'items': items,
    if (link case final link?) 'link': link.toJson(),
  };
}

/// What a commitment can word differently from the shared step, just for itself. The names are
/// the JSON values.
enum TaskField { name, minutes, items }

/// Ties a commitment's task to a shared routine's step with the same id. The task keeps a full
/// copy of the step, so the alarm and the checklist read one plain list; [syncShared] refreshes
/// the copy.
class TaskLink {
  const TaskLink({required this.routineId, this.changed = const {}});

  final String routineId;

  /// The fields this commitment set for itself, which the shared step no longer changes.
  final Set<TaskField> changed;

  Map<String, Object?> toJson() => {
    'routineId': routineId,
    'changed': [
      for (final f in TaskField.values)
        if (changed.contains(f)) f.name,
    ],
  };
}

/// A routine set up once and used by several commitments ("Getting ready", ADR 0033).
class SharedRoutine {
  const SharedRoutine({
    required this.id,
    required this.name,
    required this.tasks,
  });

  final String id;
  final String name;

  /// Its steps in their usual order; never linked themselves.
  final List<RoutineTask> tasks;

  SharedRoutine copyWith({String? name, List<RoutineTask>? tasks}) =>
      SharedRoutine(
        id: id,
        name: name ?? this.name,
        tasks: tasks ?? this.tasks,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'tasks': [for (final t in tasks) t.toJson()],
  };
}

/// A commitment's use of a shared routine.
class RoutineUse {
  const RoutineUse({required this.routineId, this.leftOut = const []});

  final String routineId;

  /// Ids of the steps taken off here, so they don't come back.
  final List<String> leftOut;

  RoutineUse copyWith({List<String>? leftOut}) =>
      RoutineUse(routineId: routineId, leftOut: leftOut ?? this.leftOut);

  Map<String, Object?> toJson() => {'routineId': routineId, 'leftOut': leftOut};
}

/// How a stop on the day reaches you (ADR 0032): an alarm (full screen or banner, rings until
/// answered), a notification (a card in the bar, the sound once), or quiet (shows on Today only,
/// nothing rings). The names are the JSON values.
enum AlertStyle { alarm, notification, quiet }

AlertStyle _styleFrom(Object? x) =>
    AlertStyle.values.where((s) => s.name == x).firstOrNull ?? AlertStyle.alarm;

class Commitment {
  const Commitment({
    required this.id,
    required this.name,
    required this.startMinutes,
    required this.endMinutes,
    required this.days,
    required this.bufferMinutes,
    required this.on,
    required this.tasks,
    this.uses = const [],
    this.style = AlertStyle.alarm,
    this.vibrate = true,
    this.tripMinutes = 0,
    this.date,
    this.skips = const [],
    this.wakeMinutes,
    this.offDays = const [],
    this.dayTimes = const {},
  });

  final String id;
  final String name;
  final int startMinutes;
  final int endMinutes;

  /// The days it applies to (bit 0 = Monday).
  final int days;

  /// Spare minutes on top of the tasks.
  final int bufferMinutes;
  final bool on;

  /// In the order they are done.
  final List<RoutineTask> tasks;

  /// The shared routines among its tasks (ADR 0033).
  final List<RoutineUse> uses;

  /// How its alarm reaches you (ADR 0032).
  final AlertStyle style;
  final bool vibrate;

  /// Minutes it takes to get there; 0 = no trip (ADR 0043).
  final int tripMinutes;

  /// Just once, on this day (ADR 0043). Its [days] are none, so an app from before this never
  /// rings it weekly.
  final String? date;

  /// With a [date]: the weekly commitments (ids) that are off that day because of it.
  final List<String> skips;

  /// With a [date]: when to wake up that day because of it, minutes after midnight.
  final int? wakeMinutes;

  /// On a weekly one: the days it is skipped, just those (ADR 0049).
  final List<String> offDays;

  /// On a weekly one: the days it starts at another time, just those, each a minute of the day
  /// (ADR 0050).
  final Map<String, int> dayTimes;

  Commitment copyWith({
    String? name,
    int? startMinutes,
    int? endMinutes,
    int? days,
    int? bufferMinutes,
    bool? on,
    List<RoutineTask>? tasks,
    List<RoutineUse>? uses,
    AlertStyle? style,
    bool? vibrate,
    int? tripMinutes,
    List<String>? skips,
    List<String>? offDays,
    Map<String, int>? dayTimes,
  }) => Commitment(
    id: id,
    name: name ?? this.name,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    days: days ?? this.days,
    bufferMinutes: bufferMinutes ?? this.bufferMinutes,
    on: on ?? this.on,
    tasks: tasks ?? this.tasks,
    uses: uses ?? this.uses,
    style: style ?? this.style,
    vibrate: vibrate ?? this.vibrate,
    tripMinutes: tripMinutes ?? this.tripMinutes,
    date: date,
    skips: skips ?? this.skips,
    wakeMinutes: wakeMinutes,
    offDays: offDays ?? this.offDays,
    dayTimes: dayTimes ?? this.dayTimes,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'days': days,
    'bufferMinutes': bufferMinutes,
    'on': on,
    'tasks': [for (final t in tasks) t.toJson()],
    'uses': [for (final u in uses) u.toJson()],
    'style': style.name,
    'vibrate': vibrate,
    if (tripMinutes != 0) 'tripMinutes': tripMinutes,
    'date': ?date,
    if (skips.isNotEmpty) 'skips': skips,
    'wakeMinutes': ?wakeMinutes,
    if (offDays.isNotEmpty) 'offDays': offDays,
    if (dayTimes.isNotEmpty) 'dayTimes': dayTimes,
  };
}

/// No weekday with a time of its own.
const usualEveryDay = <int?>[null, null, null, null, null, null, null];

class WakeAlarm {
  const WakeAlarm({
    required this.on,
    required this.minutes,
    required this.days,
    this.byDay = usualEveryDay,
    this.style = AlertStyle.alarm,
    this.vibrate = true,
    this.offDays = const [],
    this.dayTimes = const {},
  });

  final bool on;

  /// The usual time, minutes after midnight.
  final int minutes;
  final int days;

  /// A time of its own for a weekday, Monday first (7 entries); null = the usual time. The day
  /// strip in My rhythm sets them (ADR 0032).
  final List<int?> byDay;
  final AlertStyle style;
  final bool vibrate;

  /// The days it is skipped, just those (ADR 0049).
  final List<String> offDays;

  /// The days it rings at another time, just those, each a minute of the day (ADR 0050).
  final Map<String, int> dayTimes;

  WakeAlarm copyWith({
    bool? on,
    int? minutes,
    int? days,
    List<int?>? byDay,
    AlertStyle? style,
    bool? vibrate,
    List<String>? offDays,
    Map<String, int>? dayTimes,
  }) => WakeAlarm(
    on: on ?? this.on,
    minutes: minutes ?? this.minutes,
    days: days ?? this.days,
    byDay: byDay ?? this.byDay,
    style: style ?? this.style,
    vibrate: vibrate ?? this.vibrate,
    offDays: offDays ?? this.offDays,
    dayTimes: dayTimes ?? this.dayTimes,
  );

  Map<String, Object?> toJson() => {
    'on': on,
    'minutes': minutes,
    'days': days,
    'byDay': byDay,
    'style': style.name,
    'vibrate': vibrate,
    if (offDays.isNotEmpty) 'offDays': offDays,
    if (dayTimes.isNotEmpty) 'dayTimes': dayTimes,
  };
}

/// What Settings › My rhythm saves for the wake alarm and the commitments.
class Routines {
  const Routines({
    required this.wake,
    required this.commitments,
    this.shared = const [],
    this.starterGiven = true,
    this.paused = false,
  });

  final WakeAlarm wake;
  final List<Commitment> commitments;

  /// Routines several commitments share (ADR 0033).
  final List<SharedRoutine> shared;

  /// The starter routine has been handed over (ADR 0036), so deleting it is for good. False on
  /// settings saved before it existed; reading those adds it ([withStarter]).
  final bool starterGiven;

  /// "Pause all alerts": nothing rings (wake, commitments, food), the plan stays (ADR 0032).
  final bool paused;

  Routines copyWith({
    WakeAlarm? wake,
    List<Commitment>? commitments,
    List<SharedRoutine>? shared,
    bool? starterGiven,
    bool? paused,
  }) => Routines(
    wake: wake ?? this.wake,
    commitments: commitments ?? this.commitments,
    shared: shared ?? this.shared,
    starterGiven: starterGiven ?? this.starterGiven,
    paused: paused ?? this.paused,
  );

  Map<String, Object?> toJson() => {
    'wake': wake.toJson(),
    'commitments': [for (final c in commitments) c.toJson()],
    'shared': [for (final x in shared) x.toJson()],
    'starterGiven': starterGiven,
    'paused': paused,
  };
}

const everyDay = 0x7f;

/// The starter routine, "Getting ready" (ADR 0036).
const starterId = 'getting-ready';
const _starter = SharedRoutine(
  id: starterId,
  name: 'Getting ready',
  tasks: [
    RoutineTask(id: 'teeth', name: 'Brush my teeth', minutes: 3),
    RoutineTask(id: 'clothes', name: 'Put on clothes', minutes: 5),
  ],
);

/// The starter gym's own words for "Put on clothes".
const _gymClothes = 'Put on gym clothes';

/// Before anything is set up no alarm rings. The gym is there with the prototype's tasks so
/// Settings has something to start from, but on no days until they are picked.
const defaultRoutines = Routines(
  wake: WakeAlarm(on: false, minutes: 7 * 60 + 45, days: everyDay),
  commitments: [
    Commitment(
      id: 'gym',
      name: 'Gym',
      startMinutes: 8 * 60 + 30,
      endMinutes: 9 * 60 + 30,
      days: 0,
      bufferMinutes: 5,
      on: true,
      tasks: [
        RoutineTask(id: prepId, name: _prepName, minutes: firstPrepMinutes),
        RoutineTask(
          id: 'teeth',
          name: 'Brush my teeth',
          minutes: 3,
          link: TaskLink(routineId: starterId),
        ),
        RoutineTask(
          id: 'clothes',
          name: _gymClothes,
          minutes: 5,
          link: TaskLink(routineId: starterId, changed: {TaskField.name}),
        ),
        RoutineTask(id: 'water', name: 'Fill my water bottle', minutes: 2),
        RoutineTask(id: 'bag', name: 'Pack my gym bag', minutes: 5),
        RoutineTask(id: 'out', name: 'Head out to the gym', minutes: 10),
      ],
      uses: [RoutineUse(routineId: starterId)],
    ),
  ],
  shared: [_starter],
);

/// Hands settings from before the starter routine theirs, once (ADR 0036). It is made from the
/// gym's own teeth and clothes steps, as they are named and timed there, and those now follow it:
/// no task is added, moved, reworded or retimed, so every alarm stays put. Without those steps it
/// is there to look at, used by nothing. Anyone who has made a routine already gets none.
Routines withStarter(Routines r) {
  if (r.starterGiven) return r;
  final given = r.copyWith(starterGiven: true);
  if (r.shared.isNotEmpty) return given;
  bool isStep(RoutineTask t) =>
      t.link == null && _starter.tasks.any((step) => step.id == t.id);
  final gym = r.commitments.where((c) => c.id == 'gym').firstOrNull;
  final steps = [...?gym?.tasks.where(isStep)];
  if (gym == null || steps.isEmpty) return given.copyWith(shared: [_starter]);
  String usual(RoutineTask t) =>
      t.name == _gymClothes ? 'Put on clothes' : t.name;
  final linked = gym.copyWith(
    uses: [
      ...gym.uses,
      const RoutineUse(routineId: starterId),
    ],
    tasks: [
      for (final t in gym.tasks)
        isStep(t)
            ? t.copyWith(
                link: TaskLink(
                  routineId: starterId,
                  changed: usual(t) == t.name ? const {} : {TaskField.name},
                ),
              )
            : t,
    ],
  );
  return given.copyWith(
    commitments: [
      for (final c in r.commitments) identical(c, gym) ? linked : c,
    ],
    shared: [
      _starter.copyWith(
        tasks: [for (final t in steps) t.copyWith(name: usual(t))],
      ),
    ],
  );
}

/// The step every get-ready list opens with, "Mental preparation" (ADR 0054).
const prepId = 'prep';
const _prepName = 'Mental preparation';
const firstPrepMinutes = 5;

/// How long getting into it takes on a list that hasn't said: as on the first that has.
int prepMinutesIn(Routines r) =>
    r.commitments
        .expand((c) => c.tasks)
        .where((t) => t.id == prepId)
        .firstOrNull
        ?.minutes ??
    firstPrepMinutes;

/// [tasks] without "Mental preparation": what there is to do.
List<RoutineTask> withoutPrep(List<RoutineTask> tasks) => [
  for (final t in tasks)
    if (t.id != prepId) t,
];

/// A list with its "Mental preparation" first: its own one, or a new one of [minutes]. A list with
/// nothing else on it has none, and a full one gets none.
List<RoutineTask> withPrep(List<RoutineTask> tasks, int minutes) {
  final steps = withoutPrep(tasks);
  if (steps.isEmpty) return const [];
  final prep = tasks.where((t) => t.id == prepId).firstOrNull;
  if (prep == null && steps.length >= maxTasks) return tasks;
  return [
    prep ?? RoutineTask(id: prepId, name: _prepName, minutes: minutes),
    ...steps,
  ];
}

/// [withPrep] on every commitment, except where the alarm would then ring the day before.
Routines _withPreps(Routines r) {
  final minutes = prepMinutesIn(r);
  Commitment prepare(Commitment c) {
    final prepared = c.copyWith(tasks: withPrep(c.tasks, minutes));
    final days = [
      prepared,
      for (final d in c.dayTimes.keys) onDay(prepared, d),
    ];
    return c.tasks.any((t) => t.id == prepId) ||
            days.every((d) => ringMinutes(d) >= 0)
        ? prepared
        : c;
  }

  return r.copyWith(commitments: [for (final c in r.commitments) prepare(c)]);
}

/// Snooze lengths, one per ring: shorter each time, then no Snooze.
const snoozeLadder = [9, 7, 5, 3];

/// "Still up?" asks this long after the wake alarm stops.
const stillUpAfterMinutes = 5;

/// With no answer this long, the wake alarm rings again (without Snooze).
const stillUpWaitMinutes = 2;

const nameLength = 60;
const taskMinutesRange = (1, 120);
const bufferMinutesRange = (0, 60);
const tripMinutesRange = (0, 240);
const maxCommitments = 10;
const maxShared = 10;
const maxTasks = 20;

/// The most small items one task can have.
const maxTaskItems = 8;
const maxOffDays = 14;

/// The snooze offered at ring [ring] (0 = the first); null once the ladder runs out.
int? snoozeFor(int ring) =>
    ring >= 0 && ring < snoozeLadder.length ? snoozeLadder[ring] : null;

/// Whether a days mask includes an ISO weekday (1 = Monday … 7 = Sunday).
bool appliesOn(int days, int isoWeekday) => days & (1 << (isoWeekday - 1)) != 0;

/// The ISO weekday (1 = Monday … 7 = Sunday) of a day key.
int isoWeekday(String day) {
  final p = day.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]).weekday;
}

int taskMinutes(Iterable<int> minutes) => minutes.fold(0, (sum, m) => sum + m);

/// When to head out: its start, less the trip, less the buffer.
int leaveMinutes(Commitment c) =>
    c.startMinutes - c.tripMinutes - c.bufferMinutes;

/// When the commitment's alarm rings: every task before it is time to head out.
int ringMinutes(Commitment c) =>
    leaveMinutes(c) - taskMinutes(c.tasks.map((t) => t.minutes));

/// Ahead (positive) or behind (negative): minutes until the commitment, less the open tasks.
int paceMinutes(int minutesLeft, Iterable<int> openTaskMinutes) =>
    minutesLeft - taskMinutes(openTaskMinutes);

/// Brings every commitment's copies in line with the shared routines, whenever settings are saved:
///
/// - a linked task takes its step's name, minutes and items, except those changed just there;
/// - a step new to the routine joins each commitment using it, after the step before it (else
///   before the one after it), unless it was left out there; a routine just added goes first, in
///   its order;
/// - a step gone from the routine leaves the commitments too;
/// - a routine that is gone leaves its steps behind as the commitment's own.
///
/// A commitment's own task that already has a step's id stays, and the step isn't added again.
/// The order of a commitment's tasks is its own and is never changed, but for "Mental preparation",
/// which is always first (ADR 0054). Running it twice changes
/// nothing more.
Routines syncShared(Routines r) {
  final routines = {for (final x in r.shared) x.id: x};
  return _withPreps(
    r.copyWith(
      commitments: [
        for (final c in r.commitments) _syncCommitment(c, routines),
      ],
    ),
  );
}

Commitment _syncCommitment(Commitment c, Map<String, SharedRoutine> routines) {
  final uses = [
    for (final u in c.uses)
      if (routines[u.routineId] case final routine?)
        u.copyWith(
          leftOut: [
            for (final id in u.leftOut)
              if (routine.tasks.any((t) => t.id == id)) id,
          ],
        ),
  ];
  RoutineTask? synced(RoutineTask t) {
    final link = t.link;
    if (link == null) return t;
    if (!uses.any((u) => u.routineId == link.routineId)) return t.unlinked();
    final step = routines[link.routineId]!.tasks
        .where((s) => s.id == t.id)
        .firstOrNull;
    if (step == null) return null;
    final changed = link.changed;
    return t.copyWith(
      name: changed.contains(TaskField.name) ? null : step.name,
      minutes: changed.contains(TaskField.minutes) ? null : step.minutes,
      items: changed.contains(TaskField.items) ? null : step.items,
    );
  }

  final tasks = [for (final t in c.tasks) ?synced(t)];
  for (final use in uses) {
    _addNewSteps(tasks, use, routines[use.routineId]!);
  }
  return c.copyWith(tasks: tasks, uses: uses);
}

/// Adds to [tasks] the routine's steps that are neither there yet nor left out.
void _addNewSteps(
  List<RoutineTask> tasks,
  RoutineUse use,
  SharedRoutine routine,
) {
  final steps = routine.tasks;
  int at(String id) => tasks.indexWhere((t) => t.id == id);
  // Where a routine with none of its steps here yet starts: the top.
  var place = 0;
  for (var i = 0; i < steps.length; i++) {
    final step = steps[i];
    final here = at(step.id);
    if (here >= 0) {
      place = here + 1;
      continue;
    }
    if (use.leftOut.contains(step.id)) continue;
    if (!steps.take(i).any((s) => at(s.id) >= 0)) {
      final after = steps.skip(i + 1).where((s) => at(s.id) >= 0).firstOrNull;
      place = after == null ? 0 : at(after.id);
    }
    tasks.insert(place, step.copyWith(link: TaskLink(routineId: routine.id)));
    place += 1;
  }
}

/// How an open task looks against the time left.
enum TaskRisk { fits, wontFinish, wontReach }

/// Each open task, in order, against the minutes left: it fits; you'd start it but not finish
/// it (olive-gold); or you'd never reach it (red). A task that ends exactly on time fits.
List<TaskRisk> taskRisks(Iterable<int> openTaskMinutes, int minutesLeft) {
  var start = 0;
  return [
    for (final m in openTaskMinutes)
      () {
        final end = start + m;
        final risk = end <= minutesLeft
            ? TaskRisk.fits
            : start < minutesLeft
            ? TaskRisk.wontFinish
            : TaskRisk.wontReach;
        start = end;
        return risk;
      }(),
  ];
}

/// The commitments set for just this day.
Iterable<Commitment> onceOn(Routines r, String day) =>
    r.commitments.where((c) => c.on && c.date == day);

/// Whether a weekly commitment is off on this one day: skipped, or for something set just once.
bool skippedOn(Routines r, Commitment c, String day) =>
    c.offDays.contains(day) ||
    onceOn(r, day).any((once) => once.skips.contains(c.id));

/// The settings without what was set just once for a day before [today] (its history is in its
/// runs).
Routines withoutPast(Routines r, String today) => r.copyWith(
  commitments: [
    for (final c in r.commitments)
      if (c.date == null || c.date!.compareTo(today) >= 0) c,
  ],
);

/// A commitment as it is on one day: at that day's own time, as long as usual (ADR 0050).
Commitment onDay(Commitment c, String day) {
  final start = c.dayTimes[day];
  if (start == null) return c;
  final end = min(start + c.endMinutes - c.startMinutes, 24 * 60 - 1);
  return c.copyWith(startMinutes: start, endMinutes: end);
}

/// The commitments that ring on a day, as they are that day, by ring time.
List<Commitment> commitmentsOn(Routines r, String day) {
  final weekday = isoWeekday(day);
  final list = r.commitments
      .where(
        (c) =>
            c.on &&
            (c.date == null
                ? appliesOn(c.days, weekday) && !skippedOn(r, c, day)
                : c.date == day),
      )
      .map((c) => onDay(c, day))
      .toList();
  // A stable sort, as JavaScript's is.
  final indexed = list.asMap().entries.toList()
    ..sort((a, b) {
      final d = ringMinutes(a.value) - ringMinutes(b.value);
      return d != 0 ? d : a.key - b.key;
    });
  return [for (final e in indexed) e.value];
}

/// The wake time that something set just once gives this day; null without one.
int? onceWakeMinutes(Routines r, String day) => onceOn(
  r,
  day,
).map((c) => c.wakeMinutes).nonNulls.fold<int?>(null, (a, b) => min(a ?? b, b));

/// Whether the wake alarm is set for a day (it shows on Today even when quiet or paused). A day it
/// is skipped still wakes for something set just once that asked for it.
bool wakesOn(Routines r, String day) =>
    onceWakeMinutes(r, day) != null ||
    (r.wake.on &&
        appliesOn(r.wake.days, isoWeekday(day)) &&
        !r.wake.offDays.contains(day));

/// The wake time on a day: the one something set just once asks for, else the one given to just
/// that day, else its weekday's.
int wakeMinutesFor(Routines r, String day) =>
    onceWakeMinutes(r, day) ??
    r.wake.dayTimes[day] ??
    wakeMinutesOn(r.wake, isoWeekday(day));

/// The wake time on an ISO weekday (1 = Monday): that day's own time, else the usual one.
int wakeMinutesOn(WakeAlarm wake, int isoWeekdayNumber) =>
    wake.byDay[isoWeekdayNumber - 1] ?? wake.minutes;

/// Whether a stop with this style makes a sound: everything but quiet, and nothing while paused.
bool rings(Routines r, AlertStyle style) =>
    !r.paused && style != AlertStyle.quiet;

final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Whether the settings make sense: minutes within the day, a start before the end, names of 1
/// to 60 characters, tasks of 1 to 120 minutes with up to 8 small items (named like a task), a
/// buffer of 0 to 60, a trip of 0 to 240, unique ids, shared routines that exist where they're
/// used, and an alarm that rings on the same day. One set just once has a real date and no
/// weekdays, and only such a one can change that day's gym or wake time. Only what comes weekly
/// has skipped days or days at another time, up to [maxOffDays] real ones of each, and it still
/// rings on that same day.
bool validRoutines(Routines r) {
  bool minuteOfDay(int n) => n >= 0 && n < 24 * 60;
  bool mask(int n) => n >= 0 && n <= everyDay;
  bool name(String s) => s.trim().isNotEmpty && s.length <= nameLength;
  bool between(int n, (int, int) range) => n >= range.$1 && n <= range.$2;
  bool offDays(List<String> days) =>
      days.length <= maxOffDays && days.every(_isDayKey);
  if (!minuteOfDay(r.wake.minutes) || !mask(r.wake.days)) return false;
  bool dayTimes(Map<String, int> times) =>
      times.length <= maxOffDays &&
      times.entries.every((e) => _isDayKey(e.key) && minuteOfDay(e.value));
  if (!offDays(r.wake.offDays) || !dayTimes(r.wake.dayTimes)) return false;
  if (r.wake.byDay.length != 7) return false;
  if (!r.wake.byDay.every((m) => m == null || minuteOfDay(m))) return false;
  if (r.commitments.length > maxCommitments) return false;
  bool unique(Iterable<String> ids) => ids.toSet().length == ids.length;
  if (!unique(r.commitments.map((c) => c.id))) return false;
  bool validTasks(List<RoutineTask> tasks) =>
      tasks.length <= maxTasks &&
      unique(tasks.map((t) => t.id)) &&
      tasks.every(
        (t) =>
            _id.hasMatch(t.id) &&
            name(t.name) &&
            between(t.minutes, taskMinutesRange) &&
            t.items.length <= maxTaskItems &&
            t.items.every(name),
      );
  if (r.shared.length > maxShared || !unique(r.shared.map((x) => x.id))) {
    return false;
  }
  if (!r.shared.every(
    (x) =>
        _id.hasMatch(x.id) &&
        name(x.name) &&
        validTasks(x.tasks) &&
        x.tasks.every((t) => t.link == null),
  )) {
    return false;
  }
  final shared = {for (final x in r.shared) x.id};
  return r.commitments.every(
    (c) =>
        _id.hasMatch(c.id) &&
        name(c.name) &&
        minuteOfDay(c.startMinutes) &&
        minuteOfDay(c.endMinutes) &&
        c.startMinutes < c.endMinutes &&
        mask(c.days) &&
        between(c.bufferMinutes, bufferMinutesRange) &&
        between(c.tripMinutes, tripMinutesRange) &&
        (c.date == null
            ? c.skips.isEmpty &&
                  c.wakeMinutes == null &&
                  offDays(c.offDays) &&
                  dayTimes(c.dayTimes) &&
                  c.dayTimes.keys
                      .map((day) => onDay(c, day))
                      .every(
                        (c) =>
                            c.startMinutes < c.endMinutes &&
                            ringMinutes(c) >= 0,
                      )
            : _isDayKey(c.date!) &&
                  c.days == 0 &&
                  c.offDays.isEmpty &&
                  c.dayTimes.isEmpty &&
                  c.skips.length <= maxCommitments &&
                  c.skips.every(_id.hasMatch) &&
                  minuteOfDay(c.wakeMinutes ?? 0)) &&
        validTasks(c.tasks) &&
        unique(c.uses.map((u) => u.routineId)) &&
        c.uses.every((u) => shared.contains(u.routineId)) &&
        c.tasks.every(
          (t) =>
              t.link == null ||
              c.uses.any((u) => u.routineId == t.link!.routineId),
        ) &&
        ringMinutes(c) >= 0,
  );
}

final _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// A real calendar day, "2026-12-25".
bool _isDayKey(String value) {
  if (!_dayKey.hasMatch(value)) return false;
  final [y, m, d] = value.split('-').map(int.parse).toList();
  final at = DateTime.utc(y, m, d);
  return at.month == m && at.day == d;
}

// JSON numbers may arrive as doubles; only whole numbers count, as in the TypeScript.
int? _int(Object? x) => x is int
    ? x
    : x is double && x.isFinite && x == x.roundToDouble()
    ? x.toInt()
    : null;

/// Reads a saved value field by field: anything missing or of the wrong kind takes the default,
/// so a newer field never breaks an older row. A commitment or task that can't be read is
/// dropped.
Routines routinesFrom(Object? value) {
  final v = value is Map ? value : const {};
  final w = v['wake'] is Map ? v['wake'] as Map : const {};
  const d = defaultRoutines;
  final commitments = v['commitments'];
  // Never set up: the starter gym, and the routine it uses.
  final setUp = commitments is List;
  final byDay = w['byDay'];
  final read = Routines(
    wake: WakeAlarm(
      on: w['on'] is bool ? w['on'] as bool : d.wake.on,
      minutes: _int(w['minutes']) ?? d.wake.minutes,
      days: _int(w['days']) ?? d.wake.days,
      byDay: [
        for (var i = 0; i < 7; i++)
          _int(byDay is List && i < byDay.length ? byDay[i] : null),
      ],
      style: _styleFrom(w['style']),
      vibrate: w['vibrate'] is bool ? w['vibrate'] as bool : true,
      offDays: _stringsFrom(w['offDays']),
      dayTimes: _dayTimesFrom(w['dayTimes']),
    ),
    paused: v['paused'] is bool ? v['paused'] as bool : false,
    commitments: commitments is List
        ? [for (final c in commitments) ?_commitmentFrom(c)]
        : d.commitments,
    shared: setUp ? _listOf(v['shared'], _sharedFrom) : d.shared,
    starterGiven: !setUp || v['starterGiven'] == true,
  );
  return _withPreps(withStarter(read));
}

/// Each entry of a list that can be read; anything but a list is none.
List<T> _listOf<T extends Object>(Object? value, T? Function(Object?) read) =>
    value is List ? [for (final x in value) ?read(x)] : const [];

SharedRoutine? _sharedFrom(Object? value) {
  if (value is! Map || value['id'] is! String || value['name'] is! String) {
    return null;
  }
  return SharedRoutine(
    id: value['id'] as String,
    name: value['name'] as String,
    tasks: _listOf(value['tasks'], _taskFrom),
  );
}

RoutineUse? _useFrom(Object? value) =>
    value is Map && value['routineId'] is String
    ? RoutineUse(
        routineId: value['routineId'] as String,
        leftOut: _stringsFrom(value['leftOut']),
      )
    : null;

RoutineTask? _taskFrom(Object? value) {
  if (value is! Map || value['id'] is! String || value['name'] is! String) {
    return null;
  }
  final minutes = _int(value['minutes']);
  if (minutes == null) return null;
  return RoutineTask(
    id: value['id'] as String,
    name: value['name'] as String,
    minutes: minutes,
    items: _stringsFrom(value['items']),
    link: _linkFrom(value['link']),
  );
}

TaskLink? _linkFrom(Object? value) {
  if (value is! Map || value['routineId'] is! String) return null;
  final changed = _stringsFrom(value['changed']);
  return TaskLink(
    routineId: value['routineId'] as String,
    changed: {
      for (final f in TaskField.values)
        if (changed.contains(f.name)) f,
    },
  );
}

Commitment? _commitmentFrom(Object? value) {
  if (value is! Map || value['id'] is! String || value['name'] is! String) {
    return null;
  }
  final start = _int(value['startMinutes']);
  final end = _int(value['endMinutes']);
  if (start == null || end == null) return null;
  final date = value['date'] is String ? value['date'] as String : null;
  return Commitment(
    id: value['id'] as String,
    name: value['name'] as String,
    startMinutes: start,
    endMinutes: end,
    days: _int(value['days']) ?? 0,
    bufferMinutes: _int(value['bufferMinutes']) ?? 0,
    on: value['on'] is bool ? value['on'] as bool : true,
    tasks: _listOf(value['tasks'], _taskFrom),
    uses: _listOf(value['uses'], _useFrom),
    style: _styleFrom(value['style']),
    vibrate: value['vibrate'] is bool ? value['vibrate'] as bool : true,
    tripMinutes: _int(value['tripMinutes']) ?? 0,
    date: date,
    skips: date == null ? const [] : _stringsFrom(value['skips']),
    wakeMinutes: date == null ? null : _int(value['wakeMinutes']),
    offDays: date == null ? _stringsFrom(value['offDays']) : const [],
    dayTimes: date == null ? _dayTimesFrom(value['dayTimes']) : const {},
  );
}

/// The whole minutes given to single dates; anything else is none.
Map<String, int> _dayTimesFrom(Object? value) => {
  if (value is Map)
    for (final MapEntry(:key, :value) in value.entries)
      if ((key, _int(value)) case (final String day, final int minutes))
        day: minutes,
};

/// The strings of a list (a task's small items, ids); anything else is none.
List<String> _stringsFrom(Object? value) => value is List
    ? [
        for (final x in value)
          if (x is String) x,
      ]
    : const [];

/// What a routine started right away is for (ADR 0044): being ready by a time, or being there.
enum ReadyAim {
  ready,
  there;

  static ReadyAim? read(Object? value) =>
      values.where((a) => a.name == value).firstOrNull;
}
