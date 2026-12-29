// The times a sheet's − and + go through (ADR 0042), in minutes after midnight: later today in
// quarters of an hour, and earlier today or for a list already running in steps of five minutes. Pure.

class TimeSteps {
  /// From now back to midnight.
  const TimeSteps.past({required int now}) : first = 0, last = now, step = 5;

  /// Another time for a list that is running (ADR 0046): from the next minute to the end of the day.
  const TimeSteps.soon({required int now})
    : first = now + 1,
      last = 23 * 60 + 55,
      step = 5;

  /// From the first start an alarm can still ring for, [lead] minutes before it, to the end of the
  /// day.
  const TimeSteps.later({required int now, required int lead})
    : first = now + lead + 1,
      last = 23 * 60 + 55,
      step = 15;

  /// Any time of a day from [first] on, in steps of five minutes (ADR 0050).
  const TimeSteps.onDay({required this.first}) : last = 23 * 60 + 55, step = 5;

  final int first;
  final int last;
  final int step;

  /// Whether there is any time left to pick.
  bool get any => first <= last;

  int fit(int minutes) => minutes.clamp(first, any ? last : first);

  /// Where the picker opens: the time [set] before, now, or a while from now on the half hour.
  int start([int? set]) =>
      fit(set ?? (step == 5 ? last : ((first + 30) / 30).ceil() * 30));

  int earlier(int from) => fit((from - 1) ~/ step * step);

  int later(int from) => fit((from ~/ step + 1) * step);
}
