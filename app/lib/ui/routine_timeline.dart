// The morning's routine rows on Today, above the food timeline and on the same rail (board screen
// 5, ADR 0031): the wake alarm, each commitment's get-ready block (tap to see each task with its
// done time) and the commitment itself with a flag. A get-ready block with no commitment after it
// is what was done of a routine on a day the commitment didn't happen. Draws what lib/view/routine_day.dart shaped.

import 'package:flutter/widgets.dart';

import '../data/models.dart' show DayRun;
import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/format.dart' show inLine;
import '../view/routine_day.dart';
import 'press.dart';
import 'rhythm_button.dart';
import 'two_tap_delete.dart';

const _timeWidth = 40.0;
const _railWidth = 14.0;
const _columnGap = 10.0;

const _time = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const _title = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 16,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
);

const _line = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  height: 1.35,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
  fontFeatures: RhythmType.tabular,
);

class RoutineTimeline extends StatefulWidget {
  const RoutineTimeline({
    super.key,
    required this.rows,
    this.onOpenReady,
    this.onWake,
    this.onDelete,
  });

  final List<RoutineRow> rows;

  /// "Open checklist" on a running get-ready block.
  final void Function(String runId)? onOpenReady;

  /// A tap on "Up", once up.
  final ValueChanged<WakeRow>? onWake;

  /// Takes a finished block, called [name], off the day (ADR 0040).
  final void Function(DayRun run, String name)? onDelete;

  @override
  State<RoutineTimeline> createState() => _RoutineTimelineState();
}

class _RoutineTimelineState extends State<RoutineTimeline> {
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned(
          left: _timeWidth + _columnGap + _railWidth / 2 - 1,
          top: 14,
          bottom: 0,
          width: 2,
          child: ColoredBox(color: RhythmColors.rail),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in widget.rows)
              switch (row) {
                WakeRow() => _Row(
                  key: const ValueKey('routine-wake'),
                  time: row.time,
                  dot: _Dot(filled: row.up),
                  body: _Wake(row: row, onTap: widget.onWake),
                ),
                ReadyBlock() => _Row(
                  key: ValueKey('routine-ready-${row.id}'),
                  time: row.time,
                  dotTop: 18,
                  dot: row.active
                      ? const _Dot(current: true)
                      : _Dot(filled: row.finished),
                  body: _ReadyCard(
                    block: row,
                    open: _open.contains(row.id),
                    onToggle: () => setState(() {
                      if (!_open.remove(row.id)) {
                        _open.add(row.id);
                      }
                    }),
                    onOpenReady: widget.onOpenReady,
                    onDelete: widget.onDelete,
                  ),
                ),
                CommitmentRow() => _Row(
                  key: ValueKey('routine-commitment-${row.name}'),
                  time: row.time,
                  dotTop: 16,
                  dot: const _Flag(),
                  body: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: row.over
                          ? RhythmColors.surface
                          : RhythmColors.accentSoft,
                      borderRadius: const BorderRadius.all(Radius.circular(16)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(row.name, style: _title),
                        Text(
                          row.line,
                          style: _line.copyWith(color: RhythmColors.accentText),
                        ),
                      ],
                    ),
                  ),
                ),
              },
          ],
        ),
      ],
    );
  }
}

/// "Up", and once up, a tap to take it off the day.
class _Wake extends StatelessWidget {
  const _Wake({required this.row, this.onTap});

  final WakeRow row;
  final ValueChanged<WakeRow>? onTap;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Up', style: _title),
        Text(row.line, style: _line),
      ],
    );
    final tap = onTap;
    if (tap == null || row.run == null) return words;
    return Press(
      onTap: () => tap(row),
      label: 'Up. ${row.line}. Change',
      child: ExcludeSemantics(child: words),
    );
  }
}

/// Time, rail and body; the dot sits at [dotTop] from the row's top.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.time,
    required this.dot,
    required this.body,
    this.dotTop = 14,
  });

  final String time;
  final Widget dot;
  final Widget body;
  final double dotTop;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _timeWidth,
            child: Padding(
              padding: EdgeInsets.only(top: dotTop - 3),
              child: Text(time, style: _time),
            ),
          ),
          const SizedBox(width: _columnGap),
          SizedBox(
            width: _railWidth,
            child: Padding(
              padding: EdgeInsets.only(top: dotTop),
              child: Center(child: dot),
            ),
          ),
          const SizedBox(width: _columnGap),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({this.filled = false, this.current = false});

  final bool filled;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final size = current ? 14.0 : 12.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? RhythmColors.accent : RhythmColors.surface,
        border: filled
            ? null
            : Border.all(
                color: current ? RhythmColors.onAccent : RhythmColors.rail,
                width: current ? 4 : 2,
              ),
      ),
    );
  }
}

/// The commitment's flag on the rail.
class _Flag extends StatelessWidget {
  const _Flag();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 14,
      height: 16,
      child: CustomPaint(painter: _FlagPainter()),
    );
  }
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final pole = Paint()
      ..color = RhythmColors.onAccent
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(2, 1), Offset(2, size.height - 1), pole);
    final flag = Path()
      ..moveTo(3, 1.5)
      ..lineTo(size.width - 1, 4.5)
      ..lineTo(3, 8.5)
      ..close();
    canvas.drawPath(flag, Paint()..color = RhythmColors.onAccent);
  }

  @override
  bool shouldRepaint(_FlagPainter oldDelegate) => false;
}

/// "Get ready for gym · 2 of 5", a bar while it runs, and each task once opened.
class _ReadyCard extends StatelessWidget {
  const _ReadyCard({
    required this.block,
    required this.open,
    required this.onToggle,
    this.onOpenReady,
    this.onDelete,
  });

  final ReadyBlock block;
  final bool open;
  final VoidCallback onToggle;
  final void Function(String runId)? onOpenReady;
  final void Function(DayRun run, String name)? onDelete;

  @override
  Widget build(BuildContext context) {
    final progress = block.progress;
    final runId = block.runId;
    return Press(
      onTap: onToggle,
      label: '${block.title}, ${block.status}. ${open ? 'Hide' : 'Show'} tasks',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          border: Border.all(
            color: block.active ? RhythmColors.accent : RhythmColors.surface,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(block.title, style: _title)),
                const SizedBox(width: 8),
                // Shares the line with the title: a long status wraps.
                Flexible(
                  child: Text(
                    open ? 'Hide' : block.status,
                    textAlign: TextAlign.end,
                    style: _line.copyWith(
                      fontWeight: FontWeight.w700,
                      color: RhythmColors.accentText,
                    ),
                  ),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              _Bar(value: progress),
            ],
            if (open) ...[
              const SizedBox(height: 6),
              for (final t in block.tasks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      if (t.done)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: RhythmIcon(
                            RhythmIcons.check,
                            size: 14,
                            color: RhythmColors.accentText,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          t.name,
                          style: _line.copyWith(
                            fontSize: 14,
                            color: t.done || t.skipped
                                ? RhythmColors.inkMuted
                                : RhythmColors.ink,
                            decoration: t.skipped
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      Text(t.trailing, style: _line),
                    ],
                  ),
                ),
              if (runId != null && onOpenReady != null) ...[
                const SizedBox(height: 8),
                RhythmButton(
                  label: 'Open checklist',
                  size: RhythmButtonSize.sm,
                  variant: RhythmButtonVariant.accent,
                  onPressed: () => onOpenReady!(runId),
                ),
              ],
              if (block.run case final run? when onDelete != null)
                DeleteFromDay(
                  name: inLine(block.name),
                  day: 'today',
                  onDelete: () => onDelete!(run, block.name),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(3)),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: RhythmColors.lineSoft),
            ),
            FractionallySizedBox(
              widthFactor: value.clamp(0, 1),
              heightFactor: 1,
              child: const ColoredBox(color: RhythmColors.accent),
            ),
          ],
        ),
      ),
    );
  }
}
