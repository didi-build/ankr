// Rhythm's entrance motions (components/rhythm-base/rhythm.css): rise (420 ms) and swap (240 ms)
// both fade in from 8 px lower on the ease-out curve. Respects the phone's reduce-motion setting.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

class RhythmEnter extends StatelessWidget {
  const RhythmEnter.rise({super.key, required this.child})
    : duration = const Duration(milliseconds: 420);

  const RhythmEnter.swap({super.key, required this.child})
    : duration = const Duration(milliseconds: 240);

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: RhythmCurves.easeOut,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}
