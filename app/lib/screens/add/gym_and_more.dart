// The + button's other side (ADR 0042): what isn't food. Each commitment and each shared routine
// with where it stands today, and "Something else…", which turns into a box to name it in. On top, "Get ready now" (ADR 0044). Under
// "Coming up", somewhere to be on another day (ADR 0043). Draws what it is given; AddPage opens the sheet for what is picked.

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../core/routines.dart' show nameLength;
import '../../theme/rhythm.dart';
import '../../ui/any_time_sheet.dart' show ChoiceRow;
import '../../ui/press.dart';
import '../../ui/rhythm_button.dart';
import '../../ui/routine_timeline.dart' show CommitmentFlag;
import '../../view/ready_now.dart' show quickMinutes;
import '../settings/task_list.dart' show SharedMark;

typedef AnyTimeOption = ({
  String name,
  String line,

  /// A routine on its own, rather than somewhere to be.
  bool routine,
  VoidCallback onPick,
});

class GymAndMore extends StatefulWidget {
  const GymAndMore({
    super.key,
    required this.options,
    required this.onName,
    this.onComing,
    this.onReadyNow,
  });

  final List<AnyTimeOption> options;

  /// "Something else", named.
  final ValueChanged<String> onName;

  /// "Be somewhere on time".
  final VoidCallback? onComing;

  /// "Get ready now", with how many minutes there are; null leaves it out.
  final ValueChanged<int>? onReadyNow;

  @override
  State<GymAndMore> createState() => _GymAndMoreState();
}

class _GymAndMoreState extends State<GymAndMore> {
  final _name = TextEditingController();
  bool _naming = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    FocusScope.of(context).unfocus();
    widget.onName(name[0].toUpperCase() + name.substring(1));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(8, 0, 8, 18),
        child: Text(
          'What are you up to?',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 32,
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: 32 * -0.02,
            color: RhythmColors.ink,
          ),
        ),
      ),
      if (widget.onReadyNow case final start?) _ReadyNowCard(onPick: start),
      for (final o in widget.options)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ChoiceRow(
            title: o.name,
            line: o.line,
            leading: o.routine ? const SharedMark() : const CommitmentFlag(),
            onTap: o.onPick,
          ),
        ),
      if (_naming) _box() else _else(),
      const Padding(
        padding: EdgeInsets.fromLTRB(8, 28, 8, 12),
        child: Text(
          'Coming up',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 20,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: RhythmColors.ink,
          ),
        ),
      ),
      ChoiceRow(
        title: 'Be somewhere on time',
        line: 'Once, on any day, with an alarm',
        leading: const ClockMark(),
        onTap: () => widget.onComing?.call(),
      ),
    ],
  );

  Widget _else() => Press(
    onTap: () => setState(() => _naming = true),
    label: 'Something else',
    child: Container(
      height: 56,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: RhythmColors.lineSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const ExcludeSemantics(
        child: Text(
          'Something else…',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: RhythmColors.accentText,
          ),
        ),
      ),
    ),
  );

  Widget _box() => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ExcludeSemantics(
          child: Text(
            'What is it?',
            style: TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: RhythmColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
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
                cursorColor: RhythmColors.accentText,
                onSubmitted: (_) => _next(),
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: RhythmColors.ink,
                ),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  counterText: '',
                  hintText: 'A walk, a friend, an errand',
                  hintStyle: TextStyle(color: RhythmColors.inkMuted),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        RhythmButton(
          label: 'Next',
          variant: RhythmButtonVariant.accent,
          size: RhythmButtonSize.lg,
          full: true,
          onPressed: _next,
        ),
      ],
    ),
  );
}

/// "Get ready now" (ADR 0044): on top and tinted, since it is for when there is no time to look for it.
class _ReadyNowCard extends StatelessWidget {
  const _ReadyNowCard({required this.onPick});

  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: RhythmColors.accentSoft,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Get ready now',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w800,
            color: RhythmColors.ink,
          ),
        ),
        const Text(
          'Your list starts right away. How long do you have?',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: RhythmColors.accentSoftText,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 8,
          children: [
            for (final m in quickMinutes)
              Expanded(
                child: Press(
                  onTap: () => onPick(m),
                  label: 'Get ready now, $m minutes',
                  child: ExcludeSemantics(child: _quick(m)),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  static Widget _quick(int minutes) => Container(
    height: 56,
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$minutes',
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 20,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: RhythmColors.ink,
            fontFeatures: RhythmType.tabular,
          ),
        ),
        const Text(
          'min',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: RhythmColors.ink,
          ),
        ),
      ],
    ),
  );
}

/// A small clock, for something at a set time.
class ClockMark extends StatelessWidget {
  const ClockMark({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 20,
    child: CustomPaint(painter: _Clock()),
  );
}

class _Clock extends CustomPainter {
  const _Clock();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = RhythmColors.accentText
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final middle = size.center(Offset.zero);
    canvas
      ..drawCircle(middle, size.width / 2 - 1.5, line)
      ..drawPath(
        Path()
          ..moveTo(middle.dx, middle.dy - 4.5)
          ..lineTo(middle.dx, middle.dy)
          ..lineTo(middle.dx + 3, middle.dy + 2.5),
        line,
      );
  }

  @override
  bool shouldRepaint(_Clock old) => false;
}
