// Rhythm's toast (components/toast): ink, one line with an accent dot, rising in over 360 ms.
// Read out politely by screen readers.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'motion.dart';

class RhythmToast extends StatelessWidget {
  const RhythmToast({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: RhythmEnter.rise(
        key: ValueKey(message),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: RhythmColors.ink,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x99000000),
                offset: Offset(0, 18),
                blurRadius: 40,
                spreadRadius: -20,
              ),
            ],
          ),
          child: Row(
            children: [
              const SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: RhythmColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
