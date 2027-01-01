// When to eat around a plan (ADR 0047): which meal lands on it, the three answers to "When will you
// eat?", and the step each one puts on the list. Asked by "Be somewhere on time", "Get ready now" and
// the live list of either.
//
// Pure: times and choices in, steps and words out.

import 'dart:math';

import '../alarms/phone_ready.dart';
import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/local_time.dart';
import '../core/nudges.dart' show firstMealAfter;
import '../core/routines.dart';
import '../core/types.dart' show TimedEntry;
import 'today.dart' show capitalised;

const _packName = 'Pack something to eat';

/// How long eating first takes, and packing food to bring, each changed in steps of five.
class FoodTimes {
  const FoodTimes({this.eat = 20, this.pack = 5});

  /// The times of the food steps in [steps], and the usual ones without.
  factory FoodTimes.of(Iterable<({String id, int minutes})> steps) {
    int? of(String id) => steps.where((s) => s.id == id).firstOrNull?.minutes;
    const usual = FoodTimes();
    return FoodTimes(
      eat: of(eatStepId) ?? usual.eat,
      pack: of(packStepId) ?? usual.pack,
    );
  }

  final int eat;
  final int pack;

  static const range = (5, 60);

  /// The minutes [way] adds to the list.
  int of(EatWay way) => switch (way) {
    EatWay.before => eat,
    EatWay.bring => pack,
    EatWay.later => 0,
  };

  /// [way]'s time, [delta] longer.
  FoodTimes by(EatWay way, int delta) {
    final minutes = (of(way) + delta).clamp(range.$1, range.$2);
    return FoodTimes(
      eat: way == EatWay.before ? minutes : eat,
      pack: way == EatWay.bring ? minutes : pack,
    );
  }
}

const _meals = {EntryName.breakfast, EntryName.lunch, EntryName.dinner};

/// What each answer is called; [later] is said the night before, and while getting ready.
String wayLabel(EatWay way, {String later = 'I’ll decide later'}) =>
    switch (way) {
      EatWay.before => 'Before I go',
      EatWay.bring => 'Bring it with me',
      EatWay.later => later,
    };

/// A meal that lands on a plan.
class Meal {
  const Meal(this.title, this.minutes);

  /// "Breakfast"
  final String title;

  /// When it is due, in minutes into the day.
  final int minutes;

  /// The step of eating it.
  RoutineTask step(int minutes) => RoutineTask(
    id: eatStepId,
    name: 'Eat ${title.toLowerCase()}',
    minutes: minutes,
  );
}

/// The step of packing food to bring.
RoutineTask packStep(int minutes) =>
    RoutineTask(id: packStepId, name: _packName, minutes: minutes);

/// [steps] with [meal] eaten first (after "Mental preparation"), packed last, or neither.
List<RoutineTask> withFood(
  List<RoutineTask> steps,
  Meal? meal,
  EatWay way,
  FoodTimes times,
) => meal == null
    ? steps
    : switch (way) {
        EatWay.before => [
          for (final t in steps)
            if (t.id == prepId) t,
          meal.step(times.eat),
          ...withoutPrep(steps),
        ],
        EatWay.bring => [...steps, packStep(times.pack)],
        EatWay.later => steps,
      };

/// The answer to begin with for [meal], before anyone picks: eating first when it would land before
/// [start] and there is time for it. Landing later, it may be what you are going for.
EatWay firstWay(Meal meal, {required int start, required bool fits}) =>
    fits && meal.minutes < start ? EatWay.before : EatWay.later;

/// What was logged on [day], and the usual gap between meals.
class DayMeals {
  const DayMeals({
    required this.day,
    this.logged = const [],
    this.gap = nextWindowOpensAfterMs ~/ minuteMs,
    this.now,
    this.routines,
  });

  factory DayMeals.of(
    String day,
    Iterable<TimedEntry> entries, {
    required String zone,
    required int cutoffMinutes,
    required int gapMs,
    required int now,
    Routines? routines,
  }) => DayMeals(
    day: day,
    logged: [
      for (final e in sortEntries(entries))
        minutesIntoDay(e.startedAt, e.tz.isEmpty ? zone : e.tz, cutoffMinutes),
    ],
    gap: gapMs ~/ minuteMs,
    now: now,
    routines: routines,
  );

  final String day;

  /// Minutes into the day, oldest first.
  final List<int> logged;
  final int gap;

  /// The minute it is, when [day] is today: a meal overdue is due now.
  final int? now;

  /// For when the day starts, and so when its first meal is due (ADR 0053).
  final Routines? routines;

  /// When the first meal is due, being up by [from] whatever the wake alarm says.
  int _firstMeal(int from) {
    final r = routines;
    return firstMealAfter(
      r != null && wakesOn(r, day) ? min(wakeMinutesFor(r, day), from) : null,
    );
  }

  /// The first meal due in [from] up to [to], or null. A snack can wait, so it isn't one.
  Meal? due({required int from, required int to}) {
    // Without a gap there is no next meal to look for.
    if (gap <= 0) return null;
    final at = [...logged];
    var next = max(at.isEmpty ? _firstMeal(from) : at.last + gap, now ?? 0);
    while (next < to && next < goingToBedFromMinutes) {
      at.add(next);
      final name = namesAt(at).last;
      if (next >= from && _meals.contains(name)) return Meal(name.label, next);
      next += gap;
    }
    return null;
  }

  /// The same at [minute] of the same day.
  DayMeals at(int minute) => DayMeals(
    day: day,
    logged: logged,
    gap: gap,
    now: minute,
    routines: routines,
  );

  /// The same for another day, with nothing logged yet.
  DayMeals on(String other) =>
      other == day ? this : DayMeals(day: other, gap: gap, routines: routines);
}

/// The meal a running list has to do with at [now], or null when there is nothing to ask: a usual
/// commitment, one with no time, or food already eaten, packed or logged since it started.
Meal? mealOn(ReadyRun run, DayMeals meals, int now, String zone) {
  if (run.done || !run.countdown || !run.oneTime && run.aim == null) {
    return null;
  }
  final steps = run.tasks.where((t) => isFoodStep(t.id)).toList();
  if (steps.any((t) => t.status == ReadyStatus.done || t.loggedAt != null)) {
    return null;
  }
  int minutes(int at) {
    final here = localParts(at, zone);
    final day = toDayKey(here.year, here.month, here.day);
    return here.hour * 60 +
        here.minute +
        (day.compareTo(meals.day) > 0 ? minutesPerDay : 0);
  }

  final startedAt = run.startedAt;
  if (startedAt != null &&
      meals.logged.isNotEmpty &&
      meals.logged.last >= minutes(startedAt)) {
    return null;
  }
  final time = minutes(now);
  final due = meals.due(from: time, to: minutes(run.endAt ?? run.startAt));
  // A step chosen for it stays changeable, whatever the clock says by now.
  final step = steps.where((t) => t.open).firstOrNull;
  return due ??
      switch (step) {
        null => null,
        ReadyTask(id: eatStepId, :final name) => Meal(
          capitalised(name.replaceFirst(RegExp('^Eat '), '')),
          time,
        ),
        _ => Meal('Food', time),
      };
}

/// How [run] has it now.
EatWay wayOf(ReadyRun run) {
  final open = {for (final t in run.openTasks) t.id};
  return open.contains(eatStepId)
      ? EatWay.before
      : open.contains(packStepId)
      ? EatWay.bring
      : EatWay.later;
}

/// The minutes of the food steps still to do on [run].
FoodTimes timesOf(ReadyRun run) => FoodTimes.of([
  for (final t in run.openTasks) (id: t.id, minutes: t.minutes),
]);

/// "Before I go, ~20 min", "Bringing it with me, ~5 min", "Not decided yet"
String wayLine(ReadyRun run) => switch (wayOf(run)) {
  EatWay.before => 'Before I go, ~${timesOf(run).eat} min',
  EatWay.bring => 'Bringing it with me, ~${timesOf(run).pack} min',
  EatWay.later => 'Not decided yet',
};
