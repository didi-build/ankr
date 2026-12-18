// One day on Looking back › Photos (components/day-strip): each log's dot sits at its true time
// on a 6 am to 2 am line; photos and times alternate above and below the line, each joined to its
// dot by a short stem (lib/view/lanes.dart places them).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';
import '../view/lanes.dart';
import 'motion.dart';
import 'photo_stack.dart';
import 'press.dart';

class DayStrip extends StatelessWidget {
  const DayStrip({super.key, required this.day, this.onOpenLog});

  final DayStripData day;
  final ValueChanged<String>? onOpenLog;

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
          ],
        ),
      ),
    );
  }

  Widget _track(double width) {
    final places = placeLogs([for (final l in day.logs) l.hour], width);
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
          for (final (i, log) in day.logs.indexed)
            Positioned(
              left: places[i].itemX - itemWidth / 2,
              top: places[i].lane == Lane.above ? 0 : 91,
              width: itemWidth,
              child: Press(
                onTap: () => onOpenLog?.call(log.id),
                label: '${log.name} at ${log.time}',
                child: _Log(log: log, above: places[i].lane == Lane.above),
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
          Offset(p.itemX, DayStrip._stemAboveTop),
          Offset(p.dotX, DayStrip._lineY - 5),
          paint,
        );
      } else {
        canvas.drawLine(
          Offset(p.dotX, DayStrip._lineY + 5),
          Offset(p.itemX, DayStrip._stemBelowBottom),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Stems old) => old.places != places;
}
