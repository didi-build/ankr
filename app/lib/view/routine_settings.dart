// My rhythm's Wake up and Commitments sections (ADR 0031; board "Settings", locked 2026-12-20):
// the edits a tap makes to the routines, and the words the rows show. Pure, so every rule is
// unit-tested without widgets. The rules themselves (ring time, limits) are lib/core/routines.dart.

import '../core/routines.dart';
import 'format.dart' show minuteAsClock;
import 'rhythm.dart' show minuteClock;

/// Monday first, as the day chips show them.
const dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdays = 0x1f;
const weekend = 0x60;

/// "Every day", "Weekdays", "Weekends", "No days" or "Mon, Wed, Fri".
String daysLabel(int days) => switch (days & everyDay) {
  everyDay => 'Every day',
  weekdays => 'Weekdays',
  weekend => 'Weekends',
  0 => 'No days',
  final d => [
    for (var i = 0; i < 7; i++)
      if (d & (1 << i) != 0) _dayNames[i],
  ].join(', '),
};

/// "8:30 to 9:30 am", or "11:30 am to 12:30 pm" across noon.
String spanLabel(Commitment c) {
  final start = minuteAsClock(c.startMinutes);
  final end = minuteAsClock(c.endMinutes);
  return start.period == end.period
      ? '${start.time} to ${end.time} ${end.period}'
      : '${start.time} ${start.period} to ${end.time} ${end.period}';
}

/// The ring-time box: "8:00" and "25 min of tasks + 5 min buffer".
({String at, String why}) ringLabel(Commitment c) => (
  at: minuteClock(ringMinutes(c).clamp(0, 24 * 60 - 1)),
  why:
      '${taskMinutes(c.tasks.map((t) => t.minutes))} min of tasks + '
      '${c.bufferMinutes} min buffer',
);

/// One change from a tap, or null when it isn't allowed (it would break a limit, or ring
/// before midnight). Every edit brings the shared routines' steps up to date ([syncShared]) and
/// goes through [validRoutines], so Settings can never save something the server would refuse.
Routines? _checked(Routines edited) {
  final next = syncShared(edited);
  return validRoutines(next) ? next : null;
}

Routines _withCommitment(
  Routines r,
  String id,
  Commitment Function(Commitment) edit,
) => r.copyWith(
  commitments: [for (final c in r.commitments) c.id == id ? edit(c) : c],
);

Routines? setWakeOn(Routines r, bool on) =>
    _checked(r.copyWith(wake: r.wake.copyWith(on: on)));

Routines? setWakeTime(Routines r, int minutes) =>
    _checked(r.copyWith(wake: r.wake.copyWith(minutes: minutes)));

Routines? toggleWakeDay(Routines r, int day) =>
    _checked(r.copyWith(wake: r.wake.copyWith(days: r.wake.days ^ (1 << day))));

Routines? toggleDay(Routines r, String id, int day) => _checked(
  _withCommitment(r, id, (c) => c.copyWith(days: c.days ^ (1 << day))),
);

/// The start moves with its length kept, like moving a meeting.
Routines? setStart(Routines r, String id, int minutes) => _checked(
  _withCommitment(
    r,
    id,
    (c) => c.copyWith(
      startMinutes: minutes,
      endMinutes: minutes + (c.endMinutes - c.startMinutes),
    ),
  ),
);

Routines? setEnd(Routines r, String id, int minutes) =>
    _checked(_withCommitment(r, id, (c) => c.copyWith(endMinutes: minutes)));

Routines? stepBuffer(Routines r, String id, int delta) => _checked(
  _withCommitment(
    r,
    id,
    (c) => c.copyWith(bufferMinutes: c.bufferMinutes + delta),
  ),
);

/// The tasks of a commitment, or the steps of a shared routine: both are edited the same way, by
/// the owner's id (ids are never shared between the two).
List<RoutineTask>? tasksOf(Routines r, String ownerId) =>
    r.commitments.where((c) => c.id == ownerId).firstOrNull?.tasks ??
    r.shared.where((x) => x.id == ownerId).firstOrNull?.tasks;

Routines _withTasks(
  Routines r,
  String ownerId,
  List<RoutineTask> Function(List<RoutineTask>) edit,
) => r.copyWith(
  commitments: [
    for (final c in r.commitments)
      c.id == ownerId ? c.copyWith(tasks: edit(c.tasks)) : c,
  ],
  shared: [
    for (final x in r.shared)
      x.id == ownerId ? x.copyWith(tasks: edit(x.tasks)) : x,
  ],
);

/// One task changed. A commitment's copy of a shared step remembers what now differs from the step,
/// so the routine leaves that alone from here on; back to the step's own words, it follows again.
Routines? _withTask(
  Routines r,
  String ownerId,
  String taskId,
  RoutineTask Function(RoutineTask) edit,
) => _checked(
  _withTasks(
    r,
    ownerId,
    (tasks) => [
      for (final t in tasks) t.id == taskId ? _marked(r, edit(t)) : t,
    ],
  ),
);

RoutineTask _marked(Routines r, RoutineTask t) {
  final step = sharedStep(r, t);
  if (step == null) return t;
  return t.copyWith(
    link: TaskLink(
      routineId: t.link!.routineId,
      changed: {
        if (t.name != step.name) TaskField.name,
        if (t.minutes != step.minutes) TaskField.minutes,
        if (!_same(t.items, step.items)) TaskField.items,
      },
    ),
  );
}

bool _same(List<String> a, List<String> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

/// The shared step a commitment's task follows; null for a task of its own.
RoutineTask? sharedStep(Routines r, RoutineTask t) =>
    routineOf(r, t)?.tasks.where((step) => step.id == t.id).firstOrNull;

/// The routine a commitment's task came from; null for a task of its own.
SharedRoutine? routineOf(Routines r, RoutineTask t) =>
    r.shared.where((x) => x.id == t.link?.routineId).firstOrNull;

Routines? stepTask(Routines r, String ownerId, String taskId, int delta) =>
    _withTask(
      r,
      ownerId,
      taskId,
      (t) => t.copyWith(minutes: t.minutes + delta),
    );

Routines? renameTask(Routines r, String ownerId, String taskId, String name) =>
    _withTask(r, ownerId, taskId, (t) => t.copyWith(name: name.trim()));

/// Takes a shared step's own name, minutes and items again.
Routines? useUsual(Routines r, String commitmentId, String taskId) => _withTask(
  r,
  commitmentId,
  taskId,
  (t) => sharedStep(r, t)?.copyWith(link: t.link) ?? t,
);

/// A small item ("Grab a protein bar") added at the end of a task's; null when it can't be
/// (blank, too long, or the task already has [maxTaskItems]).
Routines? addTaskItem(Routines r, String id, String taskId, String item) =>
    _withItems(r, id, taskId, (items) => [...items, item.trim()]);

/// A task's item [index] renamed.
Routines? renameTaskItem(
  Routines r,
  String id,
  String taskId,
  int index,
  String item,
) => _withItems(
  r,
  id,
  taskId,
  (items) => [
    for (var i = 0; i < items.length; i++) i == index ? item.trim() : items[i],
  ],
);

/// A task's item [index] taken off.
Routines? removeTaskItem(Routines r, String id, String taskId, int index) =>
    _withItems(
      r,
      id,
      taskId,
      (items) => [
        for (var i = 0; i < items.length; i++)
          if (i != index) items[i],
      ],
    );

/// A task's item dragged from [from] to [to] (both positions in the list before the move).
Routines? moveTaskItem(
  Routines r,
  String id,
  String taskId,
  int from,
  int to,
) => _withItems(r, id, taskId, (items) {
  if (from < 0 || from >= items.length) return items;
  final moved = [...items];
  final item = moved.removeAt(from);
  return moved..insert(to.clamp(0, moved.length), item);
});

Routines? _withItems(
  Routines r,
  String id,
  String taskId,
  List<String> Function(List<String>) change,
) => _withTask(r, id, taskId, (t) => t.copyWith(items: change(t.items)));

/// Something just taken off a commitment or a routine, for Undo: its name, and the settings from
/// before. Offered only until the next change, so going back loses nothing.
typedef Removal = ({String ownerId, String name, Routines before});

/// A change that can be undone.
typedef Removed = ({Routines routines, Removal removal});

/// Removes a task; null when there is no such task. A shared step is left out of this commitment
/// only; a routine's step leaves every commitment using it.
Removed? removeTask(Routines r, String ownerId, String taskId) {
  final task = tasksOf(r, ownerId)?.where((t) => t.id == taskId).firstOrNull;
  if (task == null) return null;
  var next = _withTasks(
    r,
    ownerId,
    (tasks) => [
      for (final t in tasks)
        if (t.id != taskId) t,
    ],
  );
  if (task.link?.routineId case final routineId?) {
    next = _withCommitment(
      next,
      ownerId,
      (c) => c.copyWith(
        uses: [
          for (final u in c.uses)
            if (u.routineId != routineId)
              u
            // With its last step gone, the routine is no longer used here.
            else if (c.tasks.any((t) => t.link?.routineId == routineId))
              u.copyWith(leftOut: [...u.leftOut, taskId]),
        ],
      ),
    );
  }
  return (
    routines: syncShared(next),
    removal: (ownerId: ownerId, name: task.name, before: r),
  );
}

/// A task dragged from [from] to [to] (both positions in the list before the move); the order
/// is the order they're done in, so the checklist follows it. A routine's order is only where its
/// steps start: moving one leaves the commitments' own orders alone.
Routines? moveTask(Routines r, String ownerId, int from, int to) => _checked(
  _withTasks(r, ownerId, (tasks) {
    if (from < 0 || from >= tasks.length) return tasks;
    final moved = [...tasks];
    final task = moved.removeAt(from);
    return moved..insert(to.clamp(0, moved.length), task);
  }),
);

/// "+ Add a task": a 5-minute "New task" at the end, named by the caller's [newId].
Routines? addTask(Routines r, String ownerId, String newId) => _checked(
  _withTasks(
    r,
    ownerId,
    (tasks) => [...tasks, RoutineTask(id: newId, name: 'New task', minutes: 5)],
  ),
);

// --- Shared routines (ADR 0033) ------------------------------------------------------------------

/// "+ New routine": empty, to fill on its page.
Routines? addRoutine(Routines r, String newId) => _checked(
  r.copyWith(
    shared: [
      ...r.shared,
      SharedRoutine(id: newId, name: 'New routine', tasks: const []),
    ],
  ),
);

Routines? renameRoutine(Routines r, String id, String name) => _checked(
  r.copyWith(
    shared: [
      for (final x in r.shared) x.id == id ? x.copyWith(name: name.trim()) : x,
    ],
  ),
);

/// Deletes a routine; its steps stay in each commitment, as that commitment's own.
Routines removeRoutine(Routines r, String id) => syncShared(
  r.copyWith(
    shared: [
      for (final x in r.shared)
        if (x.id != id) x,
    ],
  ),
);

bool usesRoutine(Commitment c, String routineId) =>
    c.uses.any((u) => u.routineId == routineId);

/// Adds a routine's steps to a commitment, at the top. A task it already has with a step's id (from
/// a routine deleted since) becomes that step again, keeping its own words.
Routines? useRoutine(Routines r, String commitmentId, String routineId) {
  final routine = r.shared.where((x) => x.id == routineId).firstOrNull;
  if (routine == null) return null;
  return _checked(
    _withCommitment(
      r,
      commitmentId,
      (c) => usesRoutine(c, routineId)
          ? c
          : c.copyWith(
              uses: [
                ...c.uses,
                RoutineUse(routineId: routineId),
              ],
              tasks: [
                for (final t in c.tasks)
                  t.link == null && routine.tasks.any((s) => s.id == t.id)
                      ? _marked(
                          r,
                          t.copyWith(link: TaskLink(routineId: routineId)),
                        )
                      : t,
              ],
            ),
    ),
  );
}

/// Takes a routine and its steps off a commitment.
Removed? stopUsingRoutine(Routines r, String commitmentId, String routineId) {
  final routine = r.shared.where((x) => x.id == routineId).firstOrNull;
  if (routine == null) return null;
  return (
    routines: _withCommitment(
      r,
      commitmentId,
      (c) => c.copyWith(
        uses: [
          for (final u in c.uses)
            if (u.routineId != routineId) u,
        ],
        tasks: [
          for (final t in c.tasks)
            if (t.link?.routineId != routineId) t,
        ],
      ),
    ),
    removal: (ownerId: commitmentId, name: routine.name, before: r),
  );
}

/// Makes a routine out of some of a commitment's own tasks, which stay where they are and follow
/// it from now on. They keep their ids, and so their history.
Routines? makeRoutine(
  Routines r,
  String commitmentId,
  Set<String> taskIds,
  String name,
  String newId,
) {
  final picked = [
    for (final t in tasksOf(r, commitmentId) ?? const <RoutineTask>[])
      if (t.link == null && taskIds.contains(t.id)) t,
  ];
  if (picked.isEmpty) return null;
  return _checked(
    _withCommitment(
      r,
      commitmentId,
      (c) => c.copyWith(
        uses: [
          ...c.uses,
          RoutineUse(routineId: newId),
        ],
        tasks: [
          for (final t in c.tasks)
            picked.contains(t)
                ? t.copyWith(link: TaskLink(routineId: newId))
                : t,
        ],
      ),
    ).copyWith(
      shared: [
        ...r.shared,
        SharedRoutine(id: newId, name: name.trim(), tasks: picked),
      ],
    ),
  );
}

List<Commitment> usersOf(Routines r, String routineId) => [
  for (final c in r.commitments)
    if (usesRoutine(c, routineId)) c,
];

/// "3 steps · 10 min"
String stepsLabel(SharedRoutine x) => switch (x.tasks.length) {
  0 => 'No steps yet',
  final n =>
    '$n ${n == 1 ? 'step' : 'steps'} · '
        '${taskMinutes(x.tasks.map((t) => t.minutes))} min',
};

/// "Used by Gym and Meeting friends", or "Not used yet".
String usedByLabel(Routines r, String routineId) {
  final names = [for (final c in usersOf(r, routineId)) c.name];
  return switch (names) {
    [] => 'Not used yet',
    [final one] => 'Used by $one',
    [...final most, final last] => 'Used by ${most.join(', ')} and $last',
  };
}

/// "Usually: Put on clothes", for a shared step named differently in one commitment.
String? usualName(Routines r, RoutineTask t) {
  final step = sharedStep(r, t);
  return step == null || step.name == t.name ? null : 'Usually: ${step.name}';
}

/// "+ Add a commitment": a one-hour "New commitment" at 6 pm on no days, so nothing rings
/// until its days are picked.
Routines? addCommitment(Routines r, String newId) => _checked(
  r.copyWith(
    commitments: [
      ...r.commitments,
      Commitment(
        id: newId,
        name: 'New commitment',
        startMinutes: 18 * 60,
        endMinutes: 19 * 60,
        days: 0,
        bufferMinutes: 5,
        on: true,
        tasks: const [],
      ),
    ],
  ),
);

Routines? renameCommitment(Routines r, String id, String name) =>
    _checked(_withCommitment(r, id, (c) => c.copyWith(name: name.trim())));

Routines removeCommitment(Routines r, String id) => r.copyWith(
  commitments: [
    for (final c in r.commitments)
      if (c.id != id) c,
  ],
);

// --- The day timeline (ADR 0032) ---------------------------------------------------------------

/// The wake time on one ISO [weekday] (1 = Monday). The usual time clears that day's own.
Routines? setWakeTimeOn(Routines r, int weekday, int minutes) {
  final byDay = [...r.wake.byDay];
  byDay[weekday - 1] = minutes == r.wake.minutes ? null : minutes;
  return _checked(r.copyWith(wake: r.wake.copyWith(byDay: byDay)));
}

/// The usual wake time; days with a time of their own keep it, and one that now matches the new
/// usual time goes back to following it.
Routines? setUsualWakeTime(Routines r, int minutes) => _checked(
  r.copyWith(
    wake: r.wake.copyWith(
      minutes: minutes,
      byDay: [for (final m in r.wake.byDay) m == minutes ? null : m],
    ),
  ),
);

/// "Copy to other days": [weekday]'s wake time becomes every day's (the usual time, no day of
/// its own).
Routines? copyWakeToAll(Routines r, int weekday) => _checked(
  r.copyWith(
    wake: r.wake.copyWith(
      minutes: wakeMinutesOn(r.wake, weekday),
      byDay: usualEveryDay,
    ),
  ),
);

/// Whether [weekday]'s wake time differs from any other day's that wakes.
bool wakeDiffersOn(Routines r, int weekday) {
  final here = wakeMinutesOn(r.wake, weekday);
  for (var d = 1; d <= 7; d++) {
    if (d != weekday &&
        appliesOn(r.wake.days, d) &&
        wakeMinutesOn(r.wake, d) != here) {
      return true;
    }
  }
  return false;
}

Routines? setWakeStyle(Routines r, AlertStyle style) =>
    _checked(r.copyWith(wake: r.wake.copyWith(style: style)));

Routines? setWakeVibrate(Routines r, bool on) =>
    _checked(r.copyWith(wake: r.wake.copyWith(vibrate: on)));

Routines? setCommitmentStyle(Routines r, String id, AlertStyle style) =>
    _checked(_withCommitment(r, id, (c) => c.copyWith(style: style)));

Routines? setCommitmentVibrate(Routines r, String id, bool on) =>
    _checked(_withCommitment(r, id, (c) => c.copyWith(vibrate: on)));

Routines setPaused(Routines r, bool paused) => r.copyWith(paused: paused);

/// "+ Add to this day": a new commitment on [weekday] only (see [addCommitment]).
Routines? addCommitmentOn(Routines r, String newId, int weekday) {
  final added = addCommitment(r, newId);
  if (added == null) return null;
  return _checked(
    _withCommitment(added, newId, (c) => c.copyWith(days: 1 << (weekday - 1))),
  );
}
