// What Add's review and "saved" screen say (pure; the web's AddPage.tsx "What the review shows").
//
// - The new log is named among the day's logs from its time, unless it joins the last entry.
// - Within an hour after the last entry's first photo, new photos are offered as part of it
//   (ADR 0011); joining is the default, and "Make it separate" undoes it. A log with no photo is
//   never offered (it would add nothing).
// - The saved screen says when the next eating window is, counted from the new log, or from the
//   joined entry's start.

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/types.dart';
import '../data/models.dart';
import 'format.dart';

class AddReview {
  const AddReview({
    required this.name,
    required this.last,
    required this.offer,
    required this.joined,
  });

  /// The new log's name, or the joined entry's.
  final EntryName name;

  /// The day's last entry, if any.
  final DayEntryView? last;

  /// The new photos may join [last].
  final bool offer;

  /// They do join it right now.
  final bool joined;
}

/// [day] is the day's entries as shown (server's plus this phone's), or null while unknown.
AddReview reviewFor({
  required DayView? day,
  required int startedAt,
  required bool hasPhotos,
  required bool joinChoice,
  required String zone,
  required int cutoffMinutes,
}) {
  final sameDay =
      day != null && day.day == dayFor(startedAt, zone, cutoffMinutes);
  final entries = sameDay ? day.entries : const <DayEntryView>[];
  final last = entries.lastOrNull;
  final offer =
      hasPhotos &&
      last != null &&
      offersJoinLastEntry(
        (startedAt: last.startedAt, day: last.day),
        startedAt,
        zone,
        cutoffMinutes,
      );
  final joined = offer && joinChoice;
  final name = joined
      ? last.name
      : nameEntries([
          ...entries,
          _NewEntry(startedAt, zone),
        ], cutoffMinutes).last;
  return AddReview(name: name, last: last, offer: offer, joined: joined);
}

/// The "saved" screen's two lines.
({String title, String next}) savedWords(
  AddReview review, {
  required int startedAt,
  required String zone,
  NudgeTiming? timing,
}) {
  final last = review.last;
  final from = review.joined && last != null ? last.startedAt : startedAt;
  final window = nextWindowAfter(from, timing);
  final opens = clockTime(window.opensAt, zone);
  final closes = clockTime(window.closesAt, zone);
  if (review.joined && last != null) {
    return (
      title: 'Added to ${last.name.label.toLowerCase()}',
      next:
          'Your next window still counts from ${clockTime(from, zone)}: around $opens to $closes.',
    );
  }
  return (
    title: '${review.name.label} saved',
    next:
        'Next: something around $opens to $closes ${period(window.closesAt, zone)}.',
  );
}

/// The log being made, for naming it among the day's others (sorts after any same-time entry).
class _NewEntry implements TimedEntry {
  const _NewEntry(this.startedAt, this.tz);

  @override
  String get id => '\u{10FFFF}';
  @override
  final int startedAt;
  @override
  final String tz;
}
