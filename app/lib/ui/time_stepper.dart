// A big time between − and +, on the sheets that ask for one (ADR 0042, 0046). A tap on the time
// itself opens the clock, for one the steps don't land on.

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay, showTimePicker;

import '../theme/rhythm.dart';
import '../view/format.dart';
import '../view/time_steps.dart';
import 'press.dart';

class TimeStepper extends StatelessWidget {
  const TimeStepper({
    super.key,
    required this.minutes,
    required this.steps,
    required this.onChange,
  });

  /// After midnight.
  final int minutes;
  final TimeSteps steps;
  final ValueChanged<int> onChange;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null || !context.mounted) return;
    onChange(steps.fit(picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final (:time, :period) = minuteAsClock(minutes);
    return Row(
      children: [
        _Stepper(
          icon: '−',
          label: 'Earlier',
          onTap: () => onChange(steps.earlier(minutes)),
        ),
        Expanded(
          child: Press(
            onTap: () => _pickTime(context),
            label: '$time $period. Pick another time',
            child: ExcludeSemantics(
              child: Text.rich(
                TextSpan(
                  text: time,
                  children: [
                    TextSpan(
                      text: ' $period',
                      style: const TextStyle(fontSize: 20, letterSpacing: 0),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 52,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 52 * -0.03,
                  color: RhythmColors.ink,
                  fontFeatures: RhythmType.tabular,
                ),
              ),
            ),
          ),
        ),
        _Stepper(
          icon: '+',
          label: 'Later',
          onTap: () => onChange(steps.later(minutes)),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: SizedBox.square(
      dimension: 56,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: RhythmColors.ground,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: ExcludeSemantics(
            child: Text(
              icon,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 26,
                height: 1,
                fontWeight: FontWeight.w600,
                color: RhythmColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
