// The day timeline (Rhythm "Timeline", components/timeline/Timeline.tsx): a rail with times on the
// left, entries as cards, gaps drawn to scale, the live stretch since the last log in accent and
// the next window as an accent ring. Sizes and colours are the web's (Timeline.css).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/today.dart';
import 'chip.dart';
import 'photo_stack.dart';
import 'press.dart';
import 'rhythm_button.dart';

/// Gap rows scale with real minutes, so the spacing between meals shows at a glance.
double gapHeight(double minutes) =>
    (minutes * 0.22).roundToDouble().clamp(24, double.infinity);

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

class Timeline extends StatelessWidget {
  const Timeline({
    super.key,
    required this.rows,
    this.onOpenEntry,
    this.onLogFood,
    this.hiddenEntryId,
    this.cardKey,
  });

  final List<TimelineRow> rows;

  /// A key for each entry's card, so the entry pager can grow out of it.
  final GlobalKey Function(String id)? cardKey;

  /// Tapping an entry card.
  final void Function(String id)? onOpenEntry;

  /// The "Log food" button on an open window.
  final VoidCallback? onLogFood;

  /// An entry hidden while its pager is open over it.
  final String? hiddenEntryId;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed)
          switch (row) {
            EntryRow() => _EntryRowView(
              key: ValueKey('entry-${row.id}'),
              row: row,
              cardKey: cardKey?.call(row.id),
              hidden: row.id == hiddenEntryId,
              onTap: onOpenEntry == null ? null : () => onOpenEntry!(row.id),
            ),
            GapRow(:final minutes, :final label) => _Row(
              key: ValueKey('gap-$i'),
              height: gapHeight(minutes),
              rail: const Center(
                child: SizedBox(
                  width: 2,
                  height: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: RhythmColors.rail,
                      borderRadius: BorderRadius.all(Radius.circular(1)),
                    ),
                  ),
                ),
              ),
              body: Text(
                label,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.inkMuted,
                  fontFeatures: RhythmType.tabular,
                ),
              ),
            ),
            LiveRow(:final minutes, :final label) => _Row(
              key: ValueKey('live-$i'),
              height: gapHeight(minutes),
              rail: const _LiveRail(),
              body: Text(
                label,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: RhythmColors.accentText,
                  fontFeatures: RhythmType.tabular,
                ),
              ),
            ),
            NextRow() => _NextRowView(
              key: ValueKey('next-$i'),
              row: row,
              onLogFood: onLogFood,
            ),
            MarkRow(:final time, :final label) => _Row(
              key: ValueKey('mark-$i'),
              height: 26,
              time: Text(
                time,
                style: _time.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              rail: Center(
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: RhythmColors.ground,
                    shape: BoxShape.circle,
                    border: Border.all(color: RhythmColors.ink, width: 2),
                  ),
                ),
              ),
              body: Text(
                label,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.inkMuted,
                ),
              ),
            ),
          },
      ],
    );
  }
}

/// The timeline's three columns: time, rail, and the row's body.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.height,
    required this.rail,
    required this.body,
    this.time,
  });

  final double height;
  final Widget? time;
  final Widget rail;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          SizedBox(width: _timeWidth, child: time),
          const SizedBox(width: _columnGap),
          SizedBox(width: _railWidth, height: height, child: rail),
          const SizedBox(width: _columnGap),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: body),
          ),
        ],
      ),
    );
  }
}

class _EntryRowView extends StatelessWidget {
  const _EntryRowView({
    super.key,
    required this.row,
    required this.hidden,
    required this.onTap,
    this.cardKey,
  });

  final EntryRow row;
  final GlobalKey? cardKey;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _Row(
      height: 76,
      time: Text(row.time, style: _time),
      rail: const Center(
        child: SizedBox.square(
          dimension: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: RhythmColors.ink,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
      body: Opacity(
        opacity: hidden ? 0 : 1,
        child: Press(
          onTap: onTap,
          label: row.onPhone
              ? 'Open ${row.name}, ${row.time}, on phone'
              : 'Open ${row.name}, ${row.time}',
          child: Container(
            key: cardKey,
            height: 70,
            padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
            decoration: const BoxDecoration(
              color: RhythmColors.surface,
              borderRadius: BorderRadius.all(Radius.circular(14)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0D000000),
                  offset: Offset(0, 1),
                  blurRadius: 2,
                ),
                BoxShadow(
                  color: Color(0x40000000),
                  offset: Offset(0, 8),
                  blurRadius: 20,
                  spreadRadius: -14,
                ),
              ],
            ),
            child: Row(
              children: [
                PhotoStack(photos: row.photos),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: RhythmColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        row.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: RhythmColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (row.onPhone) ...[
                  const SizedBox(width: 8),
                  const RhythmChip(
                    'On phone',
                    tone: ChipTone.ink,
                    size: ChipSize.small,
                    dot: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The stretch since the last log: an accent rail that grows in from the top.
class _LiveRail extends StatelessWidget {
  const _LiveRail();

  @override
  Widget build(BuildContext context) {
    const rail = Center(
      child: SizedBox(
        width: 3,
        height: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: RhythmColors.accent,
            borderRadius: BorderRadius.all(Radius.circular(2)),
          ),
        ),
      ),
    );
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return rail;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.15, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: RhythmCurves.easeOut,
      child: rail,
      builder: (context, t, child) => Transform(
        alignment: Alignment.topCenter,
        transform: Matrix4.diagonal3Values(1, t, 1),
        child: child,
      ),
    );
  }
}

class _NextRowView extends StatelessWidget {
  const _NextRowView({super.key, required this.row, required this.onLogFood});

  final NextRow row;
  final VoidCallback? onLogFood;

  @override
  Widget build(BuildContext context) {
    final open = row.open;
    return _Row(
      height: 76,
      time: Text(
        row.time,
        style: _time.copyWith(color: RhythmColors.accentText),
      ),
      rail: Center(child: _Node(filled: open)),
      body: Container(
        height: 64,
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
        decoration: BoxDecoration(
          color: open ? RhythmColors.accentSoft : RhythmColors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          border: open
              ? Border.all(color: RhythmColors.accent, width: 1.5)
              : null,
        ),
        foregroundDecoration: open ? null : const _DashedBorder(),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.name,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RhythmColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    row.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RhythmColors.accentSoftText,
                      fontFeatures: RhythmType.tabular,
                    ),
                  ),
                ],
              ),
            ),
            if (open)
              RhythmButton(
                label: 'Log food',
                variant: RhythmButtonVariant.accent,
                size: RhythmButtonSize.sm,
                onPressed: onLogFood,
              ),
          ],
        ),
      ),
    );
  }
}

/// The next window's node: an accent ring with a soft pulse (filled once the window is open).
class _Node extends StatefulWidget {
  const _Node({required this.filled});

  final bool filled;

  @override
  State<_Node> createState() => _NodeState();
}

class _NodeState extends State<_Node> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final core = Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: widget.filled ? RhythmColors.accent : RhythmColors.ground,
        shape: BoxShape.circle,
        border: Border.all(color: RhythmColors.accent, width: 3),
      ),
    );
    return SizedBox.square(
      dimension: 14,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final t = RhythmCurves.easeOut.transform(_pulse.value);
              return Opacity(
                opacity: _pulse.isAnimating ? 0.55 * (1 - t) : 0,
                child: Transform.scale(
                  scale: 1 + 1.4 * t,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: RhythmColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(dimension: 14),
                  ),
                ),
              );
            },
          ),
          core,
        ],
      ),
    );
  }
}

/// The waiting window's 1.5 px dashed accent outline (`border: 1.5px dashed`).
class _DashedBorder extends Decoration {
  const _DashedBorder();

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _DashedPainter();
}

class _DashedPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final rect = (offset & size).deflate(0.75);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(13.25)));
    final paint = Paint()
      ..color = RhythmColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const dash = 4.5;
    const space = 3.0;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + space) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }
}
