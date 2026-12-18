// The bento under the week dots on Looking back › Trends (components/trend-summary): time
// between logs, first and last log, logs a day. Gentle numbers only: no scores, no targets.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/days.dart';

class TrendSummaryView extends StatelessWidget {
  const TrendSummaryView({super.key, required this.summary});

  final TrendSummary summary;

  static const _label = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 12 * 0.06,
    color: RhythmColors.inkMuted,
  );
  static const _foot = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: RhythmColors.inkMuted,
  );
  static const _big = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 26,
    height: 1,
    fontWeight: FontWeight.w800,
    color: RhythmColors.ink,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Column(
      children: [
        _Tile(
          color: RhythmColors.accentSoft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TIME BETWEEN LOGS',
                style: _label.copyWith(color: RhythmColors.accentSoftText),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      s.averageGap,
                      style: const TextStyle(
                        fontFamily: RhythmType.family,
                        fontSize: 34,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: RhythmColors.onAccent,
                        fontFeatures: RhythmType.tabular,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: ExcludeSemantics(child: _GapArt()),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'On average this week. ${s.rhythmNote}',
                style: _foot.copyWith(color: RhythmColors.accentSoftText),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Tile(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('FIRST LOG', style: _label),
                      const SizedBox(height: 8),
                      const RhythmIcon(
                        RhythmIcons.sunrise,
                        size: 28,
                        color: RhythmColors.ink,
                      ),
                      const Spacer(),
                      const SizedBox(height: 8),
                      Text(s.firstLog.time, style: _big.copyWith(fontSize: 30)),
                      const SizedBox(height: 8),
                      Text('${s.firstLog.period}, on average.', style: _foot),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    _Tile(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('LAST LOG', style: _label),
                          const SizedBox(height: 6),
                          Text.rich(
                            TextSpan(
                              text: '${s.lastLog.time} ',
                              children: [
                                TextSpan(
                                  text: s.lastLog.period,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            style: _big,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _Tile(
                      color: RhythmColors.ink,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LOGS A DAY',
                            style: _label.copyWith(
                              color: const Color(0xFFBDBDB6),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Text(
                                  s.logsPerDay,
                                  style: _big.copyWith(
                                    color: const Color(0xFFFFFFFF),
                                  ),
                                ),
                              ),
                              ExcludeSemantics(
                                child: _Bars(counts: s.dailyCounts),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.color = RhythmColors.surface});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}

/// Dots joined by lines: logs and the gaps between them.
class _GapArt extends StatelessWidget {
  const _GapArt();

  @override
  Widget build(BuildContext context) {
    const dot = SizedBox.square(
      dimension: 10,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: RhythmColors.accent,
          shape: BoxShape.circle,
        ),
      ),
    );
    const line = SizedBox(
      width: 34,
      height: 2,
      child: ColoredBox(color: Color(0xFFF0A07E)),
    );
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [dot, line, dot, line, dot, line, dot],
    );
  }
}

/// Logs on each of the last seven days; today (still going) in grey.
class _Bars extends StatelessWidget {
  const _Bars({required this.counts});

  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 26,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, n) in counts.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Container(
              width: 5,
              height: math.min(26, math.max(4, n * 4)).toDouble(),
              decoration: BoxDecoration(
                color: i == counts.length - 1
                    ? RhythmColors.inkMuted
                    : RhythmColors.accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
