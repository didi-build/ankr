// What a day strip shows when one of its items is opened (lib/ui/day_strip.dart): a log's name,
// time, photos and note, or a commitment's tasks in the order they were done and the arrival.
// Both share one row style, so a swipe from food to the gym stays on the same page.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';
import '../view/routine_history.dart';
import 'edit_pill.dart';
import 'photo.dart';

const _padding = EdgeInsets.fromLTRB(10, 4, 10, 4);

const _row = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

/// Its name and time, each task with its done time (or skipped), then the arrival.
class CommitmentDetail extends StatelessWidget {
  const CommitmentDetail({super.key, required this.commitment, this.onEdit});

  final CommitmentDay commitment;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Head(name: commitment.name, time: commitment.time, onEdit: onEdit),
          for (final t in commitment.tasks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.name,
                      style: _row.copyWith(
                        color: t.done
                            ? RhythmColors.ink
                            : RhythmColors.inkMuted,
                        decoration: t.skipped
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  Text(
                    t.done || t.skipped ? t.trailing : 'not done',
                    style: _row.copyWith(color: RhythmColors.inkMuted),
                  ),
                ],
              ),
            ),
          if (commitment.note case final note?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                note,
                style: _row.copyWith(color: RhythmColors.inkMuted),
              ),
            ),
          if (commitment.arrival case final arrival?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                arrival,
                style: _row.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

/// What was opened and when, with Edit at the end.
class _Head extends StatelessWidget {
  const _Head({required this.name, required this.time, this.onEdit});

  final String name;
  final String time;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Padding(
    // The pill brings its own room.
    padding: EdgeInsets.symmetric(vertical: onEdit == null ? 4 : 0),
    child: Row(
      children: [
        Expanded(child: Text(name, style: _row)),
        Text(time, style: _row.copyWith(color: RhythmColors.inkMuted)),
        if (onEdit case final edit?) ...[
          const SizedBox(width: 8),
          EditPill(what: name, color: RhythmColors.surface, onTap: edit),
        ],
      ],
    ),
  );
}

/// A log's name and time, all of its photos at once (a swipe goes to the next log, so none may
/// hide behind one), and its note.
class LogDetail extends StatelessWidget {
  const LogDetail({super.key, required this.log, this.onEdit});

  final DayLog log;
  final VoidCallback? onEdit;

  static const _gap = 8.0;

  /// Shorter when there are more, so the day's line stays in view above them.
  static const _onlyHeight = 240.0;
  static const _wideHeight = 160.0;
  static const _pairHeight = 120.0;

  @override
  Widget build(BuildContext context) {
    final photos = log.opened;
    // One photo, or the odd one out, takes the full width; the rest sit in pairs.
    final wide = photos.length.isOdd ? 1 : 0;
    return Padding(
      padding: _padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Head(name: log.name, time: log.time, onEdit: onEdit),
          const SizedBox(height: 2),
          if (wide == 1)
            _photo(
              photos.first,
              SizedBox(
                height: photos.length == 1 ? _onlyHeight : _wideHeight,
                child: _tile(photos.first, 320),
              ),
            ),
          for (var i = wide; i < photos.length; i += 2)
            Row(
              children: [
                for (final (n, p) in photos.sublist(i, i + 2).indexed) ...[
                  if (n > 0) const SizedBox(width: _gap),
                  Expanded(
                    child: _photo(
                      p,
                      SizedBox(height: _pairHeight, child: _tile(p, 160)),
                    ),
                  ),
                ],
              ],
            ),
          if (log.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(log.note, style: _row.copyWith(height: 1.4)),
            ),
        ],
      ),
    );
  }

  Widget _tile(LogPhoto photo, double width) =>
      PhotoTile(photo: photo.look, radius: 12, decodeWidth: width);

  /// A photo, with its time under it when the log has more than one.
  Widget _photo(LogPhoto photo, Widget tile) => Padding(
    padding: const EdgeInsets.only(bottom: _gap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        if (log.opened.length > 1) ...[
          const SizedBox(height: 4),
          Text(
            photo.label,
            style: _row.copyWith(fontSize: 12, color: RhythmColors.inkMuted),
          ),
        ],
      ],
    ),
  );
}
