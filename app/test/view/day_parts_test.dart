// Unit seam: Today in one line of time (lib/view/day_parts.dart).

import 'package:ankr/view/day_parts.dart';
import 'package:ankr/view/routine_day.dart';
import 'package:ankr/view/today.dart';
import 'package:flutter_test/flutter_test.dart';

const _min = 60000;

CommitmentRow stop(String name, int minute) =>
    CommitmentRow(time: '', at: minute * _min, id: name, name: name, line: '');

EntryRow meal(String name, int minute) => EntryRow(
  at: minute * _min,
  id: name,
  time: '',
  name: name,
  note: '',
  photos: const [],
);

NextRow next(int minute) =>
    NextRow(at: minute * _min, time: '', name: 'next', note: '', open: false);

GapRow gap(double minutes) => GapRow(minutes: minutes, label: 'gap');

/// Each part as words: "[gym]" for the routine, names and "gap 30 label" for the food.
List<String> shown(List<RoutineRow> routine, List<TimelineRow> food) => [
  for (final part in dayParts(routine, food))
    switch (part) {
      RoutinePart(:final rows) =>
        '[${rows.map((r) => (r as CommitmentRow).name).join(' ')}]',
      FoodPart(:final rows) =>
        rows
            .map(
              (r) => switch (r) {
                EntryRow(:final name) || NextRow(:final name) => name,
                GapRow(:final minutes, :final label) ||
                LiveRow(
                  :final minutes,
                  :final label,
                ) => '${minutes.round()} $label'.trim(),
                MarkRow() => 'mark',
              },
            )
            .join(' '),
    },
];

void main() {
  test('before the first log every stop comes first', () {
    expect(shown([stop('gym', 900), stop('wake', 465)], [next(570)]), [
      '[wake gym]',
      'next',
    ]);
  });

  test('a gym between two meals splits their gap, still to scale', () {
    expect(
      shown(
        [stop('ready', 660), stop('gym', 690)],
        [meal('breakfast', 600), gap(150), meal('lunch', 750)],
      ),
      ['breakfast 60 gap', '[ready gym]', '60 lunch'],
    );
  });

  test('since the last meal: how long is said next to now', () {
    expect(
      shown(
        [stop('gym', 700)],
        [
          meal('lunch', 600),
          const LiveRow(minutes: 150, label: 'so far'),
          next(750),
        ],
      ),
      ['lunch 100', '[gym]', '50 so far next'],
    );
  });

  test('one still to come goes after the next meal, or between', () {
    final food = [
      meal('lunch', 600),
      const LiveRow(minutes: 50, label: 'so far'),
      next(700),
    ];
    expect(shown([stop('gym', 800)], food), ['lunch 50 so far next', '[gym]']);
    expect(shown([stop('gym', 680)], food), [
      'lunch 50 so far',
      '[gym]',
      'next',
    ]);
  });

  test('nothing but food stays one part', () {
    expect(shown(const [], [meal('lunch', 600), next(700)]), ['lunch next']);
  });
}
