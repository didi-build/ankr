// Changing just the next one of something weekly: the wake alarm or a commitment is skipped (ADR
// 0049) or at another time (ADR 0050) on one date, and the week after is as usual by itself. My
// rhythm offers it for the day it shows. Pure, so every rule is unit-tested without widgets.

import '../core/local_time.dart' show addDays;
import '../core/routines.dart';
import 'commitment_setup.dart' show DayAndMinute;
import 'format.dart';
import 'rhythm.dart' show minuteClock;
import 'time_steps.dart';

/// The date a change is about, and how it is that day.
typedef NextOne = ({
  String day,
  bool skipped,

  /// When it starts that day (the wake alarm: rings), and when it usually does.
  int minutes,
  int usual,

  /// The next date it is on after that.
  String back,
});

/// The next wake alarm from the day [shown] on; null when there is none that weekday, or when
/// something set just once has its own wake time then (ADR 0043).
NextOne? nextWake(Routines r, String shown, DayAndMinute now) {
  final wake = r.wake;
  final weekday = isoWeekday(shown);
  if (!wake.on || !appliesOn(wake.days, weekday)) return null;
  final usual = wakeMinutesOn(wake, weekday);
  final day = _nextDay(
    wake.offDays,
    shown,
    now,
    ringsAt: wake.dayTimes[shown] ?? usual,
  );
  if (onceWakeMinutes(r, day) != null) return null;
  return _on(day, wake.offDays, wake.dayTimes, usual);
}

/// The next [c] from the day [shown] on; null when it isn't on that weekday, or when something set
/// just once has it off already.
NextOne? nextCommitment(
  Routines r,
  Commitment c,
  String shown,
  DayAndMinute now,
) {
  if (!c.on || !appliesOn(c.days, isoWeekday(shown))) return null;
  final day = _nextDay(
    c.offDays,
    shown,
    now,
    ringsAt: ringMinutes(onDay(c, shown)),
  );
  final next = _on(day, c.offDays, c.dayTimes, c.startMinutes);
  return !next.skipped && skippedOn(r, c, day) ? null : next;
}

/// Today's is no longer the next one once it has rung, unless it was skipped.
String _nextDay(
  List<String> offDays,
  String shown,
  DayAndMinute now, {
  required int ringsAt,
}) => shown == now.day && ringsAt <= now.minutes && !offDays.contains(shown)
    ? addDays(shown, 7)
    : shown;

NextOne _on(
  String day,
  List<String> offDays,
  Map<String, int> dayTimes,
  int usual,
) {
  var back = addDays(day, 7);
  while (offDays.contains(back)) {
    back = addDays(back, 7);
  }
  return (
    day: day,
    skipped: offDays.contains(day),
    minutes: dayTimes[day] ?? usual,
    usual: usual,
    back: back,
  );
}

extension NextOneChange on NextOne {
  /// On, but not at its usual time.
  bool get moved => !skipped && minutes != usual;
}

/// What to do with the next one.
sealed class OneDay {
  const OneDay();
}

final class SkipIt extends OneDay {
  const SkipIt();
}

/// At [minutes] after midnight that day.
final class MoveIt extends OneDay {
  const MoveIt(this.minutes);

  final int minutes;
}

final class AsUsual extends OneDay {
  const AsUsual();
}

/// [r] with the wake alarm changed on [next]'s day only.
Routines? changeWake(Routines r, NextOne next, OneDay change, String today) {
  final (:offDays, :dayTimes) = _changed(
    r.wake.offDays,
    r.wake.dayTimes,
    next,
    change,
    today,
  );
  return _checked(
    r.copyWith(
      wake: r.wake.copyWith(offDays: offDays, dayTimes: dayTimes),
    ),
  );
}

/// [r] with commitment [id] changed on [next]'s day only.
Routines? changeCommitment(
  Routines r,
  String id,
  NextOne next,
  OneDay change,
  String today,
) {
  Commitment changed(Commitment c) {
    final (:offDays, :dayTimes) = _changed(
      c.offDays,
      c.dayTimes,
      next,
      change,
      today,
    );
    return c.copyWith(offDays: offDays, dayTimes: dayTimes);
  }

  return _checked(
    r.copyWith(
      commitments: [for (final c in r.commitments) c.id == id ? changed(c) : c],
    ),
  );
}

/// A date has one change at most. Days gone by are dropped: what happened on them is in their runs.
({List<String> offDays, Map<String, int> dayTimes}) _changed(
  List<String> offDays,
  Map<String, int> dayTimes,
  NextOne next,
  OneDay change,
  String today,
) {
  bool stays(String day) => day != next.day && day.compareTo(today) >= 0;
  return (
    offDays: [...offDays.where(stays), if (change is SkipIt) next.day],
    dayTimes: {
      for (final MapEntry(:key, :value) in dayTimes.entries)
        if (stays(key)) key: value,
      if (change case MoveIt(:final minutes) when minutes != next.usual)
        next.day: minutes,
    },
  );
}

Routines? _checked(Routines r) => validRoutines(r) ? r : null;

/// The sheet that changes the next one, in words and times.
class NextOneSheet {
  const NextOneSheet(this._r, this._c, this.next, this._now);

  final Routines _r;

  /// The commitment, or null for the wake alarm.
  final Commitment? _c;
  final NextOne next;
  final DayAndMinute _now;

  String get name => _c?.name ?? 'Wake up';

  /// "Tuesday, Dec 29"
  String get when => dayLabel(next.day);

  /// How long before its time it rings.
  int get _lead => switch (_c) {
    null => 0,
    final c => c.startMinutes - ringMinutes(c),
  };

  /// The times it can be at: with its alarm on that day and, today, still to ring.
  TimeSteps get times => TimeSteps.onDay(
    first: next.day == _now.day ? _now.minutes + _lead + 1 : _lead,
  );

  /// "No alarm and no getting ready"
  String get skipLine => switch (_c) {
    null => 'No wake alarm that day',
    Commitment(tasks: []) => 'No alarm that day',
    _ => 'No alarm and no getting ready that day',
  };

  /// "Usually 8:20 am"
  String get usualLine => 'Usually ${minuteClock(next.usual)}';

  /// "As usual again on Tuesday, Jan 5. Your wake alarm stays as it is.": each is changed on its own.
  String get foot {
    final back = 'As usual again on ${dayLabel(next.back)}.';
    final others = [
      if (_wakeAt != null) 'wake',
      if (_c == null)
        for (final x in commitmentsOn(_r, next.day))
          if (rings(_r, x.style)) inLine(x.name),
    ];
    return switch (others) {
      [] => back,
      [final one] => '$back Your $one alarm stays as it is.',
      _ => '$back Your ${others.join(' and ')} alarms stay as they are.',
    };
  }

  /// When the wake alarm rings that day; null for the wake alarm itself, or without one.
  int? get _wakeAt =>
      _c != null && wakesOn(_r, next.day) && rings(_r, _r.wake.style)
      ? wakeMinutesFor(_r, next.day)
      : null;

  /// What picking [minutes] does: when the alarm rings, and if that is the wrong side of the other.
  String moveLine(int minutes) {
    String clock(int minutes) => minuteAsClock(minutes).time;
    final c = _c;
    if (c == null) {
      final first = commitmentsOn(
        _r,
        next.day,
      ).where((x) => rings(_r, x.style)).firstOrNull;
      return first != null && ringMinutes(first) < minutes
          ? 'After your ${inLine(first.name)} alarm at ${clock(ringMinutes(first))}'
          : 'Your wake alarm, just that day';
    }
    final ring = minutes - _lead;
    final at = rings(_r, c.style)
        ? 'Alarm rings at ${clock(ring)}'
        : 'Get ready from ${clock(ring)}';
    return switch (_wakeAt) {
      final wake? when ring < wake =>
        '$at, before your wake alarm at ${clock(wake)}',
      _ => at,
    };
  }

  /// "Set for Tue, Dec 29"
  String get moveAction => 'Set for ${shortDayLabel(next.day)}';

  /// "Gym skipped on Dec 29", for the Undo bar.
  String said(OneDay change) {
    final on = 'on ${monthDay(next.day)}';
    return switch (change) {
      SkipIt() => '$name skipped $on',
      MoveIt(:final minutes) when minutes != next.usual =>
        '$name at ${minuteAsClock(minutes).time} $on',
      _ => '$name as usual $on',
    };
  }
}

/// The button on the stop's own page: "Skip or change Tue, Dec 29", and once it is, "Change Tue,
/// Dec 29".
String nextOneAction(NextOne next) =>
    '${next.skipped || next.moved ? 'Change' : 'Skip or change'} '
    '${shortDayLabel(next.day)}';

/// What a stop on the day [shown] says once its next one is changed: "Skipped. Back Tue, Jan 5",
/// "Usually 8:20", or on today's, already over, "Next one skipped, Jan 4". Null
/// when it is as usual.
String? nextOneLine(NextOne? next, String shown) {
  if (next == null || !(next.skipped || next.moved)) return null;
  String clock(int minutes) => minuteAsClock(minutes).time;
  if (next.day == shown) {
    return next.skipped
        ? 'Skipped. Back ${shortDayLabel(next.back)}'
        : 'Usually ${clock(next.usual)}';
  }
  return next.skipped
      ? 'Next one skipped, ${monthDay(next.day)}'
      : 'Next one at ${clock(next.minutes)}, ${monthDay(next.day)}';
}
