// "Change" beside the meal on the live list (ADR 0047): when to eat, with how far ahead or behind each
// answer leaves you. Putting it off says no number, so that not eating never looks like the quickest.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../theme/rhythm.dart';
import '../../ui/eat_choices.dart';
import '../../ui/edit_sheets.dart';
import '../../ui/rhythm_button.dart';
import '../../view/eating.dart';
import '../../view/get_ready.dart';

typedef EatAnswer = ({EatWay way, int minutes});

/// The answer for [meal] on [run], or null when closed without one.
Future<EatAnswer?> showEatSheet(
  BuildContext context, {
  required ReadyRun run,
  required Meal meal,
  required int now,
}) => showEditSheet<EatAnswer>(
  context,
  (choose) => _EatSheet(run: run, meal: meal, now: now, choose: choose),
);

class _EatSheet extends StatefulWidget {
  const _EatSheet({
    required this.run,
    required this.meal,
    required this.now,
    required this.choose,
  });

  final ReadyRun run;
  final Meal meal;
  final int now;
  final ValueChanged<EatAnswer?> choose;

  @override
  State<_EatSheet> createState() => _EatSheetState();
}

class _EatSheetState extends State<_EatSheet> {
  late EatWay _way = wayOf(widget.run);
  late int _minutes =
      widget.run.openTasks
          .where((t) => t.id == eatStepId)
          .firstOrNull
          ?.minutes ??
      usualEatMinutes;

  @override
  Widget build(BuildContext context) {
    final view = GetReadyView(widget.run, widget.now);
    return EditSheet<EatAnswer>(
      title: 'When will you eat?',
      sub: '${view.bigMinutes} ${view.bigUnit}',
      choose: widget.choose,
      builder: (close) => [
        const SizedBox(height: 6),
        EatChoices(
          way: _way,
          minutes: _minutes,
          quiet: RhythmColors.ground,
          lineOf: (way) => way == EatWay.later
              ? ''
              : paceWords(view.paceWithFood(minutesOf(way, _minutes))),
          onWay: (way) => setState(() => _way = way),
          onMinutes: (by) => setState(() => _minutes += by),
        ),
        const SizedBox(height: 12),
        RhythmButton(
          label: 'Set',
          variant: RhythmButtonVariant.accent,
          size: RhythmButtonSize.xl,
          full: true,
          onPressed: () => close((way: _way, minutes: _minutes)),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
