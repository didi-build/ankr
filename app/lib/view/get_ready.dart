// What the get-ready checklist shows at a moment (ADR 0031; locked board screen): minutes until
// the commitment, each open task's risk colour, and ahead or behind. Pure; the rules are
// lib/core/routines.dart. With a trip (ADR 0043) the minutes are until leaving. A list with no set
// start (ADR 0042) counts its steps instead, and nothing on it is late. A routine started against a time (ADR 0044) counts down to being ready, or to
// leaving.

import '../alarms/phone_ready.dart';
import '../core/routines.dart';
import 'format.dart' show inLine;

/// Whole minutes until [at], rounded up; negative once late.
int minutesUntil(int at, int now) {
  final ms = at - now;
  return ms >= 0 ? (ms + 59999) ~/ 60000 : -((-ms) ~/ 60000);
}

/// "3 min ahead", "5 min behind", "right on time"
String paceWords(int pace) => pace == 0
    ? 'right on time'
    : pace < 0
    ? '${-pace} min behind'
    : '$pace min ahead';

/// Said when a task is swiped done with [left] small items still open (ADR 0035).
String itemsFirst(int left) => left == 1
    ? 'Tick or skip the last one first'
    : 'Tick or skip these $left first';

class GetReadyView {
  GetReadyView(this.run, int now)
    : minutesLeft = minutesUntil(run.target, now) {
    final open = run.openTasks;
    final risks = taskRisks(
      open.map((t) => t.minutes),
      minutesLeft < 0 ? 0 : minutesLeft,
    );
    _risk = {for (var i = 0; i < open.length; i++) open[i].id: risks[i]};
    pace = paceMinutes(minutesLeft, open.map((t) => t.minutes));
  }

  final ReadyRun run;

  /// Minutes until leaving, or the start; negative once late.
  final int minutesLeft;
  late final Map<String, TaskRisk> _risk;

  /// Ahead (positive) or behind (negative): minutes left less the open tasks.
  late final int pace;

  bool get behind => run.countdown && pace < 0;

  /// Minutes of steps still open.
  int get stepsLeft => taskMinutes(run.openTasks.map((t) => t.minutes));

  /// An open task's risk; fits for any other.
  TaskRisk riskOf(ReadyTask task) =>
      run.countdown ? _risk[task.id] ?? TaskRisk.fits : TaskRisk.fits;

  /// What follows the minutes: "until you leave", "past leaving", "until gym", "late".
  String get unit => run.leaveAt != null
      ? (minutesLeft < 0 ? 'past leaving' : 'until you leave')
      : run.aim != null
      ? (minutesLeft < 0 ? 'past the time' : 'left to get ready')
      : minutesLeft < 0
      ? (run.oneTime ? 'past the start' : 'late')
      : run.oneTime
      ? 'until it starts'
      : 'until ${inLine(run.name)}';

  /// What says you made it: "I'm at the gym", "I'm there", "I'm ready".
  String get arrivalTitle => run.aim == ReadyAim.ready
      ? "I'm ready"
      : run.oneTime || run.aim == ReadyAim.there
      ? "I'm there"
      : "I'm at the ${run.name.toLowerCase()}";

  /// The current task, or null on "Head out", the arrival and once done.
  ReadyTask? get currentTask =>
      run.tasks.where((t) => t.id == run.current).firstOrNull;

  /// What to do now, by name.
  String get nowTitle =>
      currentTask?.title ?? (run.current == leave ? 'Head out' : arrivalTitle);

  /// The big number: minutes left (or past), or of steps left where there is no start.
  int get bigMinutes => run.countdown ? minutesLeft.abs() : stepsLeft;

  /// What the big number counts, on one line: "min until you leave", "min of steps left".
  String get bigUnit => run.countdown ? 'min $unit' : 'min of steps left';

  /// Ahead or behind if the food on the list took [minutes] (ADR 0047).
  int paceWithFood(int minutes) => paceMinutes(minutesLeft, [
    for (final t in run.openTasks)
      if (!isFoodStep(t.id)) t.minutes,
    minutes,
  ]);

  /// Ahead or behind with one more step of [minutes] (ADR 0048).
  int paceWithStep(int minutes) => pace - minutes;

  /// "14 min ahead", "3 min behind", "No rush", "Right on time" to leave.
  String get paceLabel => !run.countdown
      ? 'No rush'
      : behind
      ? '${-pace} min behind'
      : pace == 0 && (run.leaveAt != null || run.aim != null)
      ? 'Right on time'
      : '$pace min ahead';

  /// The last band's kick: "BY 8:30 · 12 MIN LEFT" or "· 4 MIN LATE".
  String arrivalLeft() =>
      minutesLeft >= 0 ? '$minutesLeft MIN LEFT' : '${-minutesLeft} MIN LATE';

  /// The finish line: "Left 2:21, 4 min early.", and only when once it is past: late can't be helped
  /// any more. [verb] is "Left" or "Ready at", [clock] the time [at] as text.
  static String finishLine(String verb, String clock, int dueAt, int at) {
    final early = minutesUntil(dueAt, at);
    if (early > 0) return '$verb $clock, $early min early.';
    return early == 0 ? '$verb $clock, right on time.' : '$verb $clock.';
  }
}
