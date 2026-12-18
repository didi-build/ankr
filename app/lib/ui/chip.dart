// Rhythm chips (components/chip): small pills for status, counts and values. Sentence case.
// Only the looks the app uses so far: ground (default) and soft accent; large, and value for settings.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

enum ChipTone { ground, soft }

/// Large (13 px words) for status and counts; value (14 px) for a setting's value.
enum ChipSize { large, value }

class RhythmChip extends StatelessWidget {
  const RhythmChip(
    this.label, {
    super.key,
    this.tone = ChipTone.ground,
    this.size = ChipSize.large,
  });

  final String label;
  final ChipTone tone;
  final ChipSize size;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      ChipTone.ground => (RhythmColors.ground, RhythmColors.ink),
      ChipTone.soft => (RhythmColors.accentSoft, RhythmColors.accentSoftText),
    };
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      // Center with a width factor: as wide as its words, not the row it sits in.
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: size == ChipSize.value ? 14 : 13,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
