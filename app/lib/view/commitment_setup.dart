// "Be somewhere on time" (ADR 0043): one page that sets up something just once, or every week. The
// plan is worked backwards from when to be there: a few minutes early, the trip, then the steps to
// get ready, and the alarm before all of it. For one day it also says how that sits with the day's
// gym and wake alarm, and can change them for that day only.
//
// Pure: the draft, what each tap makes of it, and the words. The page is
// lib/screens/commitment_setup.dart.

import 'dart:math';

import '../alarms/phone_ready.dart';
import '../core/local_time.dart';
import '../core/routines.dart';
import 'eating.dart';
import 'format.dart';
import 'rhythm.dart' show minuteClock;
import 'routine_day.dart' show nextOnceFromHour;

/// Saved when nothing was typed.
const unnamed = 'Somewhere to be';

const _dayEnd = 24 * 60 - 1;

/// The latest it can start, on a quarter of an hour.
const latestStart = 23 * 60 + 45;
const _quarter = 15;

/// Up this long before getting ready starts.
const _wakeBefore = 15;

/// Without a wake alarm that day, one is offered before something that rings by then.
const _morningEnds = 10 * 60;

/// From this hour a new one is for tomorrow, as Today shows tomorrow's from then on; before it, for
/// today (ADR 0051).
const _tomorrowFrom = nextOnceFromHour * 60;

/// The day a new one opens on.
String firstDay(DayAndMinute now) =>
    addDays(now.day, now.minutes < _tomorrowFrom ? 0 : 1);

/// The day and minute it is, by the clock.
typedef DayAndMinute = ({String day, int minutes});

int _roundUp(int minutes) => (minutes / _quarter).ceil() * _quarter;

class SetupDraft {
  const SetupDraft._({
    required this.id,
    required this.isNew,
    required this.name,
    required this.weekly,
    required this.day,
    required this.startMinutes,
    required this.tripMinutes,
    required this.bufferMinutes,
    required this.steps,
    required this.prepMinutes,
    required this.uses,
    required this.skips,
    required this.wakeEarlier,
    required this.style,
    required this.vibrate,
    required this.meals,
    this.eatWay,
    this.times = const FoodTimes(),
  });

  /// A new one on [day], with the routine "Getting ready" if there is one. Today it starts late
  /// enough to do every step first.
  factory SetupDraft.fresh(
    Routines r, {
    required String id,
    required String day,
    required DayAndMinute now,
    required DayMeals meals,
    bool weekly = false,
  }) {
    final draft = SetupDraft._(
      id: id,
      isNew: true,
      name: '',
      weekly: weekly,
      day: day,
      startMinutes: 15 * 60,
      tripMinutes: 30,
      bufferMinutes: 5,
      steps: const [],
      prepMinutes: prepMinutesIn(r),
      uses: const [],
      skips: const {},
      wakeEarlier: false,
      style: AlertStyle.alarm,
      vibrate: true,
      meals: meals,
    );
    final ready = draft.withReady(r, true, now) ?? draft;
    final unhurried = ready._isToday(now)
        ? _roundUp(now.minutes + ready.startMinutes - ready.readyAt)
        : 0;
    return ready.at(max(ready.startMinutes, unhurried), now);
  }

  /// [c], set just once, to change it.
  factory SetupDraft.of(Commitment c, {required DayMeals meals}) =>
      SetupDraft._(
        id: c.id,
        isNew: false,
        name: c.name,
        weekly: false,
        day: c.date!,
        startMinutes: c.startMinutes,
        tripMinutes: c.tripMinutes,
        bufferMinutes: c.bufferMinutes,
        steps: [
          for (final t in withoutPrep(c.tasks))
            if (!isFoodStep(t.id)) t,
        ],
        prepMinutes:
            c.tasks.where((t) => t.id == prepId).firstOrNull?.minutes ??
            firstPrepMinutes,
        uses: c.uses,
        skips: {...c.skips},
        wakeEarlier: c.wakeMinutes != null,
        style: c.style,
        vibrate: c.vibrate,
        meals: meals,
        eatWay: c.tasks.any((t) => t.id == eatStepId)
            ? EatWay.before
            : c.tasks.any((t) => t.id == packStepId)
            ? EatWay.bring
            : EatWay.later,
        times: FoodTimes.of([
          for (final t in c.tasks) (id: t.id, minutes: t.minutes),
        ]),
      );

  final String id;
  final bool isNew;

  /// As typed.
  final String name;

  /// Every week on [day]'s weekday, rather than on [day] alone.
  final bool weekly;
  final String day;
  final int startMinutes;
  final int tripMinutes;
  final int bufferMinutes;

  /// Getting ready, without the food or "Mental preparation".
  final List<RoutineTask> steps;

  /// How long "Mental preparation" takes, first on any list (ADR 0054).
  final int prepMinutes;
  final List<RoutineUse> uses;

  /// The usual commitments that are off on [day] for this.
  final Set<String> skips;

  /// Wake up earlier on [day] for this.
  final bool wakeEarlier;
  final AlertStyle style;
  final bool vibrate;

  /// What was eaten today, for which meal lands on this.
  final DayMeals meals;

  /// The answer to "When will you eat?"; null until picked.
  final EatWay? eatWay;

  /// How long eating and packing take.
  final FoodTimes times;

  SetupDraft _with({
    String? name,
    bool? weekly,
    String? day,
    int? startMinutes,
    int? tripMinutes,
    int? bufferMinutes,
    List<RoutineTask>? steps,
    int? prepMinutes,
    List<RoutineUse>? uses,
    Set<String>? skips,
    bool? wakeEarlier,
    EatWay? eatWay,
    FoodTimes? times,
  }) => SetupDraft._(
    id: id,
    isNew: isNew,
    name: name ?? this.name,
    weekly: weekly ?? this.weekly,
    day: day ?? this.day,
    startMinutes: startMinutes ?? this.startMinutes,
    tripMinutes: tripMinutes ?? this.tripMinutes,
    bufferMinutes: bufferMinutes ?? this.bufferMinutes,
    steps: steps ?? this.steps,
    prepMinutes: prepMinutes ?? this.prepMinutes,
    uses: uses ?? this.uses,
    skips: skips ?? this.skips,
    wakeEarlier: wakeEarlier ?? this.wakeEarlier,
    style: style,
    vibrate: vibrate,
    meals: meals,
    eatWay: eatWay ?? this.eatWay,
    times: times ?? this.times,
  );

  int get leaveAt => startMinutes - bufferMinutes - tripMinutes;
  int get ringAt => leaveAt - taskMinutes(tasks.map((t) => t.minutes));

  /// When getting ready would start without any food.
  int get readyAt =>
      leaveAt - taskMinutes(withPrep(steps, prepMinutes).map((t) => t.minutes));

  int get _endMinutes => min(startMinutes + 60, _dayEnd);

  // --- Eating (ADR 0047) ----------------------------------------------------------------------------

  /// The meal that lands on this, or null: nothing to ask, or every week, where the day already goes
  /// around it.
  Meal? get meal => weekly || steps.length >= maxTasks - 1
      ? null
      : meals.on(day).due(from: readyAt, to: _endMinutes);

  EatWay wayFor(Meal meal) =>
      eatWay ??
      firstWay(
        meal,
        start: startMinutes,
        fits: readyAt - times.eat >= (day == meals.day ? meals.now ?? 0 : 0),
      );

  /// All of the list: "Mental preparation", then [steps], with the food.
  List<RoutineTask> get tasks => withPrep(switch (meal) {
    final meal? => withFood(steps, meal, wayFor(meal), times),
    null => steps,
  }, prepMinutes);

  /// When the steps start: after eating first, or early enough to pack at the end.
  int get stepsAt =>
      _prepared + (tasks.any((t) => t.id == eatStepId) ? times.eat : 0);

  /// When "Mental preparation" is over.
  int get _prepared => ringAt + (prep?.minutes ?? 0);

  /// The step the list opens with; null without any steps.
  RoutineTask? get prep => tasks.where((t) => t.id == prepId).firstOrNull;

  SetupDraft eating(EatWay way) => _with(eatWay: way);

  /// [way], picked, takes [delta] minutes longer.
  SetupDraft foodBy(EatWay way, int delta) =>
      _with(times: times.by(way, delta));

  /// The steps of its own, after the routine's.
  List<RoutineTask> get ownSteps => [
    for (final t in steps)
      if (t.link == null) t,
  ];

  bool get ready => uses.any((u) => u.routineId == starterId);

  /// The earliest start: its alarm rings the same day, and today there is still time to get there.
  int earliest(DayAndMinute now) => max(
    _quarter,
    max(
      _roundUp(startMinutes - readyAt),
      _isToday(now) ? _roundUp(now.minutes + tripMinutes + bufferMinutes) : 0,
    ),
  );

  /// This draft if its alarm rings that same day and there is time to get there, else null.
  SetupDraft? _fits(DayAndMinute now) =>
      readyAt >= 0 && (!_isToday(now) || leaveAt >= now.minutes) ? this : null;

  bool _isToday(DayAndMinute now) => !weekly && day == now.day;

  // --- What a tap makes of it; null when it can't be ----------------------------------------------

  SetupDraft named(String name) => _with(name: name);

  /// Another day, with its own gym and wake alarm; the start moves if that day needs it to.
  SetupDraft? on(String day, DayAndMinute now) {
    final moved = _with(day: day, skips: const {}, wakeEarlier: false);
    final first = moved.earliest(now);
    if (first > latestStart) return null;
    return moved._with(startMinutes: max(startMinutes, first));
  }

  SetupDraft? every({required bool week, required DayAndMinute now}) {
    if (week == weekly) return this;
    // Weekly picks among the next seven days.
    final near = day.compareTo(addDays(now.day, 7)) < 0;
    return _with(weekly: week).on(near ? day : _nearestSame(day, now.day), now);
  }

  static String _nearestSame(String day, String today) {
    for (var i = 0; i < 7; i++) {
      final d = addDays(today, i);
      if (isoWeekday(d) == isoWeekday(day)) return d;
    }
    return today;
  }

  SetupDraft startBy(int delta, DayAndMinute now) => at(
    delta < 0
        ? (startMinutes - 1) ~/ _quarter * _quarter
        : (startMinutes ~/ _quarter + 1) * _quarter,
    now,
  );

  /// Starts at [minutes], as near as can be.
  SetupDraft at(int minutes, DayAndMinute now) {
    final first = earliest(now);
    return _with(startMinutes: minutes.clamp(first, max(first, latestStart)));
  }

  SetupDraft? tripBy(int delta, DayAndMinute now) => _with(
    tripMinutes: (tripMinutes + delta).clamp(
      tripMinutesRange.$1,
      tripMinutesRange.$2,
    ),
  )._fits(now);

  SetupDraft? earlyBy(int delta, DayAndMinute now) => _with(
    bufferMinutes: (bufferMinutes + delta).clamp(
      bufferMinutesRange.$1,
      bufferMinutesRange.$2,
    ),
  )._fits(now);

  /// The routine "Getting ready" before it, or not.
  SetupDraft? withReady(Routines r, bool on, DayAndMinute now) {
    if (!on) {
      return _with(
        steps: ownSteps,
        uses: [
          for (final u in uses)
            if (u.routineId != starterId) u,
        ],
      );
    }
    if (!r.shared.any((x) => x.id == starterId)) return null;
    final used = _with(
      uses: [
        const RoutineUse(routineId: starterId),
        ...uses,
      ],
    );
    final synced = syncShared(r.copyWith(commitments: [used._plain(steps)]));
    return used
        ._with(steps: withoutPrep(synced.commitments.single.tasks))
        ._fits(now);
  }

  /// Two are kept: for the food and "Mental preparation".
  bool get canAddStep => steps.length < maxTasks - 2;

  SetupDraft? addStep(String id, String name, DayAndMinute now) {
    final text = _sentence(name);
    if (text.isEmpty || !canAddStep) return null;
    return _with(
      steps: [
        ...steps,
        RoutineTask(id: id, name: text, minutes: 5),
      ],
    )._fits(now);
  }

  SetupDraft? stepBy(String taskId, int delta, DayAndMinute now) => _with(
    steps: [
      for (final t in steps)
        t.id == taskId
            ? t.copyWith(
                minutes: (t.minutes + delta).clamp(5, taskMinutesRange.$2),
              )
            : t,
    ],
  )._fits(now);

  SetupDraft? prepBy(int delta, DayAndMinute now) =>
      _with(prepMinutes: (prepMinutes + delta).clamp(5, taskMinutesRange.$2))
          ._fits(now);

  SetupDraft withoutStep(String taskId) => _with(
    steps: [
      for (final t in steps)
        if (t.id != taskId) t,
    ],
  );

  SetupDraft skipping(String id, bool off) =>
      _with(skips: off ? {...skips, id} : skips.difference({id}));

  SetupDraft wakingEarlier(bool on) => _with(wakeEarlier: on);

  // --- Saving -------------------------------------------------------------------------------------

  Commitment _plain(
    List<RoutineTask> tasks, {
    List<String> skips = const [],
    int? wakeMinutes,
  }) => Commitment(
    id: id,
    name: _sentence(name).isEmpty ? unnamed : _sentence(name),
    startMinutes: startMinutes,
    endMinutes: _endMinutes,
    days: weekly ? 1 << (isoWeekday(day) - 1) : 0,
    bufferMinutes: bufferMinutes,
    on: true,
    tasks: tasks,
    uses: uses,
    style: style,
    vibrate: vibrate,
    tripMinutes: tripMinutes,
    date: weekly ? null : day,
    skips: skips,
    wakeMinutes: wakeMinutes,
  );

  /// [r] with this in it, and without what was just once on a day gone by. Null at the limit.
  Routines? saveIn(Routines r, DayAndMinute now) {
    final kept = withoutPast(r, now.day);
    final also = AlsoThatDay(this, kept, now);
    final mine = _plain(
      tasks,
      skips: [
        for (final g in also.commitments)
          if (skips.contains(g.commitment.id)) g.commitment.id,
      ],
      wakeMinutes: wakeEarlier ? also.wake?.earlier : null,
    );
    final next = syncShared(
      kept.copyWith(
        commitments: [
          for (final c in kept.commitments) c.id == id ? mine : c,
          if (!kept.commitments.any((c) => c.id == id)) mine,
        ],
      ),
    );
    return validRoutines(next) ? next : null;
  }
}

String _sentence(String text) {
  final name = text.trim();
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

// --- The rest of that day --------------------------------------------------------------------------

/// A usual commitment on the same day.
typedef AlsoCommitment = ({
  Commitment commitment,

  /// "Gym, 8:30 to 9:30"
  String title,
  String text,

  /// Off that day.
  bool off,

  /// "Keep gym", "No gym Fri"
  String keep,
  String drop,
});

/// The wake alarm that day, when getting ready starts before it.
typedef AlsoWake = ({
  /// "Your wake alarm is at 7:45", "No wake alarm that day"
  String title,
  String text,
  String keep,
  String change,
  int earlier,
});

/// How [draft] sits with the usual day in the routines: nothing for a weekly one.
class AlsoThatDay {
  factory AlsoThatDay(SetupDraft draft, Routines routines, DayAndMinute now) {
    if (draft.weekly) return const AlsoThatDay._([], null);
    final r = routines.copyWith(
      commitments: [
        for (final c in routines.commitments)
          if (c.id != draft.id) c,
      ],
    );
    bool ahead(int minutes) => draft.day != now.day || minutes > now.minutes;
    return AlsoThatDay._([
      for (final c in commitmentsOn(r, draft.day))
        if (c.date == null && ahead(ringMinutes(c))) _commitment(draft, c),
    ], _wake(draft, r, ahead));
  }

  const AlsoThatDay._(this.commitments, this.wake);

  final List<AlsoCommitment> commitments;
  final AlsoWake? wake;

  bool get isEmpty => commitments.isEmpty && wake == null;

  static AlsoCommitment _commitment(SetupDraft draft, Commitment c) {
    String clock(int minutes) => minuteAsClock(minutes).time;
    final day = weekdayName(draft.day);
    final off = draft.skips.contains(c.id);
    final name = inLine(c.name);
    final String text;
    if (off) {
      text = 'Off this $day only. Its alarm won’t ring.';
    } else if (draft.ringAt >= c.endMinutes) {
      text =
          'Both fit. Go or don’t, this alarm stays the same. If you go, be '
          'home by ${clock(draft.ringAt)}.';
    } else if (ringMinutes(c) >= draft.startMinutes) {
      text = 'Both fit. The $name comes after.';
    } else {
      text =
          'These overlap: you’d start getting ready at '
          '${clock(draft.ringAt)}. To do both, leave the $name early.';
    }
    return (
      commitment: c,
      title: '${c.name}, ${clock(c.startMinutes)} to ${clock(c.endMinutes)}',
      text: text,
      off: off,
      keep: 'Keep $name',
      drop: 'No $name ${shortWeekday(draft.day)}',
    );
  }

  static AlsoWake? _wake(
    SetupDraft draft,
    Routines r,
    bool Function(int) ahead,
  ) {
    final usual = wakesOn(r, draft.day) ? wakeMinutesFor(r, draft.day) : null;
    final ring = draft.ringAt;
    if (ring < _wakeBefore || ring >= (usual ?? _morningEnds)) return null;
    final earlier = (ring - _wakeBefore) ~/ 5 * 5;
    if (!ahead(earlier)) return null;
    final change = 'Wake me ${minuteAsClock(earlier).time}';
    if (usual == null) {
      return (
        title: 'No wake alarm that day',
        text: 'This would be the first thing to ring.',
        keep: 'Leave it off',
        change: change,
        earlier: earlier,
      );
    }
    final at = minuteAsClock(usual).time;
    return (
      title: 'Your wake alarm is at $at',
      text: 'That’s after you need to start getting ready.',
      keep: 'Keep $at',
      change: change,
      earlier: earlier,
    );
  }
}

// --- Words ------------------------------------------------------------------------------------------

/// "today", "tomorrow", "Friday" within the week, "Dec 31" after.
String _dayWord(String day, String today) => day == today
    ? 'today'
    : day == addDays(today, 1)
    ? 'tomorrow'
    : day.compareTo(addDays(today, 7)) < 0
    ? weekdayName(day)
    : monthDay(day);

extension SetupWords on SetupDraft {
  /// "Tomorrow, Friday Dec 25", "Every Friday"
  String dayLine(String today) {
    if (weekly) return 'Every ${weekdayName(day)}';
    final date = '${weekdayName(day)} ${monthDay(day)}';
    return day == today
        ? 'Today, $date'
        : day == addDays(today, 1)
        ? 'Tomorrow, $date'
        : date;
  }

  /// "Around 9:30, when you’d be on your way."
  String mealLine(Meal meal) =>
      'Around ${minuteAsClock(meal.minutes).time}, when you’d be '
      '${meal.minutes < leaveAt
          ? 'getting ready'
          : meal.minutes < startMinutes - bufferMinutes
          ? 'on your way'
          : 'there'}.';

  bool _ringsNow(DayAndMinute now) => _isToday(now) && ringAt <= now.minutes;

  /// The alarm's time in the plan: "2:05", or "now" when that is past already.
  String ringClock(DayAndMinute now) =>
      _ringsNow(now) ? 'now' : minuteAsClock(ringAt).time;

  /// When to eat first, in the plan.
  String eatClock(DayAndMinute now) =>
      _ringsNow(now) ? 'now' : minuteAsClock(_prepared).time;

  /// "Alarm rings Friday", and "2:05 pm".
  ({String when, String time}) ringLine(DayAndMinute now) => _ringsNow(now)
      ? (when: 'That’s soon, so it rings', time: 'right away')
      : (
          when: weekly
              ? 'Alarm rings ${weekdayName(day)}s'
              : 'Alarm rings ${_dayWord(day, now.day)}',
          time: minuteClock(ringAt),
        );

  String action(String today) => !isNew
      ? 'Save'
      : weekly
      ? 'Set for every ${weekdayName(day)}'
      : 'Set for ${_dayWord(day, today)}';

  /// What is said once it is saved.
  String saved(String today) => !isNew
      ? 'Saved'
      : weekly
      ? 'Set for every ${weekdayName(day)}'
      : 'Set for ${_dayWord(day, today)} at ${minuteAsClock(startMinutes).time}';
}
