// My rhythm's lists (components/settings-list): white sections of rows, values as chips, a
// footnote under each section. Rows are drawn as they are given; the screen decides which show.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'chip.dart';
import 'press.dart';

/// A white section. With no [title], the first row is the title (a [SettingsSwitchRow] with
/// `title`). Rows after the first get a hairline above them.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    this.title,
    this.lede,
    this.footnote,
    required this.rows,
  });

  /// The small uppercase heading.
  final String? title;

  /// A line in the accent's text colour under the heading.
  final String? lede;
  final String? footnote;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, title == null ? 8 : 14, 16, 6),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(title.toUpperCase(), style: RhythmType.kick),
            ),
          if (lede case final lede?)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                lede,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.accentSoftText,
                ),
              ),
            ),
          for (final (i, row) in rows.indexed)
            i == 0 || row is SettingsGrantLine
                ? row
                : DecoratedBox(
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: RhythmColors.lineSoft),
                      ),
                    ),
                    child: row,
                  ),
          if (footnote case final footnote?)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 10),
              child: Text(
                footnote,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 13,
                  height: 1.45,
                  color: RhythmColors.inkMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _label = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  fontWeight: FontWeight.w600,
  color: RhythmColors.ink,
);

/// A row: label on the left, its control on the right.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.trailing,
    this.hint,
    this.mark,
    this.minHeight = 48,
    this.title = false,
    this.nested = false,
  });

  final String label;
  final String? hint;
  final Widget? mark;
  final Widget trailing;
  final double minHeight;
  final bool title;
  final bool nested;

  @override
  Widget build(BuildContext context) {
    final labelStyle = title
        ? _label.copyWith(fontSize: 17, fontWeight: FontWeight.w800)
        : _label;
    final hint = this.hint;
    final name = Text(label, style: labelStyle);
    final head = mark == null
        ? name
        : Row(
            spacing: 8,
            children: [
              Flexible(child: name),
              ?mark,
            ],
          );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: EdgeInsets.only(
          left: nested ? 14 : 0,
          top: hint == null ? 0 : 8,
          bottom: hint == null ? 0 : 8,
        ),
        child: Row(
          children: [
            Expanded(
              child: hint == null
                  ? head
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        head,
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          style: const TextStyle(
                            fontFamily: RhythmType.family,
                            fontSize: 12.5,
                            height: 1.4,
                            color: RhythmColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

/// A setting shown as its value in a chip.
class SettingsValueRow extends StatelessWidget {
  const SettingsValueRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    trailing: RhythmChip(value, size: ChipSize.value),
  );
}

/// A setting shown as its value in the accent colour, which a tap changes (a sound, picked from
/// the phone's list).
class SettingsPickRow extends StatelessWidget {
  const SettingsPickRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$label, $value. Change',
    child: _Row(
      label: label,
      // A sound's name can be long: one line, cut with "…".
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: RhythmColors.accentText,
          ),
        ),
      ),
    ),
  );
}

/// A setting shown as quiet text on the right, such as a sound's name.
class SettingsTextRow extends StatelessWidget {
  const SettingsTextRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    trailing: Text(
      value,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: RhythmColors.inkMuted,
      ),
    ),
  );
}

/// A small grey line under a switch whose permission is missing, with the way to grant it
/// (components/settings-list SettingsGrantLine).
class SettingsGrantLine extends StatelessWidget {
  const SettingsGrantLine({
    super.key,
    required this.text,
    this.action = 'Grant permission',
    this.onAction,
  });

  /// "Android isn’t letting Ankr show notifications."
  final String text;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(top: 0, bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: RhythmColors.ground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        spacing: 8,
        children: [
          const RhythmIcon(
            RhythmIcons.info,
            size: 15,
            color: RhythmColors.inkMuted,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                text,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 12.5,
                  height: 1.35,
                  color: Color(0xFF3D3D39),
                ),
              ),
            ),
          ),
          Press(
            onTap: onAction,
            label: action,
            child: SizedBox(
              height: 32,
              child: Center(
                child: Text(
                  action,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: RhythmColors.accentText,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A row that goes somewhere or starts something, with a chevron.
class SettingsLinkRow extends StatelessWidget {
  const SettingsLinkRow({
    super.key,
    required this.label,
    this.value,
    this.hint,
    this.mark,
    this.onTap,
  });

  final String label;

  /// Quiet text before the chevron.
  final String? value;
  final String? hint;

  /// A small sign after the label.
  final Widget? mark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: _Row(
      label: label,
      hint: hint,
      mark: mark,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (value case final value?)
            Text(
              value,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: RhythmColors.inkMuted,
              ),
            ),
          const RhythmIcon(
            RhythmIcons.chevronRight,
            size: 16,
            color: RhythmColors.inkMuted,
          ),
        ],
      ),
    ),
  );
}

/// A setting changed in steps with − and +. At an end of its range, that button does nothing.
class SettingsStepperRow extends StatelessWidget {
  const SettingsStepperRow({
    super.key,
    required this.label,
    required this.value,
    this.atLeast = false,
    this.atMost = false,
    this.onLess,
    this.onMore,
  });

  final String label;
  final String value;
  final bool atLeast;
  final bool atMost;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    minHeight: 56,
    trailing: StepperControl(
      label: label,
      value: value,
      onLess: atLeast ? null : onLess,
      onMore: atMost ? null : onMore,
    ),
  );
}

/// A value between − and +; null turns a side off.
class StepperControl extends StatelessWidget {
  const StepperControl({
    super.key,
    required this.label,
    required this.value,
    this.onLess,
    this.onMore,
  });

  final String label;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      StepButton(sign: '−', label: 'Less: $label', onTap: onLess),
      const SizedBox(width: 4),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 54),
        child: Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: RhythmColors.ink,
            fontFeatures: RhythmType.tabular,
          ),
        ),
      ),
      const SizedBox(width: 4),
      StepButton(sign: '+', label: 'More: $label', onTap: onMore),
    ],
  );
}

class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.sign,
    required this.label,
    this.onTap,
  });

  final String sign;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      enabled: onTap != null,
      child: Press(
        onTap: onTap,
        label: label,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: RhythmColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: RhythmColors.line),
          ),
          alignment: Alignment.center,
          child: Text(
            sign,
            style: TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: onTap == null ? RhythmColors.rail : RhythmColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// An on/off setting. [title] makes it the section's title; [nested] indents it under the switch
/// it belongs to.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.label,
    required this.on,
    this.hint,
    this.title = false,
    this.nested = false,
    this.onToggle,
  });

  final String label;
  final bool on;
  final String? hint;
  final bool title;
  final bool nested;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) => _Row(
    label: label,
    hint: hint,
    title: title,
    nested: nested,
    minHeight: title && hint != null ? 70 : 52,
    trailing: RhythmToggle(label: label, on: on, onToggle: onToggle),
  );
}

/// Rhythm's switch: the accent when on, its knob gliding across.
class RhythmToggle extends StatelessWidget {
  const RhythmToggle({
    super.key,
    required this.label,
    required this.on,
    this.onToggle,
  });

  final String label;
  final bool on;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      toggled: on,
      label: label,
      onTap: onToggle,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        child: AnimatedContainer(
          duration: still ? Duration.zero : const Duration(milliseconds: 200),
          width: 52,
          height: 30,
          decoration: BoxDecoration(
            color: on ? RhythmColors.accent : RhythmColors.rail,
            borderRadius: BorderRadius.circular(15),
          ),
          child: AnimatedAlign(
            duration: still ? Duration.zero : const Duration(milliseconds: 220),
            curve: RhythmCurves.easeMove,
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.all(3),
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: Color(0xFFFFFFFF),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x40000000),
                    offset: Offset(0, 1),
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
