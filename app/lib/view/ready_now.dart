// "Get ready now" (ADR 0044): a shared routine started right away against a time, with no alarm to wait
// for. How long there is, whether that is to be ready or to be there (then with a trip), which
// routine, and the steps left out this once. Says whether it fits, and never stops it from starting.
//
// Pure: the choices and the time in, the words and what the phone starts out.

import '../alarms/phone_ready.dart' show EatWay;
import '../core/local_time.dart';
import '../core/routines.dart';
import 'any_time.dart';
import 'eating.dart';
import 'format.dart';

/// The times offered on the + page, then on the page itself.
const quickMinutes = [10, 20, 30, 45];
const moreQuickMinutes = [...quickMinutes, 60];

/// How long there can be, and the trip, in steps of five.
const readyNowRange = (5, 180);
const readyNowTripRange = (5, 120);

/// Whether the steps left fit, as the page's foot says it.
typedef ReadyFit = ({String title, String line, bool fits});

class ReadyNow {
  const ReadyNow({
    required this.routine,
    required this.minutes,
    required this.ticks,
    this.aim = ReadyAim.ready,
    this.tripMinutes = 15,
    this.leftOut = const {},
    required this.meals,
    this.eatWay,
    this.eatMinutes,
  });

  final AnyTimeThing routine;

  /// How long there is.
  final int minutes;
  final ReadyAim aim;

  /// Only counts to be [ReadyAim.there].
  final int tripMinutes;

  /// The ids of the steps not done this time.
  final Set<String> leftOut;

  /// The steps done today, by task id, with when.
  final Map<String, int> ticks;

  /// What was eaten today, for whether a meal is coming up (ADR 0047).
  final DayMeals meals;

  /// The answer to "When will you eat?" and the minutes for it; null until picked.
  final EatWay? eatWay;
  final int? eatMinutes;

  bool get there => aim == ReadyAim.there;

  /// The steps done earlier that count here.
  Map<String, int> get carried => routine.startingWith(ticks);

  ReadyNow _with({
    AnyTimeThing? routine,
    int? minutes,
    ReadyAim? aim,
    int? tripMinutes,
    Set<String>? leftOut,
    EatWay? eatWay,
    int? eatMinutes,
  }) => ReadyNow(
    routine: routine ?? this.routine,
    minutes: minutes ?? this.minutes,
    aim: aim ?? this.aim,
    tripMinutes: tripMinutes ?? this.tripMinutes,
    leftOut: leftOut ?? this.leftOut,
    ticks: ticks,
    meals: meals,
    eatWay: eatWay ?? this.eatWay,
    eatMinutes: eatMinutes ?? this.eatMinutes,
  );

  ReadyNow inMinutes(int minutes) =>
      _with(minutes: minutes.clamp(readyNowRange.$1, readyNowRange.$2));

  ReadyNow to(ReadyAim aim) => _with(aim: aim);

  ReadyNow tripOf(int minutes) => _with(
    tripMinutes: minutes.clamp(readyNowTripRange.$1, readyNowTripRange.$2),
  );

  /// Another routine, with all its steps.
  ReadyNow doing(AnyTimeThing routine) =>
      _with(routine: routine, leftOut: const {});

  /// Leaves step [id] out this once, or puts it back.
  ReadyNow toggled(String id) => _with(
    leftOut: leftOut.contains(id)
        ? ({...leftOut}..remove(id))
        : {...leftOut, id},
  );

  int get _trip => there ? tripMinutes : 0;

  // --- Eating (ADR 0047) ----------------------------------------------------------------------------

  /// The meal coming up before this is over, or null: nothing to ask.
  Meal? meal(int now, String zone) {
    final here = localParts(now, zone);
    if (toDayKey(here.year, here.month, here.day) != meals.day) return null;
    final from = here.hour * 60 + here.minute;
    return meals
        .at(from)
        .due(from: from, to: from + minutes + _openAfterMs ~/ minuteMs);
  }

  int get minutesToEat => eatMinutes ?? usualEatMinutes;

  /// Minutes to spare with [way]; negative when it is too long.
  int spareWith(EatWay way) =>
      minutes - _trip - _readyMinutes - minutesOf(way, minutesToEat);

  EatWay wayFor(Meal meal, int now, String zone) {
    final here = localParts(now, zone);
    return eatWay ??
        firstWay(
          meal,
          start: here.hour * 60 + here.minute + minutes,
          fits: spareWith(EatWay.before) >= 0,
        );
  }

  ReadyNow eating(EatWay way) => _with(eatWay: way);

  ReadyNow eatingBy(int delta) => _with(
    eatMinutes: (minutesToEat + delta).clamp(
      eatMinutesRange.$1,
      eatMinutesRange.$2,
    ),
  );

  /// The minutes of steps to do, with the food.
  int stepMinutes(int now, String zone) {
    final eat = meal(now, zone);
    return _readyMinutes +
        (eat == null ? 0 : minutesOf(wayFor(eat, now, zone), minutesToEat));
  }

  int get _readyMinutes {
    final done = carried;
    return taskMinutes([
      for (final t in routine.tasks)
        if (!done.containsKey(t.id) && !leftOut.contains(t.id)) t.minutes,
    ]);
  }

  int dueAt(int now) => now + minutes * minuteMs;

  /// When to head out; null without a trip.
  int? leaveAt(int now) => there ? dueAt(now) - tripMinutes * minuteMs : null;

  /// The trip alone takes all the time there is.
  bool get tripTooLong => _trip >= minutes;

  /// "by 2:30 pm"
  String by(int now, String zone) => 'by ${clockWithPeriod(dueAt(now), zone)}';

  /// "Head out by 2:15"
  String leaveLine(int now, String zone) => tripTooLong
      ? 'Head out right away'
      : 'Head out by ${clockTime(leaveAt(now)!, zone)}';

  ReadyFit fit(int now, String zone) {
    final steps = stepMinutes(now, zone);
    final spare = minutes - _trip - steps;
    final due = clockTime(dueAt(now), zone);
    if (spare >= 0 && !tripTooLong) {
      return (
        fits: true,
        title: steps == 0
            ? 'Nothing left to do first'
            : spare == 0
            ? 'It fits exactly'
            : 'It fits, with $spare min to spare',
        line: there
            ? '$steps min of steps, then head out by ${clockTime(leaveAt(now)!, zone)}'
            : '$steps min of steps, ready by $due at the latest',
      );
    }
    final really = clockTime(now + (steps + _trip) * minuteMs, zone);
    if (tripTooLong) {
      return (
        fits: false,
        title: 'The trip alone takes $tripMinutes min',
        line: steps == 0
            ? 'Head out now to be there around $really.'
            : 'With these steps, you’d be there around $really.',
      );
    }
    return (
      fits: false,
      title: '${-spare} min too long',
      line:
          'Leave a step out, or be ${there ? 'there' : 'ready'} around $really.',
    );
  }

  /// What the phone's alarm code starts (CommitmentRun.java): the list with its time, the steps done
  /// earlier, and the ones left out.
  Map<String, Object?> alarm({
    required String runId,
    required String day,
    required int now,
    required String zone,
  }) {
    final due = dueAt(now);
    final eat = meal(now, zone);
    final done = carried;
    return {
      'kind': 'commitment',
      'id': routine.id,
      'name': routine.name,
      'day': day,
      'at': now,
      'style': AlertStyle.alarm.name,
      'vibrate': true,
      'startAt': due,
      'endAt': due + _openAfterMs,
      'leaveAt': ?leaveAt(now),
      'tasks': [
        for (final t in tasksWithTicks(
          eat == null
              ? routine.tasks
              : withFood(
                  routine.tasks,
                  eat,
                  wayFor(eat, now, zone),
                  minutesToEat,
                ),
          done,
        ))
          {
            ...t,
            if (leftOut.contains(t['id']) && !done.containsKey(t['id']))
              'leftOut': true,
          },
      ],
      'runId': runId,
      'once': OnceRun(
        of: OnceOf.routine,
        timed: true,
        endAt: due + _openAfterMs,
        aim: aim,
      ).toJson(),
    };
  }

  /// The list closes this long after its time if nobody says they are ready.
  static const _openAfterMs = 60 * minuteMs;
}
