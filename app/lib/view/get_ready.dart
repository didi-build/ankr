// What the get-ready checklist shows at a moment (ADR 0031; locked board screen): minutes until
// the commitment, each open task's risk colour, and ahead or behind. Pure; the rules are
// lib/core/routines.dart. A list with no set start (ADR 0042) counts its steps instead, and nothing on
// it is late.

import '../alarms/phone_ready.dart';
import '../core/routines.dart';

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
    : minutesLeft = minutesUntil(run.startAt, now) {
    final open = run.openTasks;
    final risks = taskRisks(
      open.map((t) => t.minutes),
      minutesLeft < 0 ? 0 : minutesLeft,
    );
    _risk = {for (var i = 0; i < open.length; i++) open[i].id: risks[i]};
    pace = paceMinutes(minutesLeft, open.map((t) => t.minutes));
  }

  final ReadyRun run;

  /// Minutes until the start; negative once late.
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

  /// "14 min ahead", "3 min behind", "No rush".
  String get paceLabel => !run.countdown
      ? 'No rush'
      : behind
      ? '${-pace} min behind'
      : '$pace min ahead';

  /// The arrival band's kick: "GYM AT 8:30 · 12 MIN LEFT" or "· 4 MIN LATE".
  String arrivalLeft() =>
      minutesLeft >= 0 ? '$minutesLeft MIN LEFT' : '${-minutesLeft} MIN LATE';

  /// The finish line: "Arrived 8:14, 16 min early." (the clock text from the caller).
  static String arrivedLine(String clock, int startAt, int arrivedAt) {
    final early = minutesUntil(startAt, arrivedAt);
    if (early > 0) return 'Arrived $clock, $early min early.';
    if (early == 0) return 'Arrived $clock, right on time.';
    return 'Arrived $clock, ${-early} min late.';
  }
}
