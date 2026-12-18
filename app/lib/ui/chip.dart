// Rhythm chips (components/chip): small pills for status, counts and values. Sentence case.
// Only the looks the app uses so far: ground (default), soft accent and ink; small, large, and
// value for settings. An ink chip can lead with an accent dot (a live status, "On phone").

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

enum ChipTone { ground, soft, ink }

/// Small (24 px tall, 11 px words) for a card's status; large (13 px) for status and counts;
/// value (14 px) for a setting's value.
enum ChipSize { small, large, value }

class RhythmChip extends StatelessWidget {
  const RhythmChip(
    this.label, {
    super.key,
    this.tone = ChipTone.ground,
    this.size = ChipSize.large,
    this.dot = false,
  });

  final String label;
  final ChipTone tone;
  final ChipSize size;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      ChipTone.ground => (RhythmColors.ground, RhythmColors.ink),
      ChipTone.soft => (RhythmColors.accentSoft, RhythmColors.accentSoftText),
      ChipTone.ink => (RhythmColors.ink, const Color(0xFFFFFFFF)),
    };
    final small = size == ChipSize.small;
    return Container(
      height: small ? 24 : 32,
      padding: EdgeInsets.symmetric(horizontal: small ? 9 : 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      // As wide as its words, not the row it sits in.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: small ? 5 : 6,
        children: [
          if (dot)
            const SizedBox.square(
              dimension: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: RhythmColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontFamily: RhythmType.family,
              fontSize: switch (size) {
                ChipSize.small => 11,
                ChipSize.large => 13,
                ChipSize.value => 14,
              },
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
