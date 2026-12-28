// Skipping the next one of something weekly (ADR 0049): the wake alarm or a commitment is off on
// one date, and the week after it is back by itself. My rhythm offers it for the day it shows. Pure,
// so every rule is unit-tested without widgets.

import '../core/local_time.dart' show addDays;
import '../core/routines.dart';
import 'commitment_setup.dart' show DayAndMinute;
import 'format.dart' show dayLabel, inLine, monthDay, shortDayLabel;

/// The date a skip is about, whether it is skipped, and the date it is on again after that.
typedef SkipNext = ({String day, bool skipped, String back});

/// The next wake alarm from the day [shown] on; null when there is none that weekday, or when
/// something set just once has its own wake time then (ADR 0043).
SkipNext? nextWake(Routines r, String shown, DayAndMinute now) {
  final weekday = isoWeekday(shown);
  if (!r.wake.on || !appliesOn(r.wake.days, weekday)) return null;
  final next = _next(
    r.wake.offDays,
    shown,
    now,
    ringsAt: wakeMinutesOn(r.wake, weekday),
  );
  return onceWakeMinutes(r, next.day) == null ? next : null;
}

/// The next [c] from the day [shown] on; null when it isn't on that weekday, or when something set
/// just once has it off already.
SkipNext? nextCommitment(
  Routines r,
  Commitment c,
  String shown,
  DayAndMinute now,
) {
  if (!c.on || !appliesOn(c.days, isoWeekday(shown))) return null;
  final next = _next(c.offDays, shown, now, ringsAt: ringMinutes(c));
  return !next.skipped && skippedOn(r, c, next.day) ? null : next;
}

/// Today's is no longer the next one once it has rung, unless it was skipped.
SkipNext _next(
  List<String> offDays,
  String shown,
  DayAndMinute now, {
  required int ringsAt,
}) {
  final rang =
      shown == now.day && ringsAt <= now.minutes && !offDays.contains(shown);
  final day = rang ? addDays(shown, 7) : shown;
  var back = addDays(day, 7);
  while (offDays.contains(back)) {
    back = addDays(back, 7);
  }
  return (day: day, skipped: offDays.contains(day), back: back);
}

/// [r] with the wake alarm skipped on [next]'s day, or back on it if it was skipped.
Routines? toggleWakeSkip(Routines r, SkipNext next, String today) => _checked(
  r.copyWith(
    wake: r.wake.copyWith(offDays: _toggled(r.wake.offDays, next, today)),
  ),
);

/// [r] with commitment [id] skipped on [next]'s day, or back on it if it was skipped.
Routines? toggleCommitmentSkip(
  Routines r,
  String id,
  SkipNext next,
  String today,
) => _checked(
  r.copyWith(
    commitments: [
      for (final c in r.commitments)
        c.id == id ? c.copyWith(offDays: _toggled(c.offDays, next, today)) : c,
    ],
  ),
);

/// Days gone by are dropped: what happened on them is in their runs.
List<String> _toggled(List<String> offDays, SkipNext next, String today) => [
  for (final day in offDays)
    if (day != next.day && day.compareTo(today) >= 0) day,
  if (!next.skipped) next.day,
];

Routines? _checked(Routines r) => validRoutines(r) ? r : null;

/// The words of the sheet that skips [name] or brings it back.
typedef SkipWords = ({
  /// "Tuesday, Dec 29"
  String when,

  /// "No alarm and no getting ready, that day only. It’s back by itself on Tuesday, Jan 5."
  String text,

  /// "Skip Tue, Dec 29"
  String action,

  /// "Gym skipped on Dec 29", for the Undo bar.
  String said,
});

/// [c] is the commitment, or null for the wake alarm. What else rings that morning is named, since
/// each is skipped on its own.
SkipWords skipWords(Routines r, Commitment? c, SkipNext next) {
  final back = dayLabel(next.back);
  final name = c?.name ?? 'Wake up';
  final others = [
    if (c != null && wakesOn(r, next.day) && rings(r, r.wake.style)) 'wake',
    if (c == null)
      for (final x in commitmentsOn(r, next.day))
        if (rings(r, x.style)) inLine(x.name),
  ];
  final what = c == null
      ? 'No wake alarm'
      : c.tasks.isEmpty
      ? 'No alarm'
      : 'No alarm and no getting ready';
  final still = switch (others) {
    [] => '',
    [final one] => ' Your $one alarm still rings.',
    _ => ' Your ${others.join(' and ')} alarms still ring.',
  };
  return (
    when: dayLabel(next.day),
    text: next.skipped
        ? 'Skipped. It’s back by itself on $back.'
        : '$what, that day only. It’s back by itself on $back.$still',
    action: skipAction(next),
    said: next.skipped
        ? '$name is back on ${monthDay(next.day)}'
        : '$name skipped on ${monthDay(next.day)}',
  );
}

/// "Skip Tue, Dec 29", "Bring back Tue, Dec 29"
String skipAction(SkipNext next) =>
    '${next.skipped ? 'Bring back' : 'Skip'} ${shortDayLabel(next.day)}';

/// What a stop on the day [shown] says once skipped: "Skipped. Back Tue, Jan 5", or on today's,
/// already over, "Next one skipped, Jan 4". Null when it isn't.
String? skipLine(SkipNext? next, String shown) => switch (next) {
  (:final day, skipped: true, :final back) =>
    day == shown
        ? 'Skipped. Back ${shortDayLabel(back)}'
        : 'Next one skipped, ${monthDay(day)}',
  _ => null,
};
