// Looking back › Trends for a commitment (board screen 7, ADR 0031): how often you got there on
// time this week, and how long getting ready really takes against your ~times, with the one
// ~time most worth changing. Gentle: a late day is a pale red mark, not a score.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/routine_history.dart';
import 'rhythm_button.dart';

const _late = Color(0xFFC2564A);
const _gold = Color(0xFFB09C00);

const _label = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 12,
  fontWeight: FontWeight.w600,
  letterSpacing: 12 * 0.06,
  color: RhythmColors.inkMuted,
);
const _big = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 24,
  height: 1.1,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);
const _row = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

class RoutineTrendView extends StatelessWidget {
  const RoutineTrendView({super.key, required this.trend, this.onChange});

  final CommitmentTrend trend;

  /// "Change … to ~N min": the suggested task's new minutes.
  final void Function(String taskId, int minutes)? onChange;

  @override
  Widget build(BuildContext context) {
    final t = trend;
    final onTime = t.onTime.where((ok) => ok).length;
    final suggest = t.suggest;
    final longest = t.tasks.fold(
      10,
      (m, task) =>
          [m, task.planned, task.real ?? 0].reduce((a, b) => a > b ? a : b),
    );
    return Column(
      children: [
        if (t.onTime.isNotEmpty)
          _Tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${t.name.toUpperCase()} THIS WEEK', style: _label),
                const SizedBox(height: 6),
                Text('On time $onTime of ${t.onTime.length}', style: _big),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (i, ok) in t.onTime.indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: ok ? RhythmColors.accent : _late,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        if (t.realTotal case final real?) ...[
          const SizedBox(height: 10),
          _Tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('GETTING READY REALLY TAKES', style: _label),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    text: real,
                    style: _big,
                    children: [
                      TextSpan(
                        text: '  you plan ${t.plannedTotal}',
                        style: _row.copyWith(color: RhythmColors.inkMuted),
                      ),
                    ],
                  ),
                ),
                for (final task in t.tasks) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: Text(task.name, style: _row)),
                      Text(
                        task.real == null
                            ? 'plan ${task.planned}'
                            : '${task.real} min · plan ${task.planned}',
                        style:
                            task.real != null && task.real! - task.planned >= 2
                            ? _row.copyWith(
                                color: _gold,
                                fontWeight: FontWeight.w800,
                              )
                            : _row.copyWith(color: RhythmColors.inkMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _Bar(
                    real: task.real == null ? null : task.real! / longest,
                    plan: task.planned / longest,
                  ),
                ],
                if (suggest != null && onChange != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    '${suggest.name} usually takes ${suggest.real} min, not ~${suggest.planned}.',
                    style: _row.copyWith(color: RhythmColors.inkMuted),
                  ),
                  const SizedBox(height: 8),
                  RhythmButton(
                    label: 'Change to ~${suggest.real} min',
                    variant: RhythmButtonVariant.outline,
                    full: true,
                    onPressed: () => onChange!(suggest.id, suggest.real!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The real time as a sea bar, the plan as a tick across it.
class _Bar extends StatelessWidget {
  const _Bar({required this.real, required this.plan});

  final double? real;
  final double plan;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        height: 12,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 3,
              height: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: RhythmColors.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (real case final real?)
              Positioned(
                left: 0,
                top: 3,
                height: 6,
                width: box.maxWidth * real.clamp(0, 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: RhythmColors.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            Positioned(
              left: (box.maxWidth * plan.clamp(0, 1) - 1).clamp(
                0,
                box.maxWidth - 2,
              ),
              top: 0,
              width: 2,
              height: 12,
              child: const ColoredBox(color: RhythmColors.onAccent),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}
