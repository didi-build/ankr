// Delete at the foot of where something is edited, in two taps (Didi, 2026-12-24): quiet grey words until the
// first tap turns them into a red "Tap again to delete"; the second deletes. Left alone they calm
// down again. Muted red is for deleting only.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class TwoTapDelete extends StatefulWidget {
  const TwoTapDelete({
    super.key,
    required this.label,
    this.text,
    this.again = 'Tap again to delete',
    required this.onDelete,
  });

  /// "Delete lunch"
  final String label;

  /// Fewer words on screen, where [label] doesn't fit.
  final String? text;

  /// What it says between the two taps.
  final String again;
  final VoidCallback onDelete;

  /// How long it waits for the second tap.
  static const calmAfter = Duration(seconds: 4);

  @override
  State<TwoTapDelete> createState() => _TwoTapDeleteState();
}

class _TwoTapDeleteState extends State<TwoTapDelete> {
  Timer? _calm;
  bool _armed = false;

  void _tap() {
    _calm?.cancel();
    if (_armed) {
      setState(() => _armed = false);
      widget.onDelete();
      return;
    }
    setState(() => _armed = true);
    _calm = Timer(TwoTapDelete.calmAfter, () {
      if (mounted) setState(() => _armed = false);
    });
  }

  @override
  void dispose() {
    _calm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: _armed,
      child: Press(
        onTap: _tap,
        label: _armed ? widget.again : widget.label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            heightFactor: 1,
            child: ExcludeSemantics(
              child: Text(
                _armed ? widget.again : widget.text ?? widget.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 15,
                  fontWeight: _armed ? FontWeight.w800 : FontWeight.w600,
                  color: _armed ? RhythmColors.danger : RhythmColors.inkMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
