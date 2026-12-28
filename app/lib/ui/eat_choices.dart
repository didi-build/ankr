// "When will you eat?" as it is asked everywhere (ADR 0047): the three answers, one filled, each with
// what it does to the time, and the time to eat, or to pack it, between − and + under the one picked.

import 'package:flutter/widgets.dart';

import '../alarms/phone_ready.dart' show EatWay;
import '../theme/rhythm.dart';
import '../view/eating.dart';
import 'press.dart';
import 'settings_list.dart' show StepperControl;
import 'setup_page.dart';

class EatChoices extends StatelessWidget {
  const EatChoices({
    super.key,
    required this.way,
    required this.times,
    required this.lineOf,
    required this.onWay,
    required this.onMinutes,
    this.later = 'I’ll decide later',
    this.quiet = RhythmColors.surface,
  });

  final EatWay way;

  /// How long eating and packing take.
  final FoodTimes times;

  /// What an answer does to the time ("~20 min", "3 min behind"); empty for nothing to say.
  final String Function(EatWay way) lineOf;
  final ValueChanged<EatWay> onWay;

  /// − or + five minutes on the answer picked.
  final ValueChanged<int> onMinutes;
  final String later;

  /// Behind the answers not picked.
  final Color quiet;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final w in EatWay.values)
        Padding(padding: const EdgeInsets.only(bottom: 6), child: _answer(w)),
      ?switch (way) {
        EatWay.before => _time('Time to eat'),
        EatWay.bring => _time('Time to pack'),
        EatWay.later => null,
      },
    ],
  );

  Widget _time(String label) {
    final minutes = times.of(way);
    final (least, most) = FoodTimes.range;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: setupLabel.copyWith(color: RhythmColors.accentSoftText),
          ),
        ),
        StepperControl(
          label: label,
          value: '$minutes min',
          onLess: minutes <= least ? null : () => onMinutes(-5),
          onMore: minutes >= most ? null : () => onMinutes(5),
        ),
      ],
    );
  }

  Widget _answer(EatWay w) {
    final on = w == way;
    final color = on ? RhythmColors.surface : RhythmColors.ink;
    final label = wayLabel(w, later: later);
    final line = lineOf(w);
    return Semantics(
      selected: on,
      child: Press(
        onTap: () => onWay(w),
        label: line.isEmpty ? label : '$label, $line',
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: on ? RhythmColors.accentText : quiet,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(label, style: setupStrong.copyWith(color: color)),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(line, style: setupSmall.copyWith(color: color)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
