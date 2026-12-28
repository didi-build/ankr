// The sheet that skips the next one of something weekly, or brings it back (ADR 0049): which date,
// when it is on again, and one button.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/skip_next.dart' show SkipWords;
import 'edit_sheets.dart';
import 'rhythm_button.dart';

/// True when the button was tapped.
Future<bool> showSkipSheet(
  BuildContext context, {
  required String name,
  required SkipWords words,
}) async =>
    await showEditSheet<bool>(
      context,
      (choose) => EditSheet<bool>(
        title: name,
        sub: words.when,
        choose: choose,
        builder: (close) => [
          Text(
            words.text,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: RhythmColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          RhythmButton(
            label: words.action,
            variant: RhythmButtonVariant.accent,
            size: RhythmButtonSize.xl,
            full: true,
            onPressed: () => close(true),
          ),
        ],
      ),
    ) ??
    false;
