// The sheet that changes just the next one of something weekly (ADR 0049, 0050): skip it, or pick
// another time for that date; once changed, put it back as usual. It answers what was chosen, once
// it is away.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/next_one.dart';
import 'any_time_sheet.dart' show ChoiceRow;
import 'edit_sheets.dart';
import 'rhythm_button.dart';
import 'time_stepper.dart';

Future<OneDay?> showNextOneSheet(BuildContext context, NextOneSheet view) =>
    showEditSheet<OneDay>(
      context,
      (choose) => _NextOneSheet(view: view, choose: choose),
    );

class _NextOneSheet extends StatefulWidget {
  const _NextOneSheet({required this.view, required this.choose});

  final NextOneSheet view;
  final ValueChanged<OneDay?> choose;

  @override
  State<_NextOneSheet> createState() => _NextOneSheetState();
}

class _NextOneSheetState extends State<_NextOneSheet> {
  /// The time being picked; null on the first step.
  int? _pick;

  NextOneSheet get _view => widget.view;

  @override
  Widget build(BuildContext context) => EditSheet<OneDay>(
    title: _view.name,
    sub: _pick == null ? _view.when : '${_view.when} · what time?',
    choose: widget.choose,
    builder: (close) => switch (_pick) {
      null => _ways(close),
      final pick => _time(pick, close),
    },
  );

  List<Widget> _ways(ValueChanged<OneDay> close) {
    final next = _view.next;
    return [
      if (next.skipped || next.moved)
        _way(
          title: next.skipped ? 'Bring it back' : 'Back to the usual time',
          line: _view.usualLine,
          onTap: () => close(const AsUsual()),
        ),
      if (_view.times.any)
        _way(
          title: 'Change the time',
          line: next.moved ? 'Just that day' : _view.usualLine,
          onTap: () => setState(() => _pick = _view.times.fit(next.minutes)),
        ),
      if (!next.skipped)
        _way(
          title: 'Skip it',
          line: _view.skipLine,
          onTap: () => close(const SkipIt()),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
        child: Text(_view.foot, textAlign: TextAlign.center, style: _quiet),
      ),
    ];
  }

  Widget _way({
    required String title,
    required String line,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ChoiceRow(
      title: title,
      line: line,
      color: RhythmColors.ground,
      onTap: onTap,
    ),
  );

  List<Widget> _time(int pick, ValueChanged<OneDay> close) => [
    const SizedBox(height: 6),
    TimeStepper(
      minutes: pick,
      steps: _view.times,
      onChange: (minutes) => setState(() => _pick = minutes),
    ),
    const SizedBox(height: 12),
    Semantics(
      liveRegion: true,
      child: Text(
        _view.moveLine(pick),
        textAlign: TextAlign.center,
        style: _quiet.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: RhythmColors.accentText,
        ),
      ),
    ),
    const SizedBox(height: 16),
    RhythmButton(
      label: _view.moveAction,
      variant: RhythmButtonVariant.accent,
      size: RhythmButtonSize.xl,
      full: true,
      onPressed: () => close(MoveIt(pick)),
    ),
    const SizedBox(height: 10),
    Text(_view.foot, textAlign: TextAlign.center, style: _quiet),
    const SizedBox(height: 8),
  ];
}

const _quiet = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  height: 1.4,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
  fontFeatures: RhythmType.tabular,
);
