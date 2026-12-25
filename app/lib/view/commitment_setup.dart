// "Be somewhere on time" (ADR 0043): one page that sets up something just once, or every week. The
// plan is worked backwards from when to be there: a few minutes early, the trip, then the steps to
// get ready, and the alarm before all of it. For one day it also says how that sits with the day's
// gym and wake alarm, and can change them for that day only.
//
// Pure: the draft, what each tap makes of it, and the words. The page is
// lib/screens/commitment_setup.dart.

import 'dart:math';

import '../core/local_time.dart';
import '../core/routines.dart';
import 'format.dart';
import 'rhythm.dart' show minuteClock;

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
    required this.tasks,
    required this.uses,
    required this.skips,
    required this.wakeEarlier,
    required this.style,
    required this.vibrate,
  });

  /// A new one on [day], with the routine "Getting ready" if there is one.
  factory SetupDraft.fresh(
    Routines r, {
    required String id,
    required String day,
    required DayAndMinute now,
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
      tasks: const [],
      uses: const [],
      skips: const {},
      wakeEarlier: false,
      style: AlertStyle.alarm,
      vibrate: true,
    );
    final ready = draft.withReady(r, true, now) ?? draft;
    return ready._with(
      startMinutes: max(ready.startMinutes, ready.earliest(now)),
    );
  }

  /// [c], set just once, to change it.
  factory SetupDraft.of(Commitment c) => SetupDraft._(
    id: c.id,
    isNew: false,
    name: c.name,
    weekly: false,
    day: c.date!,
    startMinutes: c.startMinutes,
    tripMinutes: c.tripMinutes,
    bufferMinutes: c.bufferMinutes,
    tasks: c.tasks,
    uses: c.uses,
    skips: {...c.skips},
    wakeEarlier: c.wakeMinutes != null,
    style: c.style,
    vibrate: c.vibrate,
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
  final List<RoutineTask> tasks;
  final List<RoutineUse> uses;

  /// The usual commitments that are off on [day] for this.
  final Set<String> skips;

  /// Wake up earlier on [day] for this.
  final bool wakeEarlier;
  final AlertStyle style;
  final bool vibrate;

  SetupDraft _with({
    String? name,
    bool? weekly,
    String? day,
    int? startMinutes,
    int? tripMinutes,
    int? bufferMinutes,
    List<RoutineTask>? tasks,
    List<RoutineUse>? uses,
    Set<String>? skips,
    bool? wakeEarlier,
  }) => SetupDraft._(
    id: id,
    isNew: isNew,
    name: name ?? this.name,
    weekly: weekly ?? this.weekly,
    day: day ?? this.day,
    startMinutes: startMinutes ?? this.startMinutes,
    tripMinutes: tripMinutes ?? this.tripMinutes,
    bufferMinutes: bufferMinutes ?? this.bufferMinutes,
    tasks: tasks ?? this.tasks,
    uses: uses ?? this.uses,
    skips: skips ?? this.skips,
    wakeEarlier: wakeEarlier ?? this.wakeEarlier,
    style: style,
    vibrate: vibrate,
  );

  int get leaveAt => startMinutes - bufferMinutes - tripMinutes;
  int get ringAt => leaveAt - taskMinutes(tasks.map((t) => t.minutes));

  /// The steps of its own, after the routine's.
  List<RoutineTask> get ownSteps => [
    for (final t in tasks)
      if (t.link == null) t,
  ];

  bool get ready => uses.any((u) => u.routineId == starterId);

  /// The earliest start: its alarm rings the same day, and today there is still time to get there.
  int earliest(DayAndMinute now) => max(
    _quarter,
    max(
      _roundUp(startMinutes - ringAt),
      _isToday(now) ? _roundUp(now.minutes + tripMinutes + bufferMinutes) : 0,
    ),
  );

  /// This draft if its alarm rings that same day and there is time to get there, else null.
  SetupDraft? _fits(DayAndMinute now) =>
      ringAt >= 0 && (!_isToday(now) || leaveAt >= now.minutes) ? this : null;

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
        tasks: ownSteps,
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
    final synced = syncShared(r.copyWith(commitments: [used._plain()]));
    return used._with(tasks: synced.commitments.single.tasks)._fits(now);
  }

  SetupDraft? addStep(String id, String name, DayAndMinute now) {
    final text = _sentence(name);
    if (text.isEmpty || tasks.length >= maxTasks) return null;
    return _with(
      tasks: [
        ...tasks,
        RoutineTask(id: id, name: text, minutes: 5),
      ],
    )._fits(now);
  }

  SetupDraft? stepBy(String taskId, int delta, DayAndMinute now) => _with(
    tasks: [
      for (final t in tasks)
        t.id == taskId
            ? t.copyWith(
                minutes: (t.minutes + delta).clamp(5, taskMinutesRange.$2),
              )
            : t,
    ],
  )._fits(now);

  SetupDraft withoutStep(String taskId) => _with(
    tasks: [
      for (final t in tasks)
        if (t.id != taskId) t,
    ],
  );

  SetupDraft skipping(String id, bool off) =>
      _with(skips: off ? {...skips, id} : skips.difference({id}));

  SetupDraft wakingEarlier(bool on) => _with(wakeEarlier: on);

  // --- Saving -------------------------------------------------------------------------------------

  Commitment _plain({List<String> skips = const [], int? wakeMinutes}) =>
      Commitment(
        id: id,
        name: _sentence(name).isEmpty ? unnamed : _sentence(name),
        startMinutes: startMinutes,
        endMinutes: min(startMinutes + 60, _dayEnd),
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

/// "today", "Friday" within the week, "Dec 31" after.
String _dayWord(String day, String today) => day == today
    ? 'today'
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

  /// "Alarm rings Friday", and "2:05 pm".
  ({String when, String time}) ringLine(DayAndMinute now) =>
      _isToday(now) && ringAt <= now.minutes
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
