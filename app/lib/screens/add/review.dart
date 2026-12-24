// Add's review (screens/add/AddScreen.tsx `Review`): the name, "at 3:12 pm ⌄" (a tap opens the
// phone's time picker), the join chip within an hour of the last entry, the photo stack, the note
// (or the joined entry's note, read only), and Save.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/motion.dart';
import '../../ui/orbit_button.dart';
import '../../ui/press.dart';
import '../../ui/review_stack.dart';

/// An entry logged within the last hour that the new photos may join.
typedef RecentEntry = ({String time, String name, bool joined});

class AddReviewView extends StatelessWidget {
  const AddReviewView({
    super.key,
    required this.name,
    required this.stamp,
    required this.photos,
    required this.note,
    required this.saving,
    this.recent,
    this.joinedNote,
    this.onTime,
    this.onToggleJoin,
    this.onRetake,
    this.onAddPhoto,
    this.onSave,
  });

  final String name;

  /// "3:12 pm".
  final String stamp;
  final List<ReviewPhoto> photos;

  /// The note box (not shown while joined).
  final TextEditingController note;
  final bool saving;
  final RecentEntry? recent;

  /// While joined: the joined entry's note, shown as plain text (it is edited from the log itself, ADR 0040).
  final String? joinedNote;
  final VoidCallback? onTime;
  final VoidCallback? onToggleJoin;
  final ValueChanged<int>? onRetake;
  final VoidCallback? onAddPhoto;
  final VoidCallback? onSave;

  static const _chipText = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: RhythmColors.accentSoftText,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final recent = this.recent;
    final joined = recent?.joined ?? false;
    final meal = recent?.name.toLowerCase() ?? '';
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, top + 54, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RhythmEnter.rise(child: Text(name, style: RhythmType.headline)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Press(
                  onTap: onTime,
                  label: 'When you ate: $stamp',
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('at ', style: _TimeText.muted),
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: RhythmColors.accent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Text(stamp, style: _TimeText.value),
                        ),
                        const SizedBox(width: 4),
                        const RhythmIcon(
                          RhythmIcons.chevronDown,
                          size: 14,
                          color: RhythmColors.accent,
                        ),
                      ],
                    ),
                  ),
                ),
                if (recent != null)
                  joined
                      ? Container(
                          height: 28,
                          padding: const EdgeInsets.fromLTRB(11, 0, 5, 0),
                          decoration: BoxDecoration(
                            color: RhythmColors.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const RhythmIcon(
                                RhythmIcons.link,
                                size: 14,
                                color: RhythmColors.accentSoftText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'With ${recent.time} $meal',
                                style: _chipText,
                              ),
                              const SizedBox(width: 8),
                              Press(
                                onTap: onToggleJoin,
                                label:
                                    'Make it separate from ${recent.time} $meal',
                                child: const Padding(
                                  // A bigger tap target than it looks.
                                  padding: EdgeInsets.all(5),
                                  child: SizedBox.square(
                                    dimension: 18,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: RhythmColors.surface,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '×',
                                          style: TextStyle(
                                            fontFamily: RhythmType.family,
                                            fontSize: 14,
                                            height: 1,
                                            fontWeight: FontWeight.w800,
                                            color: RhythmColors.accentSoftText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Press(
                          onTap: onToggleJoin,
                          label: 'Add to ${recent.time} $meal',
                          child: CustomPaint(
                            foregroundPainter: const DashedBorder(
                              color: RhythmColors.accent,
                              radius: 14,
                            ),
                            child: Container(
                              height: 28,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                              ),
                              decoration: BoxDecoration(
                                color: RhythmColors.surface,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const RhythmIcon(
                                    RhythmIcons.plus,
                                    size: 14,
                                    color: RhythmColors.accentSoftText,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Add to ${recent.time} $meal',
                                    style: _chipText,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ReviewStack(
            photos: photos,
            onRetake: onRetake,
            onAddPhoto: onAddPhoto,
          ),
          const SizedBox(height: 16),
          if (joined)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Note on this $meal',
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: RhythmColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 6),
                _NoteBox(
                  child: Text(
                    joinedNote ?? 'No note',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _NoteBox.text.copyWith(
                      color: joinedNote == null ? RhythmColors.inkMuted : null,
                    ),
                  ),
                ),
              ],
            )
          else
            _NoteBox(
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: note,
                  maxLines: 2,
                  minLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  style: _NoteBox.text,
                  cursorColor: RhythmColors.accentText,
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Add a note, if you like',
                    hintStyle: TextStyle(color: RhythmColors.inkMuted),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          OrbitButton(
            shape: OrbitShape.wide,
            label: saving ? 'Saving…' : 'Save',
            onPressed: saving ? null : onSave,
          ),
        ],
      ),
    );
  }
}

abstract final class _TimeText {
  static const muted = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: 18 * -0.01,
    color: RhythmColors.inkMuted,
    fontFeatures: RhythmType.tabular,
  );
  static final value = muted.copyWith(color: RhythmColors.ink);
}

/// The note's white box (`.r-add-note`): 64 px, 16 px corners.
class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.child});

  final Widget child;

  static const text = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: RhythmColors.ink,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      alignment: Alignment.topLeft,
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RhythmColors.line),
      ),
      child: child,
    );
  }
}
