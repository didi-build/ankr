// The moment after Save (Didi, 2026-12-15: no buttons): a check that draws itself, "Lunch saved"
// and when the next window is. Add returns to Today by itself after [savedScreenMs]; a tap skips
// the wait.

import 'package:flutter/widgets.dart';

import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/motion.dart';

/// How long the saved screen stays before Add goes back to Today.
const savedScreenMs = 2500;

class SavedView extends StatelessWidget {
  const SavedView({
    super.key,
    required this.title,
    required this.next,
    this.onTap,
  });

  final String title;
  final String next;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: RhythmColors.accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                // The check draws from left to right (420 ms after 120 ms), as `r-draw`.
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: reduced ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 540),
                  curve: const Interval(
                    120 / 540,
                    1,
                    curve: RhythmCurves.easeOut,
                  ),
                  builder: (context, t, child) => ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: t,
                      child: child,
                    ),
                  ),
                  child: const RhythmIcon(
                    RhythmIcons.check,
                    size: 34,
                    color: RhythmColors.onAccent,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              RhythmEnter.rise(child: Text(title, style: RhythmType.headline)),
              const SizedBox(height: 14),
              RhythmEnter.rise(
                child: Text(
                  next,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 17,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: RhythmColors.inkMuted,
                    fontFeatures: RhythmType.tabular,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
