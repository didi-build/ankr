// "+ Add a step" on the live list (ADR 0048): something thought of along the way. Its name, its rough
// minutes, and how far ahead or behind it leaves you, before it is added. For this list only.

import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../alarms/phone_ready.dart';
import '../../core/routines.dart' show nameLength, taskMinutesRange;
import '../../theme/rhythm.dart';
import '../../ui/edit_sheets.dart';
import '../../ui/rhythm_button.dart';
import '../../ui/settings_list.dart' show StepperControl;
import '../../ui/setup_page.dart';
import '../../view/get_ready.dart';

typedef AddedStep = ({String name, int minutes});

/// The step to add to [run], or null when closed without one.
Future<AddedStep?> showAddStepSheet(
  BuildContext context, {
  required ReadyRun run,
  required int now,
}) => showEditSheet<AddedStep>(
  context,
  (choose) => _AddStepSheet(run: run, now: now, choose: choose),
);

class _AddStepSheet extends StatefulWidget {
  const _AddStepSheet({
    required this.run,
    required this.now,
    required this.choose,
  });

  final ReadyRun run;
  final int now;
  final ValueChanged<AddedStep?> choose;

  @override
  State<_AddStepSheet> createState() => _AddStepSheetState();
}

class _AddStepSheetState extends State<_AddStepSheet> {
  final _name = TextEditingController();
  int _minutes = 5;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// One minute at a time up to 5, then in fives: what comes up along the way is often quick.
  void _less() => setState(() => _minutes -= _minutes <= 5 ? 1 : 5);
  void _more() => setState(() => _minutes += _minutes < 5 ? 1 : 5);

  @override
  Widget build(BuildContext context) {
    final (least, most) = taskMinutesRange;
    final pace = GetReadyView(widget.run, widget.now).paceWithStep(_minutes);
    return EditSheet<AddedStep>(
      title: 'Add a step',
      sub: 'Just for this list',
      choose: widget.choose,
      builder: (close) => [
        const SizedBox(height: 6),
        _field(),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(child: Text('Takes about', style: setupLabel)),
            StepperControl(
              label: 'Takes about',
              value: '$_minutes min',
              onLess: _minutes <= least ? null : _less,
              onMore: _minutes >= most ? null : _more,
            ),
          ],
        ),
        if (widget.run.countdown) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              'With this, ${paceWords(pace)}',
              style: setupLabel.copyWith(
                color: pace < 0 ? RhythmColors.danger : RhythmColors.accentText,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (context, value, _) {
            final name = value.text.trim();
            return RhythmButton(
              label: 'Add',
              variant: RhythmButtonVariant.accent,
              size: RhythmButtonSize.xl,
              full: true,
              onPressed: name.isEmpty
                  ? null
                  : () => close((name: name, minutes: _minutes)),
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _field() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: RhythmColors.accent, width: 2),
    ),
    child: Semantics(
      label: 'What is it?',
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _name,
          autofocus: true,
          maxLength: nameLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          cursorColor: RhythmColors.accentText,
          style: setupStrong,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            counterText: '',
            hintText: 'What is it?',
            hintStyle: setupStrong.copyWith(color: RhythmColors.inkMuted),
          ),
        ),
      ),
    ),
  );
}
