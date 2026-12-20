// One day on Looking back › Photos (components/day-strip): each log's dot sits at its true time
// on a 6 am to 2 am line; photos and times alternate above and below the line, each joined to its
// dot by a short stem (lib/view/lanes.dart places them). A commitment (the gym) is a tile among
// them at its arrival time, teal when on time and pale red when late, with its tasks done; a tap
// shows each task and the arrival under the line (ADR 0031).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';
import '../view/lanes.dart';
import '../view/routine_history.dart';
import 'motion.dart';
import 'photo_stack.dart';
import 'press.dart';

class DayStrip extends StatefulWidget {
  const DayStrip({super.key, required this.day, this.onOpenLog});

  final DayStripData day;
  final ValueChanged<String>? onOpenLog;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  /// The commitment whose tasks show, by run id.
  String? _open;

  DayStripData get day => widget.day;

  /// Line position and stem ends, in px from the track's top (DayStrip.css).
  static const _lineY = 72.0;
  static const _stemAboveTop = 56.0;
  static const _stemBelowBottom = 89.0;

  static const _small = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: RhythmColors.inkMuted,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    return RhythmEnter.rise(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              offset: Offset(0, 1),
              blurRadius: 2,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    day.label,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: RhythmColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(day.meta, style: _small),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, box) => _track(box.maxWidth)),
            const SizedBox(height: 6),
            Text(day.gaps, style: _small),
            for (final c in day.commitments) ...[
              const SizedBox(height: 4),
              Text(
                c.caption,
                style: _small.copyWith(
                  fontWeight: FontWeight.w700,
                  color: c.onTime ? RhythmColors.accentText : _late,
                ),
              ),
              if (_open == c.runId) _Tasks(commitment: c),
            ],
          ],
        ),
      ),
    );
  }

  Widget _track(double width) {
    // Logs and commitments in time order, placed together.
    final items = <Object>[...day.logs, ...day.commitments]
      ..sort((a, b) => _hour(a).compareTo(_hour(b)));
    final places = placeLogs([for (final i in items) _hour(i)], width);
    final hasBelow = places.any((p) => p.lane == Lane.below);
    return SizedBox(
      height: hasBelow ? 148 : 82,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 71,
            height: 2,
            child: ColoredBox(color: RhythmColors.line),
          ),
          Positioned.fill(child: CustomPaint(painter: _Stems(places))),
          for (final p in places)
            Positioned(
              left: p.dotX - 5,
              top: 67,
              width: 10,
              height: 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: RhythmColors.ink,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: RhythmColors.surface,
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
              ),
            ),
          for (final (i, item) in items.indexed)
            Positioned(
              left: places[i].itemX - itemWidth / 2,
              top: places[i].lane == Lane.above ? 0 : 91,
              width: itemWidth,
              child: switch (item) {
                final DayLog log => Press(
                  onTap: () => widget.onOpenLog?.call(log.id),
                  label: '${log.name} at ${log.time}',
                  child: _Log(log: log, above: places[i].lane == Lane.above),
                ),
                final CommitmentDay c => Press(
                  onTap: () =>
                      setState(() => _open = _open == c.runId ? null : c.runId),
                  label:
                      '${c.caption}. ${_open == c.runId ? 'Hide' : 'Show'} tasks',
                  child: _Commitment(
                    commitment: c,
                    open: _open == c.runId,
                    above: places[i].lane == Lane.above,
                  ),
                ),
                _ => const SizedBox(),
              },
            ),
        ],
      ),
    );
  }
}

/// Pale red: late.
const _late = Color(0xFFA33B30);
const _lateSoft = Color(0xFFF3DEDB);

double _hour(Object item) => switch (item) {
  final DayLog l => l.hour,
  final CommitmentDay c => c.hour,
  _ => 0,
};

/// A commitment's tile: a flag and "3/5", teal when on time, pale red when not; its time.
class _Commitment extends StatelessWidget {
  const _Commitment({
    required this.commitment,
    required this.open,
    required this.above,
  });

  final CommitmentDay commitment;
  final bool open;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final c = commitment;
    final ink = c.onTime ? RhythmColors.onAccent : _late;
    final tile = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: c.onTime ? RhythmColors.accentSoft : _lateSoft,
        borderRadius: BorderRadius.circular(9),
        border: open ? Border.all(color: ink, width: 2) : null,
      ),
      child: Stack(
        children: [
          Positioned(
            left: 5,
            top: 5,
            child: SizedBox(
              width: 9,
              height: 11,
              child: CustomPaint(painter: _FlagPainter(ink)),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 3,
            child: Text(
              c.count,
              style: TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: ink,
                fontFeatures: RhythmType.tabular,
              ),
            ),
          ),
        ],
      ),
    );
    final time = Text(
      c.time,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 11,
        height: 14 / 11,
        fontWeight: FontWeight.w700,
        color: RhythmColors.ink,
        fontFeatures: RhythmType.tabular,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: above
          ? [tile, const SizedBox(height: 5), time]
          : [time, const SizedBox(height: 5), tile],
    );
  }
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(1, 0.5), Offset(1, size.height - 0.5), paint);
    canvas.drawPath(
      Path()
        ..moveTo(2, 0.5)
        ..lineTo(size.width, 3)
        ..lineTo(2, 6)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_FlagPainter old) => old.color != color;
}

/// Each task with its done time (or skipped), then the arrival.
class _Tasks extends StatelessWidget {
  const _Tasks({required this.commitment});

  final CommitmentDay commitment;

  static const _row = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: RhythmColors.ink,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    final arrival = commitment.arrival;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      decoration: BoxDecoration(
        color: RhythmColors.ground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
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
          if (arrival != null)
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

class _Log extends StatelessWidget {
  const _Log({required this.log, required this.above});

  final DayLog log;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final stack = PhotoStack(
      photos: log.photos.take(2).toList(),
      size: 34,
      small: true,
    );
    final time = Text(
      log.time,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 11,
        height: 14 / 11,
        fontWeight: FontWeight.w700,
        color: RhythmColors.ink,
        fontFeatures: RhythmType.tabular,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: above
          ? [stack, const SizedBox(height: 5), time]
          : [time, const SizedBox(height: 5), stack],
    );
  }
}

/// The short stems from each log to its dot, leaning when the photo slid over.
class _Stems extends CustomPainter {
  const _Stems(this.places);

  final List<LogPlace> places;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = RhythmColors.ink
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final p in places) {
      if (p.lane == Lane.above) {
        canvas.drawLine(
          Offset(p.itemX, _DayStripState._stemAboveTop),
          Offset(p.dotX, _DayStripState._lineY - 5),
          paint,
        );
      } else {
        canvas.drawLine(
          Offset(p.dotX, _DayStripState._lineY + 5),
          Offset(p.itemX, _DayStripState._stemBelowBottom),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Stems old) => old.places != places;
}
