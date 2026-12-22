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

Routines? stepTask(Routines r, String id, String taskId, int delta) => _checked(
  _withCommitment(
    r,
    id,
    (c) => c.copyWith(
      tasks: [
        for (final t in c.tasks)
          t.id == taskId ? t.copyWith(minutes: t.minutes + delta) : t,
      ],
    ),
  ),
);

Routines? renameTask(Routines r, String id, String taskId, String name) =>
    _checked(
      _withCommitment(
        r,
        id,
        (c) => c.copyWith(
          tasks: [
            for (final t in c.tasks)
              t.id == taskId ? t.copyWith(name: name.trim()) : t,
          ],
        ),
      ),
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
) => _checked(
  _withCommitment(
    r,
    id,
    (c) => c.copyWith(
      tasks: [
        for (final t in c.tasks)
          t.id == taskId ? t.copyWith(items: change(t.items)) : t,
      ],
    ),
  ),
);

/// A removed task and where it was, for Undo.
typedef RemovedTask = ({String commitmentId, int index, RoutineTask task});

/// Removes a task; null when there is no such task.
({Routines routines, RemovedTask removed})? removeTask(
  Routines r,
  String id,
  String taskId,
) {
  final c = r.commitments.where((c) => c.id == id).firstOrNull;
  final index = c?.tasks.indexWhere((t) => t.id == taskId) ?? -1;
  if (c == null || index < 0) return null;
  return (
    routines: _withCommitment(
      r,
      id,
      (c) => c.copyWith(tasks: [...c.tasks]..removeAt(index)),
    ),
    removed: (commitmentId: id, index: index, task: c.tasks[index]),
  );
}

/// Undo: puts the task back where it was (or at the end, if the list got shorter).
Routines? restoreTask(Routines r, RemovedTask removed) => _checked(
  _withCommitment(r, removed.commitmentId, (c) {
    final tasks = [...c.tasks];
    tasks.insert(removed.index.clamp(0, tasks.length), removed.task);
    return c.copyWith(tasks: tasks);
  }),
);

/// A task dragged from [from] to [to] (both positions in the list before the move); the order
/// is the order they're done in, so the checklist follows it.
Routines? moveTask(Routines r, String id, int from, int to) => _checked(
  _withCommitment(r, id, (c) {
    if (from < 0 || from >= c.tasks.length) return c;
    final tasks = [...c.tasks];
    final task = tasks.removeAt(from);
    tasks.insert(to.clamp(0, tasks.length), task);
    return c.copyWith(tasks: tasks);
  }),
);

/// "+ Add a task": a 5-minute "New task" at the end, named by the caller's [newId].
Routines? addTask(Routines r, String id, String newId) => _checked(
  _withCommitment(
    r,
    id,
    (c) => c.copyWith(
      tasks: [
        ...c.tasks,
        RoutineTask(id: newId, name: 'New task', minutes: 5),
      ],
    ),
  ),
);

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
