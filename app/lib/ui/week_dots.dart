// The week at a glance (components/week-dots): one row per day with a dot at each log's time on
// a 6 am to 2 am track, so the rhythm shows as columns.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';

class WeekDots extends StatelessWidget {
  const WeekDots({super.key, required this.days});

  final List<WeekDay> days;

  static const _dot = 12.0;
  static const _axis = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: RhythmColors.inkMuted,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Logs this week',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            ExcludeSemantics(
              child: _Row(
                child: SizedBox(
                  height: 14,
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Positioned(
                          left: 0,
                          child: Text('6 am', style: _axis),
                        ),
                        Positioned(
                          left: box.maxWidth * 0.28,
                          child: const Text('12 pm', style: _axis),
                        ),
                        Positioned(
                          left: box.maxWidth * 0.58,
                          child: const Text('6 pm', style: _axis),
                        ),
                        const Positioned(
                          right: 0,
                          child: Text('2 am', style: _axis),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            for (final d in days) ...[
              const SizedBox(height: 12),
              Semantics(
                label:
                    '${d.day}: ${d.hours.length} '
                    '${d.hours.length == 1 ? 'log' : 'logs'}',
                child: ExcludeSemantics(
                  child: _Row(
                    label: d.day,
                    child: SizedBox(
                      height: 26,
                      child: LayoutBuilder(
                        builder: (context, box) => Stack(
                          children: [
                            const Positioned(
                              left: 0,
                              right: 0,
                              top: 12,
                              height: 2,
                              child: ColoredBox(color: RhythmColors.lineSoft),
                            ),
                            for (final h in d.hours)
                              Positioned(
                                left: trackShare(h) * (box.maxWidth - _dot),
                                top: 7,
                                width: _dot,
                                height: _dot,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: RhythmColors.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A 34 px day label, then the track.
class _Row extends StatelessWidget {
  const _Row({this.label, required this.child});

  final String? label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: label == null
              ? null
              : Text(
                  label!,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: RhythmColors.ink,
                  ),
                ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
