// "Edit" on an opened log (Today's pager, Looking back's day card): a pencil and the word, since
// three dots alone went unseen (Didi, 2026-12-24).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'press.dart';

class EditPill extends StatelessWidget {
  const EditPill({
    super.key,
    required this.what,
    required this.onTap,
    this.color = RhythmColors.ground,
  });

  /// The log's name, for a screen reader: "Edit Lunch".
  final String what;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'Edit $what',
    child: SizedBox(
      height: 44,
      child: Center(
        widthFactor: 1,
        child: Container(
          height: 34,
          padding: const EdgeInsets.fromLTRB(11, 0, 14, 0),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(17),
          ),
          child: const ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                RhythmIcon(RhythmIcons.pencil, size: 16),
                Text(
                  'Edit',
                  style: TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: RhythmColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
