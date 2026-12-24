// Delete in two taps (Didi, 2026-12-24): the first turns the button into a filled "Tap again to
// delete", the second deletes. Left alone it calms down again. Muted red is for deleting only.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'press.dart';

class TwoTapDelete extends StatefulWidget {
  const TwoTapDelete({
    super.key,
    required this.label,
    required this.onDelete,
    this.height = 52,
    this.note,
  });

  /// "Delete this log"
  final String label;
  final VoidCallback onDelete;
  final double height;

  /// What deleting leaves alone, shown under the button between the two taps.
  final String? note;

  /// How long the button waits for the second tap.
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
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final color = _armed ? RhythmColors.surface : RhythmColors.danger;
    final label = _armed ? 'Tap again to delete' : widget.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: _armed,
          child: Press(
            onTap: _tap,
            label: label,
            child: AnimatedContainer(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: RhythmCurves.easeOut,
              constraints: BoxConstraints(minHeight: widget.height),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: _armed
                    ? RhythmColors.danger
                    : RhythmColors.danger.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(widget.height / 2),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  if (!_armed)
                    RhythmIcon(RhythmIcons.trash, size: 18, color: color),
                  Flexible(
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: widget.height < 50 ? 15 : 16,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (widget.note case final note? when _armed)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              note,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: RhythmColors.inkMuted,
              ),
            ),
          ),
      ],
    );
  }
}

/// [TwoTapDelete] under an opened task list, behind a line: takes a gym off one day.
class DeleteFromDay extends StatelessWidget {
  const DeleteFromDay({
    super.key,
    required this.name,
    required this.day,
    required this.onDelete,
  });

  /// "gym"
  final String name;

  /// "today", "Monday"
  final String day;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.only(top: 6),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: RhythmColors.line)),
    ),
    child: TwoTapDelete(
      label: 'Delete $name from $day',
      height: 44,
      note: 'Only this day changes. Your plan and alarms stay set.',
      onDelete: onDelete,
    ),
  );
}
