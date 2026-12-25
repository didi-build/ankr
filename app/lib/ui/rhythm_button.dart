// Rhythm's buttons: pills (components/button/Button.css). Ink for the main step when the accent is
// taken, outline for the second choice, accent for a main step, quiet for "Not now". Pressing
// scales to 0.97 (`.r-press`).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

enum RhythmButtonVariant { ink, outline, accent, quiet }

/// sm is the timeline's "Log food" (`.r-tl-log`: 40 px, 14 px type).
enum RhythmButtonSize { sm, md, lg, xl }

class RhythmButton extends StatefulWidget {
  const RhythmButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = RhythmButtonVariant.ink,
    this.size = RhythmButtonSize.md,
    this.full = false,
    this.leading,
  });

  final String label;

  /// Null shows the button disabled (35% opacity).
  final VoidCallback? onPressed;
  final RhythmButtonVariant variant;
  final RhythmButtonSize size;

  /// Fills the width it is given.
  final bool full;

  /// Drawn before the label, 10 px apart.
  final Widget? leading;

  @override
  State<RhythmButton> createState() => _RhythmButtonState();
}

class _RhythmButtonState extends State<RhythmButton> {
  bool _down = false;

  double get _height => switch ((widget.size, widget.variant)) {
    (RhythmButtonSize.xl, RhythmButtonVariant.quiet) => 48,
    (RhythmButtonSize.xl, _) => 56,
    (RhythmButtonSize.lg, _) => 50,
    (RhythmButtonSize.md, _) => 46,
    (RhythmButtonSize.sm, _) => 40,
  };

  double get _fontSize => switch ((widget.size, widget.variant)) {
    (RhythmButtonSize.xl, RhythmButtonVariant.quiet) => 16,
    (RhythmButtonSize.xl, _) => 17,
    (RhythmButtonSize.lg, _) => 16,
    (RhythmButtonSize.md, _) => 15,
    (RhythmButtonSize.sm, _) => 14,
  };

  @override
  Widget build(BuildContext context) {
    final (background, foreground, border) = switch (widget.variant) {
      RhythmButtonVariant.ink => (RhythmColors.ink, RhythmColors.surface, null),
      RhythmButtonVariant.outline => (
        RhythmColors.surface,
        RhythmColors.ink,
        Border.all(color: RhythmColors.line),
      ),
      RhythmButtonVariant.accent => (
        RhythmColors.accent,
        RhythmColors.onAccent,
        null,
      ),
      RhythmButtonVariant.quiet => (null, RhythmColors.ink, null),
    };
    final enabled = widget.onPressed != null;
    final label = Text(
      widget.label,
      style: TextStyle(
        fontFamily: RhythmType.family,
        fontSize: _fontSize,
        fontWeight: widget.variant == RhythmButtonVariant.accent
            ? FontWeight.w800
            : FontWeight.w700,
        color: foreground,
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? RhythmPress.scale : 1,
          duration: RhythmPress.duration,
          curve: RhythmCurves.easeOut,
          child: Opacity(
            opacity: enabled ? 1 : 0.35,
            child: Container(
              height: _height,
              width: widget.full ? double.infinity : null,
              padding: EdgeInsets.symmetric(
                horizontal: widget.size == RhythmButtonSize.sm ? 16 : 22,
              ),
              decoration: BoxDecoration(
                color: background,
                border: border,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: widget.full ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: 10),
                  ],
                  // A long label in a full-width button gets smaller, never cut.
                  if (widget.full)
                    Flexible(
                      child: FittedBox(fit: BoxFit.scaleDown, child: label),
                    )
                  else
                    label,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
