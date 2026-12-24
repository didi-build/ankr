// Today in one line of time (ADR 0042): the wake alarm, the commitments and what was done to get
// ready sit among the food where they happened, so a gym in the afternoon comes after lunch. A
// stretch between two meals with something in it is drawn in pieces around it, still to scale.
// Before the day's first log they all come first, above the first meal to come.
//
// Pure: rows in (routine_day.dart, today.dart), parts out.

import 'routine_day.dart';
import 'today.dart';

/// A run of rows drawn together.
sealed class DayPart {
  const DayPart();
}

final class RoutinePart extends DayPart {
  const RoutinePart(this.rows);

  final List<RoutineRow> rows;
}

final class FoodPart extends DayPart {
  const FoodPart(this.rows);

  final List<TimelineRow> rows;
}

List<DayPart> dayParts(List<RoutineRow> routine, List<TimelineRow> food) {
  // In time, and as given at the same moment.
  final waiting = [for (final (i, r) in routine.indexed) (i, r)]
    ..sort((a, b) {
      final byTime = a.$2.at.compareTo(b.$2.at);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  final parts = <DayPart>[];
  void eat(TimelineRow row) => switch (parts.lastOrNull) {
    FoodPart(:final rows) => rows.add(row),
    _ => parts.add(FoodPart([row])),
  };
  List<RoutineRow> until(int at) {
    final due = <RoutineRow>[];
    while (waiting.isNotEmpty && waiting.first.$2.at <= at) {
      due.add(waiting.removeAt(0).$2);
    }
    if (due.isNotEmpty) parts.add(RoutinePart(due));
    return due;
  }

  final logged = food.any((r) => r is EntryRow);
  if (!logged && waiting.isNotEmpty) {
    parts.add(RoutinePart([for (final (_, r) in waiting) r]));
    waiting.clear();
  }
  var last = 0;
  for (final (i, row) in food.indexed) {
    switch (row) {
      case EntryRow(:final at) || NextRow(:final at) || MarkRow(:final at):
        until(at);
        eat(row);
        last = at;
      case GapRow() || LiveRow():
        final live = row is LiveRow;
        final minutes = live ? row.minutes : (row as GapRow).minutes;
        final end = last + (minutes * 60000).round();
        // The next row starts where this one ends.
        final next = live
            ? end
            : switch (food.elementAtOrNull(i + 1)) {
                EntryRow(:final at) || MarkRow(:final at) => at,
                _ => end,
              };
        if (waiting.isEmpty || waiting.first.$2.at > next) {
          eat(row);
          break;
        }
        final from = waiting.first.$2.at;
        TimelineRow piece(int ms, {required bool labelled}) => live
            ? LiveRow(minutes: ms / 60000, label: labelled ? row.label : '')
            : GapRow(
                minutes: ms / 60000,
                label: labelled ? (row as GapRow).label : '',
              );
        // The stretch to now says how long at its end, where now is.
        if (from > last) eat(piece(from - last, labelled: !live));
        final due = until(next);
        final rest = next - due.last.at;
        if (rest > 0 || live) {
          eat(piece(rest < 0 ? 0 : rest, labelled: live || from <= last));
        }
    }
  }
  if (waiting.isNotEmpty) {
    parts.add(RoutinePart([for (final (_, r) in waiting) r]));
  }
  return parts;
}
