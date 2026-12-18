// Orbit, the decided main-button treatment (components/orbit-button): the one main action on a
// screen, in accent, with a bright arc travelling round its edge. No shadow, no glow. Under reduce
// motion the arc holds still.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';

enum OrbitShape {
  /// The round shutter on Add.
  camera,

  /// A full-width main action, such as Save.
  wide,
}

class OrbitButton extends StatefulWidget {
  const OrbitButton({
    super.key,
    required this.shape,
    required this.label,
    this.onPressed,
  });

  final OrbitShape shape;

  /// The words on a wide button, or what a screen reader says for the camera.
  final String label;

  /// Null shows it disabled.
  final VoidCallback? onPressed;

  @override
  State<OrbitButton> createState() => _OrbitButtonState();
}

class _OrbitButtonState extends State<OrbitButton>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.shape == OrbitShape.wide ? 4600 : 3800,
    ),
  );
  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = widget.shape == OrbitShape.camera;
    final enabled = widget.onPressed != null;
    final radius = BorderRadius.circular(camera ? 48 : 999);
    final face = camera
        ? const RhythmIcon(
            RhythmIcons.camera,
            size: 38,
            color: RhythmColors.onAccent,
          )
        : Text(
            widget.label,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: RhythmColors.onAccent,
            ),
          );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        child: AnimatedScale(
          scale: _down ? RhythmPress.scale : 1,
          duration: RhythmPress.duration,
          curve: RhythmCurves.easeOut,
          child: Opacity(
            opacity: enabled ? 1 : 0.5,
            child: SizedBox(
              width: camera ? 96 : double.infinity,
              height: camera ? 96 : 56,
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedBuilder(
                      animation: _spin,
                      builder: (context, _) => CustomPaint(
                        painter: _ArcPainter(_spin.value * 2 * math.pi),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(3),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: RhythmColors.accent,
                          borderRadius: radius,
                        ),
                        child: Center(child: face),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The conic arc behind the face: accent most of the way round, then a bright highlight.
class _ArcPainter extends CustomPainter {
  const _ArcPainter(this.turn);

  final double turn;

  static const _stops = [0.0, 250 / 360, 300 / 360, 320 / 360, 340 / 360, 1.0];
  static const _colors = [
    RhythmColors.accent,
    RhythmColors.accent,
    Color(0xFFB4ECE5),
    Color(0xFFFFFFFF),
    Color(0xFFB4ECE5),
    RhythmColors.accent,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shader = SweepGradient(
      colors: _colors,
      stops: _stops,
      transform: GradientRotation(turn - math.pi / 2),
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.turn != turn;
}
