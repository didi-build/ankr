// The current task's small items on the get-ready checklist (ADR 0035; Didi, 2026-12-22): dots on
// a line of their own under the task's name.
//
// - Open: tap it, or swipe it right, to tick it; swipe it left to skip it (not taking it today).
// - Ticked: filled and muted. Swipe it left for Not done, like a done task.
// - Skipped: struck through. Tap it to bring it back.
//
// The task itself isn't done until none is open; while the band above asks for that ([asked]),
// the open dots are drawn heavier.

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../theme/rhythm.dart';
import '../../ui/not_done_swipe.dart';
import '../../ui/press.dart';
import 'swipe_strip.dart';

const _line = Color(0xFF9ADBD3);
const _skippedEdge = Color(0xFF8FA8A4);

/// A ticked or skipped name: inkMuted, darker for the band's tint.
const _muted = Color(0xFF55554F);
const _dotSize = 14.0;

class ReadyItems extends StatelessWidget {
  const ReadyItems({
    super.key,
    required this.items,
    required this.asked,
    required this.start,
    required this.end,
    required this.onMark,
  });

  final List<ReadyItem> items;

  /// The task was swiped done with some still open.
  final bool asked;

  /// Where the dots start, and the room after the names.
  final double start;
  final double end;

  /// Item [index] is now [status].
  final void Function(int index, ReadyStatus status) onMark;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [for (final (i, item) in items.indexed) _row(i, item)],
  );

  Widget _row(int i, ReadyItem item) {
    final face = _Face(item: item, asked: asked, start: start, end: end);
    return switch (item.status) {
      ReadyStatus.open => _OpenItem(
        key: ValueKey('open-$i'),
        name: item.name,
        onTick: () => onMark(i, ReadyStatus.done),
        onSkip: () => onMark(i, ReadyStatus.skipped),
        child: face,
      ),
      ReadyStatus.done => NotDoneSwipe(
        key: ValueKey('done-$i'),
        name: item.name,
        end: end,
        onUndo: () => onMark(i, ReadyStatus.open),
        child: face,
      ),
      // Takes sideways drags too, so a slip on it doesn't swipe the whole task.
      ReadyStatus.skipped => GestureDetector(
        key: ValueKey('skipped-$i'),
        excludeFromSemantics: true,
        onHorizontalDragUpdate: (_) {},
        child: Semantics(
          container: true,
          child: Press(
            onTap: () => onMark(i, ReadyStatus.open),
            label: '${item.name}, skipped. Bring it back',
            child: ExcludeSemantics(child: face),
          ),
        ),
      ),
    };
  }
}

/// An item still open: it slides over DONE and SKIP; far enough and it's marked, and either way it
/// springs back into its place.
class _OpenItem extends StatefulWidget {
  const _OpenItem({
    super.key,
    required this.name,
    required this.onTick,
    required this.onSkip,
    required this.child,
  });

  final String name;
  final VoidCallback onTick;
  final VoidCallback onSkip;
  final Widget child;

  @override
  State<_OpenItem> createState() => _OpenItemState();
}

class _OpenItemState extends State<_OpenItem>
    with SingleTickerProviderStateMixin {
  /// How far a swipe goes before letting go marks it.
  static const _far = 80.0;
  late final AnimationController _dx = AnimationController.unbounded(
    vsync: this,
  );

  @override
  void dispose() {
    _dx.dispose();
    super.dispose();
  }

  void _end(DragEndDetails d) {
    final dx = _dx.value;
    final speed = d.velocity.pixelsPerSecond.dx;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _dx.value = 0;
    } else {
      _dx.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: RhythmCurves.easeOut,
      );
    }
    if (dx > _far || (speed > 900 && dx > 0)) widget.onTick();
    if (dx < -_far || (speed < -900 && dx < 0)) widget.onSkip();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: '${widget.name}. Tick',
    onTap: widget.onTick,
    customSemanticsActions: {
      const CustomSemanticsAction(label: 'Skip'): widget.onSkip,
    },
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTick,
      onHorizontalDragStart: (_) => _dx.stop(),
      onHorizontalDragUpdate: (d) => _dx.value += d.delta.dx,
      onHorizontalDragEnd: _end,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _dx,
          builder: (context, child) => Stack(
            children: [
              if (_dx.value != 0)
                Positioned.fill(
                  child: _dx.value > 0
                      ? const SwipeStrip.done(flat: true)
                      : const SwipeStrip.skip(flat: true),
                ),
              Transform.translate(offset: Offset(_dx.value, 0), child: child),
            ],
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}

/// The row as drawn: its dot on the line, and its name.
class _Face extends StatelessWidget {
  const _Face({
    required this.item,
    required this.asked,
    required this.start,
    required this.end,
  });

  final ReadyItem item;
  final bool asked;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    final skipped = item.status == ReadyStatus.skipped;
    return ColoredBox(
      color: RhythmColors.accentSoft,
      child: Stack(
        children: [
          Positioned(
            left: start + _dotSize / 2 - 1,
            top: 0,
            bottom: 0,
            width: 2,
            child: const ColoredBox(color: _line),
          ),
          Padding(
            padding: EdgeInsets.only(left: start, right: end),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  _dot(),
                  const SizedBox(width: _dotSize),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        item.name,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.2,
                          fontWeight: item.open
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: item.open ? RhythmColors.ink : _muted,
                          decoration: skipped
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: _muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot() => Container(
    width: _dotSize,
    height: _dotSize,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: switch (item.status) {
        ReadyStatus.open => RhythmColors.surface,
        ReadyStatus.done => RhythmColors.accent,
        ReadyStatus.skipped => RhythmColors.accentSoft,
      },
      border: switch (item.status) {
        ReadyStatus.open => Border.all(
          color: asked ? RhythmColors.onAccent : RhythmColors.accentText,
          width: asked ? 3 : 2,
        ),
        ReadyStatus.done => null,
        ReadyStatus.skipped => Border.all(color: _skippedEdge, width: 2),
      },
    ),
  );
}
