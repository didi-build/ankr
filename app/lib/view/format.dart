// How times, durations and days read on the screens, in the voice of design/BRIEF.md: "12:10",
// "2h 30m", "48 min", "Monday, Dec 14". The Dart twin of src/app/view/format.ts. Pure; every
// time is read in an explicit time zone.

import '../core/local_time.dart';

/// "12:10", "9:40": a 12-hour clock without am/pm, as the timeline shows it.
String clockTime(int utcMs, String zone) {
  final parts = localParts(utcMs, zone);
  return _clock(parts.hour, parts.minute);
}

String _clock(int hour, int minute) =>
    '${hour % 12 == 0 ? 12 : hour % 12}:${minute.toString().padLeft(2, '0')}';

/// "am" or "pm" for a time.
String period(int utcMs, String zone) =>
    localParts(utcMs, zone).hour < 12 ? 'am' : 'pm';

/// "12:10 pm"
String clockWithPeriod(int utcMs, String zone) =>
    '${clockTime(utcMs, zone)} ${period(utcMs, zone)}';

/// A minute of the (extended) day as a clock: 540 is 9:00 am, 1500 is 1:00 am.
({String time, String period}) minuteAsClock(int minuteOfDay) {
  final m = (minuteOfDay % minutesPerDay + minutesPerDay) % minutesPerDay;
  final hour = m ~/ 60;
  return (time: _clock(hour, m % 60), period: hour < 12 ? 'am' : 'pm');
}

/// A duration as the timeline writes it: "48 min" under an hour, else "2h 30m", or "4h" on the
/// hour. Rounded down to the minute; never negative.
String duration(int ms) {
  final minutes = ms <= 0 ? 0 : ms ~/ minuteMs;
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

const _weekdays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The weekday of a day key, from 0 (Sunday).
int weekdayOf(DayKey day) {
  final d = parseDayKey(day);
  return DateTime.utc(d.year, d.month, d.day).weekday % 7;
}

/// "Monday"
String weekdayName(DayKey day) => _weekdays[weekdayOf(day)];

/// "Mon"
String shortWeekday(DayKey day) => weekdayName(day).substring(0, 3);

/// "Monday, Dec 14"
String dayLabel(DayKey day) {
  final d = parseDayKey(day);
  return '${weekdayName(day)}, ${_months[d.month - 1]} ${d.day}';
}

/// "Mon, Dec 14"
String shortDayLabel(DayKey day) {
  final d = parseDayKey(day);
  return '${shortWeekday(day)}, ${_months[d.month - 1]} ${d.day}';
}

/// "Dec 14"
String monthDay(DayKey day) {
  final d = parseDayKey(day);
  return '${_months[d.month - 1]} ${d.day}';
}

/// "gym" for "Gym": the name as it reads in the middle of a line (WakeText.inLine).
String inLine(String name) {
  if (name.length > 1 &&
      name[1].toUpperCase() == name[1] &&
      name[1] != name[1].toLowerCase()) {
    return name;
  }
  return name.isEmpty ? name : name[0].toLowerCase() + name.substring(1);
}
