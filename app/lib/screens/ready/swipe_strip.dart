// What shows under the get-ready checklist's band, or one of its small items, as it moves aside:
// DONE (sea, on the left; GO on "Head out"), "2 LEFT" (grey, on the left: small items still open), or SKIP (grey, on
// the right).

import 'package:flutter/widgets.dart';

import '../../theme/rhythm.dart';

const _grey = Color(0xFFD6D6D1);
const _greyInk = Color(0xFF3A3A36);

class SwipeStrip extends StatelessWidget {
  const SwipeStrip.done({super.key, this.flat = false})
    : _word = 'DONE',
      _mark = _Mark.check;

  const SwipeStrip.go({super.key})
    : _word = 'GO',
      _mark = _Mark.check,
      flat = false;

  /// The eating step: right to log it, left to bring it instead (ADR 0047).
  const SwipeStrip.log({super.key})
    : _word = 'LOG',
      _mark = _Mark.check,
      flat = false;

  const SwipeStrip.bring({super.key, this.flat = false})
    : _word = 'BRING',
      _mark = _Mark.cross;

  const SwipeStrip.skip({super.key, this.flat = false})
    : _word = 'SKIP',
      _mark = _Mark.cross;

  const SwipeStrip.left(int count, {super.key})
    : _word = '$count LEFT',
      _mark = _Mark.none,
      flat = false;

  final String _word;
  final _Mark _mark;

  /// The word on its own, reading across: for a row too low for it to stand on end.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final done = _mark == _Mark.check;
    final ink = done ? RhythmColors.onAccent : _greyInk;
    final word = Text(
      _word,
      style: TextStyle(
        fontSize: flat ? 12 : 10,
        fontWeight: FontWeight.w800,
        letterSpacing: flat ? 1 : 1.6,
        color: ink,
      ),
    );
    return ColoredBox(
      color: done ? RhythmColors.accent : _grey,
      child: Align(
        alignment: _mark == _Mark.cross
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: flat
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: word,
              )
            : SizedBox(
                width: 30,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_mark != _Mark.none) ...[
                      CustomPaint(
                        size: const Size(16, 16),
                        painter: _MarkPainter(check: done, color: ink),
                      ),
                      const SizedBox(height: 5),
                    ],
                    RotatedBox(quarterTurns: 3, child: word),
                  ],
                ),
              ),
      ),
    );
  }
}

enum _Mark { check, cross, none }

class _MarkPainter extends CustomPainter {
  const _MarkPainter({required this.check, required this.color});

  final bool check;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (check) {
      path
        ..moveTo(5 * s, 12 * s)
        ..lineTo(10 * s, 17 * s)
        ..lineTo(19 * s, 7 * s);
    } else {
      path
        ..moveTo(6 * s, 6 * s)
        ..lineTo(18 * s, 18 * s)
        ..moveTo(18 * s, 6 * s)
        ..lineTo(6 * s, 18 * s);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.check != check || old.color != color;
}
