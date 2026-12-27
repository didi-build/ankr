// "Can you be there at 9 instead?" while the get-ready list runs (ADR 0046): one time to move, and
// what it does to leaving and to how far ahead you are, before it is set. It changes this list only:
// the usual time in My rhythm stays.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../core/local_time.dart';
import '../../core/routines.dart' show ReadyAim;
import '../../theme/rhythm.dart';
import '../../ui/edit_sheets.dart';
import '../../ui/rhythm_button.dart';
import '../../ui/time_stepper.dart';
import '../../view/format.dart';
import '../../view/get_ready.dart';
import '../../view/time_steps.dart';

/// The minutes [run]'s time moves by, or null when closed without setting one.
Future<int?> showRetimeSheet(
  BuildContext context, {
  required ReadyRun run,
  required int now,
  required String zone,
}) => showEditSheet<int>(
  context,
  (choose) => _RetimeSheet(run: run, now: now, zone: zone, choose: choose),
);

class _RetimeSheet extends StatefulWidget {
  const _RetimeSheet({
    required this.run,
    required this.now,
    required this.zone,
    required this.choose,
  });

  final ReadyRun run;
  final int now;
  final String zone;
  final ValueChanged<int?> choose;

  @override
  State<_RetimeSheet> createState() => _RetimeSheetState();
}

class _RetimeSheetState extends State<_RetimeSheet> {
  late final int _was = _minutes(widget.run.startAt);
  late int _pick = _was;

  int _minutes(int at) {
    final here = localParts(at, widget.zone);
    return here.hour * 60 + here.minute;
  }

  String get _title => switch (widget.run.aim) {
    ReadyAim.ready => 'Ready by',
    ReadyAim.there => 'Be there by',
    null => widget.run.name,
  };

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final moved = run.retimed(_pick - _was);
    final view = GetReadyView(moved, widget.now);
    final leaveAt = moved.leaveAt;
    return EditSheet<int>(
      title: _title,
      sub: run.oneTime || run.aim != null
          ? 'Today'
          : 'Today only · your usual time stays',
      choose: widget.choose,
      builder: (close) => [
        const SizedBox(height: 6),
        TimeStepper(
          minutes: _pick,
          steps: TimeSteps.soon(now: _minutes(widget.now)),
          onChange: (minutes) => setState(() => _pick = minutes),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            [
              if (leaveAt != null)
                'Leave by ${clockTime(leaveAt, widget.zone)}',
              view.paceLabel,
            ].join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: view.behind
                  ? RhythmColors.danger
                  : RhythmColors.accentText,
              fontFeatures: RhythmType.tabular,
            ),
          ),
        ),
        const SizedBox(height: 16),
        RhythmButton(
          label: 'Set the time',
          variant: RhythmButtonVariant.accent,
          size: RhythmButtonSize.xl,
          full: true,
          onPressed: () => close(_pick - _was),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
