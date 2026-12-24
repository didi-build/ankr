// A row marked done, by mistake or not: swipe it left and a Not done button shows at its end; a
// tap there opens it again (Didi, 2026-12-22). Swipe back, or tap the row, to hide the button.
// On a task done earlier in the day the button says Do again (ADR 0042).
// Used by the get-ready checklist's done tasks and by their ticked small items.

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class NotDoneSwipe extends StatefulWidget {
  const NotDoneSwipe({
    super.key,
    required this.name,
    required this.onUndo,
    required this.child,
    this.end = 24,
    this.action = 'Not done',
  });

  /// What the row stands for, for TalkBack.
  final String name;
  final VoidCallback onUndo;

  /// The row itself; it slides over the button, so on a tinted ground it paints its own.
  final Widget child;

  /// The button's distance from the row's end.
  final double end;

  /// What the button says.
  final String action;

  @override
  State<NotDoneSwipe> createState() => _NotDoneSwipeState();
}

class _NotDoneSwipeState extends State<NotDoneSwipe>
    with SingleTickerProviderStateMixin {
  static const _reveal = 112.0;
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    upperBound: _reveal,
  );

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _settle({bool? open}) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final target = (open ?? _open.value > _reveal / 2) ? _reveal : 0.0;
    if (reduced) {
      _open.value = target;
    } else {
      _open.animateTo(target, curve: RhythmCurves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '${widget.name}, done',
      excludeSemantics: true,
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.action): widget.onUndo,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (d) => _open.value -= d.delta.dx,
        onHorizontalDragEnd: (d) {
          final speed = d.velocity.pixelsPerSecond.dx;
          _settle(open: speed < -600 ? true : (speed > 600 ? false : null));
        },
        onTap: () => _settle(open: false),
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, child) => Stack(
              children: [
                if (_open.value > 0)
                  Positioned(
                    right: widget.end,
                    top: 0,
                    bottom: 0,
                    child: Opacity(
                      opacity: (_open.value / _reveal).clamp(0.0, 1.0),
                      child: Center(child: _button()),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(-_open.value, 0),
                  child: child,
                ),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }

  Widget _button() => Press(
    onTap: _open.value > _reveal / 2 ? widget.onUndo : null,
    label: widget.action == 'Not done'
        ? 'Mark ${widget.name} not done'
        : '${widget.name}: ${widget.action}',
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: RhythmColors.ink,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        widget.action,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: RhythmColors.surface,
        ),
      ),
    ),
  );
}
