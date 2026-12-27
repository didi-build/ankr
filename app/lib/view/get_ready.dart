// What the get-ready checklist shows at a moment (ADR 0031; locked board screen): minutes until
// the commitment, each open task's risk colour, and ahead or behind. Pure; the rules are
// lib/core/routines.dart. With a trip (ADR 0043) the minutes are until leaving, then until the start. A list with no set start (ADR 0042) counts its steps instead, and nothing on
// it is late. A routine started against a time (ADR 0044) counts down to being ready, or to
// leaving and then to being there.

import 'dart:math' as math;

import '../alarms/phone_ready.dart';
import '../core/routines.dart';
import 'format.dart' show inLine;

/// Whole minutes until [at], rounded up; negative once late.
int minutesUntil(int at, int now) {
  final ms = at - now;
  return ms >= 0 ? (ms + 59999) ~/ 60000 : -((-ms) ~/ 60000);
}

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
    // On the way it is how early you left, and never ahead once it started.
    pace = switch ((run.leaveAt, run.leftAt)) {
      (final leaveAt?, final leftAt?) => math.min(
        minutesUntil(leaveAt, leftAt),
        minutesLeft,
      ),
      _ => paceMinutes(minutesLeft, open.map((t) => t.minutes)),
    };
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
  String get unit => run.toLeave
      ? (minutesLeft < 0 ? 'past leaving' : 'until you leave')
      : run.aim != null
      ? (minutesLeft < 0
            ? 'past the time'
            : run.aim == ReadyAim.ready
            ? 'left to get ready'
            : 'until you’re due')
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
      currentTask?.name ?? (run.current == leave ? 'Head out' : arrivalTitle);

  /// The big number: minutes left (or past), or of steps left where there is no start.
  int get bigMinutes => run.countdown ? minutesLeft.abs() : stepsLeft;

  /// What the big number counts, on one line: "min until you leave", "min of steps left".
  String get bigUnit => run.countdown ? 'min $unit' : 'min of steps left';

  /// "14 min ahead", "3 min behind", "No rush", "Right on time" to leave.
  String get paceLabel => !run.countdown
      ? 'No rush'
      : behind
      ? '${-pace} min behind'
      : pace == 0 && (run.leaveAt != null || run.aim != null)
      ? 'Right on time'
      : '$pace min ahead';

  /// The arrival band's kick: "GYM AT 8:30 · 12 MIN LEFT" or "· 4 MIN LATE".
  String arrivalLeft() =>
      minutesLeft >= 0 ? '$minutesLeft MIN LEFT' : '${-minutesLeft} MIN LATE';

  /// The finish line against a time: "Ready at 2:08, 2 min early.", and only when once it is past.
  static String aimedLine(ReadyAim aim, String clock, int dueAt, int at) {
    final early = minutesUntil(dueAt, at);
    final when = aim == ReadyAim.ready ? 'Ready at $clock' : 'Arrived $clock';
    if (early > 0) return '$when, $early min early.';
    return early == 0 ? '$when, right on time.' : '$when.';
  }

  /// The finish line: "Arrived 8:14, 16 min early." (the clock text from the caller).
  static String arrivedLine(String clock, int startAt, int arrivedAt) {
    final early = minutesUntil(startAt, arrivedAt);
    if (early > 0) return 'Arrived $clock, $early min early.';
    if (early == 0) return 'Arrived $clock, right on time.';
    return 'Arrived $clock, ${-early} min late.';
  }
}
