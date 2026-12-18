// Unit seam: the Flutter Rhythm tokens equal the web's (components/rhythm-base/rhythm.css), so the
// two apps can't drift apart while both exist. Reads the CSS file from the repository.

import 'dart:io';

import 'package:ankr/theme/rhythm.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final css = File('../components/rhythm-base/rhythm.css').readAsStringSync();

  String token(String name) {
    final match = RegExp('--r-$name:\\s*([^;]+);').firstMatch(css);
    if (match == null) fail('--r-$name is not in rhythm.css');
    return match.group(1)!.trim();
  }

  test('every colour token matches rhythm.css', () {
    final cssColours = RegExp(r'--r-([a-z-]+):\s*#[0-9a-fA-F]{6};')
        .allMatches(css)
        .map((m) => m.group(1)!)
        .toSet();
    expect(RhythmColors.byCssName.keys.toSet(), cssColours);
    RhythmColors.byCssName.forEach((name, colour) {
      final hex = token(name).substring(1).toUpperCase();
      expect(
        colour,
        Color(int.parse('FF$hex', radix: 16)),
        reason: '--r-$name',
      );
    });
  });

  test('every motion curve matches rhythm.css', () {
    RhythmCurves.byCssName.forEach((name, curve) {
      final numbers = RegExp(r'cubic-bezier\(([^)]+)\)')
          .firstMatch(token('ease-$name'))!
          .group(1)!
          .split(',')
          .map((n) => double.parse(n.trim()))
          .toList();
      expect(
        [curve.a, curve.b, curve.c, curve.d],
        numbers,
        reason: '--r-ease-$name',
      );
    });
  });
}
