// Unit seam: the Dart port of the day and gap rules (lib/core) gives the same answers as the
// server's rules in src/core, case for case. The cases are made from src/core by
// scripts/core-cases.ts (ADR 0029, decision 6); this test only reads them.

import 'dart:convert';
import 'dart:io';

import 'package:ankr/core/day_rules.dart';
import 'package:ankr/core/entry_rules.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/types.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Json = Map<String, dynamic>;

class _Entry implements TimedEntry {
  _Entry(Json json)
    : id = json['id'] as String,
      startedAt = json['startedAt'] as int,
      tz = json['tz'] as String;

  @override
  final String id;
  @override
  final int startedAt;
  @override
  final String tz;
}

ClosedDay? _closed(Object? json) {
  if (json == null) return null;
  final c = json as Json;
  return ClosedDay(
    userId: c['userId'] as String,
    day: c['day'] as String,
    closedAt: c['closedAt'] as int,
    closedBy: ClosedBy.values.byName(c['closedBy'] as String),
  );
}

Json? _closedJson(ClosedDay? c) => c == null
    ? null
    : {
        'userId': c.userId,
        'day': c.day,
        'closedAt': c.closedAt,
        'closedBy': c.closedBy.name,
      };

LocalParts _local(Json j) => LocalParts(
  year: j['year'] as int,
  month: j['month'] as int,
  day: j['day'] as int,
  hour: j['hour'] as int,
  minute: j['minute'] as int,
);

Json _localJson(LocalParts p) => {
  'year': p.year,
  'month': p.month,
  'day': p.day,
  'hour': p.hour,
  'minute': p.minute,
};

List<_Entry> _entries(Object? json) =>
    (json as List<dynamic>).map((e) => _Entry(e as Json)).toList();

Json? _windowJson(EatingWindow? w) =>
    w == null ? null : {'opensAt': w.opensAt, 'closesAt': w.closesAt};

Json _countdownJson(Countdown c) => switch (c) {
  BeforeWindow(:final msUntilOpen) => {
    'phase': 'before',
    'msUntilOpen': msUntilOpen,
  },
  InWindow(:final msUntilClose) => {
    'phase': 'open',
    'msUntilClose': msUntilClose,
  },
  AfterWindow(:final msSinceClose) => {
    'phase': 'after',
    'msSinceClose': msSinceClose,
  },
};

void main() {
  initTimeZones();
  final cases = jsonDecode(
    File('../test/fixtures/core-cases.json').readAsStringSync(),
  ) as Json;

  /// Runs every case in a group, comparing [answer]'s result with the case's `out`.
  void group_(String area, String name, Object? Function(Json c) answer) {
    final list = (cases[area] as Json)[name] as List<dynamic>;
    test('$area.$name (${list.length} cases)', () {
      expect(list, isNotEmpty);
      for (final c in list.cast<Json>()) {
        expect(answer(c), c['out'], reason: jsonEncode(c));
      }
    });
  }

  group_(
    'localTime',
    'localParts',
    (c) => _localJson(localParts(c['utcMs'] as int, c['tz'] as String)),
  );
  group_(
    'localTime',
    'localMinuteOfDay',
    (c) => localMinuteOfDay(c['utcMs'] as int, c['tz'] as String),
  );
  group_(
    'localTime',
    'zonedTimeToUtc',
    (c) => zonedTimeToUtc(_local(c['local'] as Json), c['tz'] as String),
  );
  group_(
    'localTime',
    'addDays',
    (c) => addDays(c['key'] as String, c['days'] as int),
  );

  group_(
    'dayRules',
    'dayFor',
    (c) => dayFor(c['utcMs'] as int, c['tz'] as String, c['cutoff'] as int),
  );
  group_(
    'dayRules',
    'minutesIntoDay',
    (c) => minutesIntoDay(
      c['utcMs'] as int,
      c['tz'] as String,
      c['cutoff'] as int,
    ),
  );
  group_(
    'dayRules',
    'autoCloseAt',
    (c) => autoCloseAt(c['day'] as String, c['tz'] as String),
  );
  group_(
    'dayRules',
    'canGoToBed',
    (c) => canGoToBed(
      c['day'] as String,
      _closed(c['closed']),
      c['tz'] as String,
      c['cutoff'] as int,
      FixedClock(c['now'] as int),
    ),
  );
  group_(
    'dayRules',
    'autoCloseIfDue',
    (c) => _closedJson(
      autoCloseIfDue(
        'u',
        c['day'] as String,
        _closed(c['closed']),
        c['tz'] as String,
        FixedClock(c['now'] as int),
      ),
    ),
  );
  group_(
    'dayRules',
    'isDuringTheNight',
    (c) => isDuringTheNight(c['startedAt'] as int, _closed(c['closed'])),
  );

  group_(
    'entryRules',
    'nameEntries',
    (c) => nameEntries(
      _entries(c['entries']),
      c['cutoff'] as int,
    ).map((n) => n.label).toList(),
  );
  group_(
    'entryRules',
    'gapsBetween',
    (c) => gapsBetween(_entries(c['entries'])),
  );
  group_('entryRules', 'nextWindowForDay', (c) {
    final t = c['timing'] as Json?;
    return _windowJson(
      nextWindowForDay(
        _entries(c['entries']),
        _closed(c['closed']),
        t == null
            ? null
            : NudgeTiming(
                nudgeAfterMs: t['nudgeAfterMs'] as int,
                softReminderMs: t['softReminderMs'] as int,
              ),
      ),
    );
  });
  group_('entryRules', 'countdown', (c) {
    final w = c['window'] as Json;
    return _countdownJson(
      countdown(
        EatingWindow(
          opensAt: w['opensAt'] as int,
          closesAt: w['closesAt'] as int,
        ),
        FixedClock(c['now'] as int),
      ),
    );
  });
  group_('entryRules', 'offersJoinLastEntry', (c) {
    final last = c['last'] as Json;
    return offersJoinLastEntry(
      (startedAt: last['startedAt'] as int, day: last['day'] as String),
      c['takenAt'] as int,
      c['tz'] as String,
      c['cutoff'] as int,
    );
  });
  group_(
    'entryRules',
    'describeDay',
    (c) =>
        describeDay(
              _entries(c['entries']),
              _closed(c['closed']),
              c['cutoff'] as int,
            )
            .map(
              (item) => {
                'id': item.entry.id,
                'name': item.name.label,
                'gapMs': item.gapMs,
                'duringTheNight': item.duringTheNight,
              },
            )
            .toList(),
  );

  test('every case group in the file is checked here', () {
    const checked = {
      'localTime': {
        'localParts',
        'localMinuteOfDay',
        'zonedTimeToUtc',
        'addDays',
      },
      'dayRules': {
        'dayFor',
        'minutesIntoDay',
        'autoCloseAt',
        'canGoToBed',
        'autoCloseIfDue',
        'isDuringTheNight',
      },
      'entryRules': {
        'nameEntries',
        'gapsBetween',
        'nextWindowForDay',
        'countdown',
        'offersJoinLastEntry',
        'describeDay',
      },
    };
    expect(cases.keys.toSet(), checked.keys.toSet());
    for (final area in checked.keys) {
      expect((cases[area] as Json).keys.toSet(), checked[area], reason: area);
    }
  });
}
