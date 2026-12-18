// The person's photo or first letter (components/person-button): a circle on the accent's soft
// tint. 44 px with a white ring as My rhythm's button; 64 px in the Account sheet's header.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    this.pictureUrl,
    this.size = 44,
  });

  /// For the first letter when there is no photo.
  final String name;

  /// Google's profile photo; without it, or if it fails to load, the first letter.
  final String? pictureUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = Center(
      child: Text(
        trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: size == 44 ? 18 : 26,
          fontWeight: FontWeight.w800,
          color: RhythmColors.accentSoftText,
        ),
      ),
    );
    final ringed = size == 44;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: RhythmColors.accentSoft,
          shape: BoxShape.circle,
          border: ringed
              ? Border.all(color: const Color(0xFFFFFFFF), width: 2)
              : null,
          boxShadow: ringed
              ? const [BoxShadow(color: RhythmColors.line, spreadRadius: 1)]
              : null,
        ),
        child: ClipOval(
          child: switch (pictureUrl) {
            final url? => Image.network(
              url,
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, _, _) => letter,
            ),
            null => letter,
          },
        ),
      ),
    );
  }
}

/// My rhythm's person button: opens the Account sheet.
class PersonButton extends StatelessWidget {
  const PersonButton({
    super.key,
    required this.name,
    this.pictureUrl,
    this.onTap,
  });

  final String name;
  final String? pictureUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'Account',
    child: PersonAvatar(name: name, pictureUrl: pictureUrl),
  );
}
