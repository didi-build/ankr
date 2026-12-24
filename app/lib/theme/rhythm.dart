// Rhythm, the picked design (ADR 0015), as Flutter values. These mirror the tokens in
// components/rhythm-base/rhythm.css exactly, so the app matches the web screens; the test
// test/rhythm_test.dart reads that CSS file and fails if the two drift apart.

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Rhythm's colours (light theme). One accent: Sea glass (ADR 0019).
abstract final class RhythmColors {
  static const ground = Color(0xFFF4F4F2);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0D0D0D);
  static const inkMuted = Color(0xFF6B6B65);
  static const line = Color(0xFFE2E2DE);
  static const lineSoft = Color(0xFFF0F0EC);
  static const rail = Color(0xFFD6D6D1);
  static const accent = Color(0xFF14B8A6);
  static const accentText = Color(0xFF0F766E);
  static const onAccent = Color(0xFF042F2B);
  static const accentSoft = Color(0xFFD5F5F1);
  static const accentSoftText = Color(0xFF0D6B63);

  /// Muted red, for deleting and for a task that won't fit only (Didi, 2026-12-17). Not a token.
  static const danger = Color(0xFFA33B30);

  /// Every token by its CSS name (without `--r-`), for the drift test.
  static const byCssName = <String, Color>{
    'ground': ground,
    'surface': surface,
    'ink': ink,
    'ink-muted': inkMuted,
    'line': line,
    'line-soft': lineSoft,
    'rail': rail,
    'accent': accent,
    'accent-text': accentText,
    'on-accent': onAccent,
    'accent-soft': accentSoft,
    'accent-soft-text': accentSoftText,
  };
}

/// Rhythm's motion curves (design/BRIEF.md section 6).
abstract final class RhythmCurves {
  static const easeOut = Cubic(0.23, 1, 0.32, 1);
  static const easeMove = Cubic(0.77, 0, 0.175, 1);
  static const easeSheet = Cubic(0.32, 0.72, 0, 1);
  static const easeSpring = Cubic(0.34, 1.4, 0.64, 1);

  /// Every curve by its CSS name (without `--r-ease-`), for the drift test.
  static const byCssName = <String, Cubic>{
    'out': easeOut,
    'move': easeMove,
    'sheet': easeSheet,
    'spring': easeSpring,
  };
}

/// Rhythm's type: Hanken Grotesk, bundled in assets/fonts.
abstract final class RhythmType {
  static const family = 'Hanken Grotesk';

  /// The small uppercase kicker above a headline (`.r-kick`).
  static const kick = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 12 * 0.08,
    color: RhythmColors.inkMuted,
  );

  /// The screen headline, 40 / 800 (`.r-headline`).
  static const headline = TextStyle(
    fontFamily: family,
    fontSize: 40,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 40 * -0.02,
    color: RhythmColors.ink,
  );

  /// Tabular numerals for times (`.r-tn`).
  static const tabular = [FontFeature.tabularFigures()];
}

/// Press feedback: scale to 0.97 over 120 ms (`.r-press`).
abstract final class RhythmPress {
  static const scale = 0.97;
  static const duration = Duration(milliseconds: 120);
}
