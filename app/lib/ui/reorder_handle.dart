// The handle and the lifted look of a list that reorders by dragging (a commitment's tasks, a
// task's small items).

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

/// Three lines to drag a row by; with TalkBack, "Move up" and "Move down".
class ReorderHandle extends StatelessWidget {
  static const width = 36.0;

  const ReorderHandle({
    super.key,
    required this.index,
    required this.what,
    this.onUp,
    this.onDown,
  });

  final int index;
  final String what;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Reorder $what',
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Move up'): ?onUp,
        const CustomSemanticsAction(label: 'Move down'): ?onDown,
      },
      child: ReorderableDragStartListener(
        index: index,
        child: const SizedBox(
          width: width,
          height: 44,
          child: Center(
            child: SizedBox(
              width: 16,
              height: 12,
              child: CustomPaint(painter: _HandlePainter()),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = RhythmColors.inkMuted
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final y in [1.0, size.height / 2, size.height - 1]) {
      canvas.drawLine(Offset(1, y), Offset(size.width - 1, y), pen);
    }
  }

  @override
  bool shouldRepaint(_HandlePainter oldDelegate) => false;
}

/// A row lifted off its list while it's dragged.
Widget liftedRow(Widget child, int index, Animation<double> animation) =>
    DecoratedBox(
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            offset: Offset(0, 4),
            blurRadius: 12,
          ),
        ],
      ),
      child: child,
    );
