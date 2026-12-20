// Looking back (screens/days/DaysScreen.tsx): each day's logs and routine (Week), or the week's
// rhythm as trends, under one headline and a Week / Trends switch ("Photos" became "Week" with
// the commitments, ADR 0031). While the days are on their way, the
// list shows placeholder day cards that the data replaces in place (ADR 0023).

import 'package:flutter/widgets.dart';

import '../../shell/nav_bar.dart';
import '../../theme/rhythm.dart';
import '../../ui/pull_refresh.dart';
import '../../ui/segmented.dart';
import '../../ui/skeleton.dart';
import '../../ui/trend_summary.dart';
import '../../ui/week_dots.dart';
import '../../view/days.dart';

enum DaysTab {
  photos('Week'),
  trends('Trends');

  const DaysTab(this.label);
  final String label;
}

class DaysScreen extends StatelessWidget {
  const DaysScreen({
    super.key,
    required this.tab,
    this.week = const [],
    this.summary,
    this.photos,
    this.routineTrend,
    this.loading = false,
    this.onTab,
    this.onRefresh,
  });

  final DaysTab tab;
  final List<WeekDay> week;
  final TrendSummary? summary;

  /// What the Week tab shows.
  final Widget? photos;

  /// A commitment's trends, above the food's (Trends).
  final Widget? routineTrend;
  final bool loading;
  final ValueChanged<DaysTab>? onTab;

  /// Pull to refresh.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final summary = this.summary;
    return ColoredBox(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(24, top + 54, 24, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Looking back', style: RhythmType.headline),
                const SizedBox(height: 14),
                Segmented(
                  options: (DaysTab.photos.label, DaysTab.trends.label),
                  value: tab.label,
                  onChanged: (label) => onTab?.call(
                    DaysTab.values.firstWhere((t) => t.label == label),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: PullRefresh(
              onRefresh: onRefresh,
              child: ListView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  16,
                  2,
                  16,
                  20 + navBarHeight + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  if (loading)
                    const _Placeholder()
                  else if (tab == DaysTab.photos)
                    ?photos
                  else ...[
                    if (routineTrend case final trend?) ...[
                      trend,
                      const SizedBox(height: 10),
                    ],
                    WeekDots(days: week),
                    const SizedBox(height: 10),
                    if (summary != null) TrendSummaryView(summary: summary),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Three day cards as shapes: a label, the track line and a few logs on it.
class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    Widget card() => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Skeleton(width: 88, height: 16),
              Skeleton(width: 120, height: 11),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 148,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    top: 71,
                    height: 2,
                    child: ColoredBox(color: RhythmColors.line),
                  ),
                  for (final share in [0.08, 0.36, 0.66])
                    Positioned(
                      left: box.maxWidth * share,
                      top: 4,
                      child: const Skeleton(width: 34, height: 34, radius: 9),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Skeleton(width: 120, height: 11),
        ],
      ),
    );
    return ExcludeSemantics(child: Column(children: [card(), card(), card()]));
  }
}
