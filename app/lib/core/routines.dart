// The wake alarm and time commitments (ADR 0031): what Settings › My rhythm sets up, and the
// rules that turn it into alarm times. The Dart twin of src/core/routines.ts;
// test/fixtures/core-cases.json (area `routines`) checks they agree (ADR 0029, decision 6).
//
// A commitment is something at a fixed time (the gym at 8:30). Its alarm rings early enough to do
// every get-ready task: start − tasks − buffer. The wake alarm is separate and only gets you up.
//
// Days are a 7-bit mask, bit 0 = Monday … bit 6 = Sunday. Times of day are minutes after local
// midnight.
//
// Pure: no I/O.

class RoutineTask {
  const RoutineTask({
    required this.id,
    required this.name,
    required this.minutes,
    this.items = const [],
  });

  /// Made on the phone; stays when the task is renamed, so history can follow it.
  final String id;
  final String name;

  /// Rough minutes it takes ("~5 min").
  final int minutes;

  /// Small things that go with it, too quick for a line of their own ("Grab a protein bar"):
  /// shown under the task while it's current, with no time and no tick (Didi, 2026-12-22).
  final List<String> items;

  RoutineTask copyWith({String? name, int? minutes, List<String>? items}) =>
      RoutineTask(
        id: id,
        name: name ?? this.name,
        minutes: minutes ?? this.minutes,
        items: items ?? this.items,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'minutes': minutes,
    'items': items,
  };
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
    this.style = AlertStyle.alarm,
    this.vibrate = true,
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

  /// How its alarm reaches you (ADR 0032).
  final AlertStyle style;
  final bool vibrate;

  Commitment copyWith({
    String? name,
    int? startMinutes,
    int? endMinutes,
    int? days,
    int? bufferMinutes,
    bool? on,
    List<RoutineTask>? tasks,
    AlertStyle? style,
    bool? vibrate,
  }) => Commitment(
    id: id,
    name: name ?? this.name,
    startMinutes: startMinutes ?? this.startMinutes,
    endMinutes: endMinutes ?? this.endMinutes,
    days: days ?? this.days,
    bufferMinutes: bufferMinutes ?? this.bufferMinutes,
    on: on ?? this.on,
    tasks: tasks ?? this.tasks,
    style: style ?? this.style,
    vibrate: vibrate ?? this.vibrate,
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
    'style': style.name,
    'vibrate': vibrate,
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

  WakeAlarm copyWith({
    bool? on,
    int? minutes,
    int? days,
    List<int?>? byDay,
    AlertStyle? style,
    bool? vibrate,
  }) => WakeAlarm(
    on: on ?? this.on,
    minutes: minutes ?? this.minutes,
    days: days ?? this.days,
    byDay: byDay ?? this.byDay,
    style: style ?? this.style,
    vibrate: vibrate ?? this.vibrate,
  );

  Map<String, Object?> toJson() => {
    'on': on,
    'minutes': minutes,
    'days': days,
    'byDay': byDay,
    'style': style.name,
    'vibrate': vibrate,
  };
}

/// What Settings › My rhythm saves for the wake alarm and the commitments.
class Routines {
  const Routines({
    required this.wake,
    required this.commitments,
    this.paused = false,
  });

  final WakeAlarm wake;
  final List<Commitment> commitments;

  /// "Pause all alerts": nothing rings (wake, commitments, food), the plan stays (ADR 0032).
  final bool paused;

  Routines copyWith({
    WakeAlarm? wake,
    List<Commitment>? commitments,
    bool? paused,
  }) => Routines(
    wake: wake ?? this.wake,
    commitments: commitments ?? this.commitments,
    paused: paused ?? this.paused,
  );

  Map<String, Object?> toJson() => {
    'wake': wake.toJson(),
    'commitments': [for (final c in commitments) c.toJson()],
    'paused': paused,
  };
}

const everyDay = 0x7f;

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
        RoutineTask(id: 'teeth', name: 'Brush my teeth', minutes: 3),
        RoutineTask(id: 'clothes', name: 'Put on gym clothes', minutes: 5),
        RoutineTask(id: 'water', name: 'Fill my water bottle', minutes: 2),
        RoutineTask(id: 'bag', name: 'Pack my gym bag', minutes: 5),
        RoutineTask(id: 'out', name: 'Head out to the gym', minutes: 10),
      ],
    ),
  ],
);

/// Snooze lengths, one per ring: shorter each time, then no Snooze.
const snoozeLadder = [9, 7, 5, 3];

/// "Still up?" asks this long after the wake alarm stops.
const stillUpAfterMinutes = 5;

/// With no answer this long, the wake alarm rings again (without Snooze).
const stillUpWaitMinutes = 2;

const nameLength = 60;
const taskMinutesRange = (1, 120);
const bufferMinutesRange = (0, 60);
const maxCommitments = 10;
const maxTasks = 20;

/// The most small items one task can have.
const maxTaskItems = 8;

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

/// When the commitment's alarm rings: its start, less every task, less the buffer.
int ringMinutes(Commitment c) =>
    c.startMinutes -
    taskMinutes(c.tasks.map((t) => t.minutes)) -
    c.bufferMinutes;

/// Ahead (positive) or behind (negative): minutes until the commitment, less the open tasks.
int paceMinutes(int minutesLeft, Iterable<int> openTaskMinutes) =>
    minutesLeft - taskMinutes(openTaskMinutes);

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

/// The commitments that ring on a day, by ring time.
List<Commitment> commitmentsOn(Routines r, String day) {
  final weekday = isoWeekday(day);
  final list = r.commitments
      .where((c) => c.on && appliesOn(c.days, weekday))
      .toList();
  // A stable sort, as JavaScript's is.
  final indexed = list.asMap().entries.toList()
    ..sort((a, b) {
      final d = ringMinutes(a.value) - ringMinutes(b.value);
      return d != 0 ? d : a.key - b.key;
    });
  return [for (final e in indexed) e.value];
}

/// Whether the wake alarm is set for a day (it shows on Today even when quiet or paused).
bool wakesOn(Routines r, String day) =>
    r.wake.on && appliesOn(r.wake.days, isoWeekday(day));

/// The wake time on an ISO weekday (1 = Monday): that day's own time, else the usual one.
int wakeMinutesOn(WakeAlarm wake, int isoWeekdayNumber) =>
    wake.byDay[isoWeekdayNumber - 1] ?? wake.minutes;

/// Whether a stop with this style makes a sound: everything but quiet, and nothing while paused.
bool rings(Routines r, AlertStyle style) =>
    !r.paused && style != AlertStyle.quiet;

final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Whether the settings make sense: minutes within the day, a start before the end, names of 1
/// to 60 characters, tasks of 1 to 120 minutes with up to 8 small items (named like a task), a
/// buffer of 0 to 60, unique ids, and an alarm that rings on the same day.
bool validRoutines(Routines r) {
  bool minuteOfDay(int n) => n >= 0 && n < 24 * 60;
  bool mask(int n) => n >= 0 && n <= everyDay;
  bool name(String s) => s.trim().isNotEmpty && s.length <= nameLength;
  bool between(int n, (int, int) range) => n >= range.$1 && n <= range.$2;
  if (!minuteOfDay(r.wake.minutes) || !mask(r.wake.days)) return false;
  if (r.wake.byDay.length != 7) return false;
  if (!r.wake.byDay.every((m) => m == null || minuteOfDay(m))) return false;
  if (r.commitments.length > maxCommitments) return false;
  if (r.commitments.map((c) => c.id).toSet().length != r.commitments.length) {
    return false;
  }
  return r.commitments.every(
    (c) =>
        _id.hasMatch(c.id) &&
        name(c.name) &&
        minuteOfDay(c.startMinutes) &&
        minuteOfDay(c.endMinutes) &&
        c.startMinutes < c.endMinutes &&
        mask(c.days) &&
        between(c.bufferMinutes, bufferMinutesRange) &&
        c.tasks.length <= maxTasks &&
        c.tasks.map((t) => t.id).toSet().length == c.tasks.length &&
        c.tasks.every(
          (t) =>
              _id.hasMatch(t.id) &&
              name(t.name) &&
              between(t.minutes, taskMinutesRange) &&
              t.items.length <= maxTaskItems &&
              t.items.every(name),
        ) &&
        ringMinutes(c) >= 0,
  );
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
  final byDay = w['byDay'];
  return Routines(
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
    ),
    paused: v['paused'] is bool ? v['paused'] as bool : false,
    commitments: commitments is List
        ? [for (final c in commitments) ?_commitmentFrom(c)]
        : d.commitments,
  );
}

Commitment? _commitmentFrom(Object? value) {
  if (value is! Map || value['id'] is! String || value['name'] is! String) {
    return null;
  }
  final start = _int(value['startMinutes']);
  final end = _int(value['endMinutes']);
  if (start == null || end == null) return null;
  final tasks = value['tasks'];
  return Commitment(
    id: value['id'] as String,
    name: value['name'] as String,
    startMinutes: start,
    endMinutes: end,
    days: _int(value['days']) ?? 0,
    bufferMinutes: _int(value['bufferMinutes']) ?? 0,
    on: value['on'] is bool ? value['on'] as bool : true,
    tasks: tasks is List
        ? [
            for (final t in tasks)
              if (t is Map &&
                  t['id'] is String &&
                  t['name'] is String &&
                  _int(t['minutes']) != null)
                RoutineTask(
                  id: t['id'] as String,
                  name: t['name'] as String,
                  minutes: _int(t['minutes'])!,
                  items: _itemsFrom(t['items']),
                ),
          ]
        : const [],
    style: _styleFrom(value['style']),
    vibrate: value['vibrate'] is bool ? value['vibrate'] as bool : true,
  );
}

/// A task's small items: the strings of a list; anything else is none.
List<String> _itemsFrom(Object? value) => value is List
    ? [
        for (final x in value)
          if (x is String) x,
      ]
    : const [];
