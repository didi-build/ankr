// Seam: what Add's review and saved screen say (pure, lib/view/add.dart). The join window and the
// names come from lib/core (checked against src/core by test/core_cases_test.dart); this checks
// how Add uses them.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/entry_rules.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/add.dart';
import 'package:flutter_test/flutter_test.dart';

const zone = 'America/Toronto';
const monday = '2026-12-14';

int at(String local) =>
    DateTime.parse('${local}Z').millisecondsSinceEpoch + 5 * hourMs;

final day = DayView.fromJson({
  'day': monday,
  'closed': null,
  'entries': [
    {
      'id': 'e1',
      'startedAt': at('2026-12-14T12:10'),
      'tz': zone,
      'day': monday,
      'note': null,
      'createdAt': at('2026-12-14T12:10'),
      'name': 'Lunch',
      'gapMs': null,
      'duringTheNight': false,
      'photos': <Object>[],
    },
  ],
});

AddReview review(String time, {bool hasPhotos = true, bool join = true}) =>
    reviewFor(
      day: day,
      startedAt: at(time),
      hasPhotos: hasPhotos,
      joinChoice: join,
      zone: zone,
      cutoffMinutes: 300,
    );

void main() {
  initTimeZones();

  test('within the hour, photos join the last entry by default', () {
    final r = review('2026-12-14T12:40');
    expect((r.offer, r.joined, r.name), (true, true, EntryName.lunch));
  });

  test('made separate, it is named by its own time', () {
    final r = review('2026-12-14T12:40', join: false);
    expect((r.offer, r.joined), (true, false));
    expect(r.name, isNot(EntryName.lunch));
  });

  test('a log with no photo is never offered as part of the last one', () {
    final r = review('2026-12-14T12:40', hasPhotos: false);
    expect((r.offer, r.joined), (false, false));
  });

  test('past the hour, nothing is offered', () {
    expect(review('2026-12-14T13:20').offer, isFalse);
  });

  test('with the day unknown, it is named alone', () {
    final r = reviewFor(
      day: null,
      startedAt: at('2026-12-14T09:00'),
      hasPhotos: true,
      joinChoice: true,
      zone: zone,
      cutoffMinutes: 300,
    );
    expect((r.offer, r.name), (false, EntryName.breakfast));
  });

  test('the saved words count the next window from the right time', () {
    expect(
      savedWords(
        review('2026-12-14T15:15'),
        startedAt: at('2026-12-14T15:15'),
        zone: zone,
      ),
      (
        title: 'Afternoon snack saved',
        next: 'Next: something around 6:15 to 7:15 pm.',
      ),
    );
    expect(
      savedWords(
        review('2026-12-14T12:40'),
        startedAt: at('2026-12-14T12:40'),
        zone: zone,
      ),
      (
        title: 'Added to lunch',
        next: 'Your next window still counts from 12:10: around 3:10 to 4:10.',
      ),
    );
  });
}
