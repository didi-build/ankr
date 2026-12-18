// Rhythm's press feedback for anything tappable that isn't a button (`.r-press`): scales to 0.97
// while held.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
  });

  final VoidCallback? onTap;
  final Widget child;

  /// What a screen reader says for it.
  final String? label;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: _down ? RhythmPress.scale : 1,
          duration: RhythmPress.duration,
          curve: RhythmCurves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}
