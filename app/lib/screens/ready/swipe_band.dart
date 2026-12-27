// A row of the get-ready list swiped right (done) or left (skip, where there is one): the full list's
// band and the small header over the app (ADR 0045) move the same way. DONE and SKIP show in the strips
// under it as it moves. Past a third of the width, or with a flick, it goes; else it springs back. While
// small items are open it gives only a little to the right (ADR 0035).
//
// With [peek] it nudges right, then left, now and then, so the swipe explains itself (not with reduced
// motion).

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/rhythm.dart';
import 'swipe_strip.dart';

class SwipeBand extends StatefulWidget {
  const SwipeBand({
    super.key,
    required this.child,
    required this.onDone,
    this.onSkip,
    this.itemsLeft = 0,
    this.onItemsLeft,
    this.right = const SwipeStrip.done(),
    this.left = const SwipeStrip.skip(),
    this.returns = false,
    this.peek = false,
  });

  final Widget child;
  final VoidCallback onDone;

  /// Null where there is nothing to skip: it doesn't move left.
  final VoidCallback? onSkip;

  /// Small items still open: swiped right, it stays and calls [onItemsLeft].
  final int itemsLeft;
  final VoidCallback? onItemsLeft;

  /// What shows under it, swiped right and left.
  final SwipeStrip right;
  final SwipeStrip left;

  /// Swiped right it comes back: [onDone] opens something, and this stays the row it is.
  final bool returns;
  final bool peek;

  @override
  State<SwipeBand> createState() => _SwipeBandState();
}

/// The peek, as on the board: right twice (DONE), a long pause, left twice (SKIP), a longer one.
const _peekMs = 18000;

double _peekAt(double t) {
  // Keyframes in fractions of the loop: (time, px).
  const keys = [
    (0.0, 0.0),
    (0.03, 32.0),
    (0.06, 0.0),
    (0.09, 26.0),
    (0.12, 0.0),
    (0.38, 0.0),
    (0.41, -32.0),
    (0.44, 0.0),
    (0.47, -26.0),
    (0.50, 0.0),
    (1.0, 0.0),
  ];
  for (var i = 1; i < keys.length; i++) {
    final (t1, v1) = keys[i];
    final (t0, v0) = keys[i - 1];
    if (t <= t1) {
      final u = ((t - t0) / (t1 - t0)).clamp(0.0, 1.0);
      return v0 + (v1 - v0) * const Cubic(0.45, 0, 0.55, 1).transform(u);
    }
  }
  return 0;
}

class _SwipeBandState extends State<SwipeBand> with TickerProviderStateMixin {
  late final AnimationController _peek = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _peekMs),
  );
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _dx = 0;
  bool _dragging = false;
  bool _leaving = false;

  int get _left => widget.itemsLeft;

  /// How far the band follows the finger: only a little to the right while items are open.
  double _give(double dx) => dx < 0 && widget.onSkip == null
      ? 0
      : _left > 0 && dx > 0
      ? math.min(64, dx * 0.4)
      : dx;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced || !widget.peek) {
      _peek.stop();
      _peek.value = 0;
    } else if (!_peek.isAnimating && !_dragging) {
      // A second in, as on the board.
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_dragging && !_leaving) _peek.repeat();
      });
    }
  }

  @override
  void dispose() {
    _peek.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _start(DragStartDetails _) {
    _peek.stop();
    _peek.value = 0;
    _settle.stop();
    setState(() => _dragging = true);
  }

  void _update(DragUpdateDetails d) => setState(() => _dx += d.delta.dx);

  void _end(DragEndDetails d, double width) {
    _dragging = false;
    final speed = d.velocity.pixelsPerSecond.dx;
    final goRight = _dx > width * 0.35 || (speed > 900 && _dx > 0);
    final goLeft =
        widget.onSkip != null &&
        (_dx < -width * 0.35 || (speed < -900 && _dx < 0));
    final stays = goRight && (_left > 0 || widget.returns);
    if (stays || _dx < 0) _dx = _give(_dx);
    _animateTo(
      stays
          ? 0
          : goRight
          ? width
          : goLeft
          ? -width
          : 0,
      () {
        if (goRight && !stays) widget.onDone();
        if (goLeft) widget.onSkip?.call();
      },
    );
    if (stays) _left > 0 ? widget.onItemsLeft?.call() : widget.onDone();
    _leaving = (goRight && !stays) || goLeft;
  }

  void _animateTo(double target, VoidCallback then) {
    final from = _dx;
    final curve = CurvedAnimation(parent: _settle, curve: RhythmCurves.easeOut);
    void follow() => setState(() => _dx = from + (target - from) * curve.value);
    _settle.addListener(follow);
    _settle.forward(from: 0).whenCompleteOrCancel(() {
      _settle.removeListener(follow);
      curve.dispose();
      if (mounted) then();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        // TalkBack gets the swipes as named actions on the row itself.
        excludeFromSemantics: true,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: (d) => _end(d, box.maxWidth),
        child: AnimatedBuilder(
          animation: _peek,
          builder: (context, child) {
            final dx = _dragging
                ? _give(_dx)
                : _leaving || _settle.isAnimating
                ? _dx
                : _give(_peekAt(_peek.value));
            return ClipRect(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: dx < 0
                          ? widget.left
                          : _left > 0
                          ? SwipeStrip.left(_left)
                          : widget.right,
                    ),
                  ),
                  Transform.translate(offset: Offset(dx, 0), child: child),
                ],
              ),
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
