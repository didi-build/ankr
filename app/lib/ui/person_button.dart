// The account face (components/person-button in the app's own drawing): a small smiling face on the
// accent's soft tint, so the button reads as "you" without keeping a photo (ADR 0027 amendment).
// 44 px with a white ring as My rhythm's button; 64 px in the Account sheet's header.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final ringed = size == 44;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: RhythmColors.accentSoft,
          shape: BoxShape.circle,
          border: ringed
              ? Border.all(color: const Color(0xFFFFFFFF), width: 2)
              : null,
          boxShadow: ringed
              ? const [BoxShadow(color: RhythmColors.line, spreadRadius: 1)]
              : null,
        ),
        child: CustomPaint(painter: const FacePainter()),
      ),
    );
  }
}

/// The face, drawn on a 24 by 24 grid scaled to the box: two eyes, soft cheeks and a smile in the
/// accent's text shade (one accent, ADR 0019).
class FacePainter extends CustomPainter {
  const FacePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    canvas
      ..save()
      ..translate((size.width - unit * 24) / 2, (size.height - unit * 24) / 2)
      ..scale(unit);
    final ink = Paint()..color = RhythmColors.accentSoftText;
    final cheek = Paint()..color = RhythmColors.accent.withValues(alpha: 0.28);
    // Eyes: small upright ovals.
    for (final x in [9.0, 15.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 10.4), width: 1.9, height: 2.6),
        ink,
      );
    }
    // Cheeks, just below and outside the eyes.
    for (final x in [6.9, 17.1]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 13.4), width: 2.8, height: 1.7),
        cheek,
      );
    }
    // Smile: a shallow arc, round ends.
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(12, 12.6), width: 6, height: 4.4),
      math.pi * 0.18,
      math.pi * 0.64,
      false,
      Paint()
        ..color = RhythmColors.accentSoftText
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FacePainter oldDelegate) => false;
}

/// My rhythm's person button: opens the Account sheet.
class PersonButton extends StatelessWidget {
  const PersonButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) =>
      Press(onTap: onTap, label: 'Account', child: const PersonAvatar());
}
