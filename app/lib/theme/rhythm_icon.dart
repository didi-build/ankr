// Draws one of Rhythm's stroke icons (rhythm_icons.g.dart): 24px grid, round caps and joins, in the
// given colour, like components/rhythm-base/icons.tsx. Icons are decorative; the control around an
// icon carries its label.

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'rhythm.dart';

/// One icon's drawing: its SVG elements and default stroke width.
class RhythmIconData {
  const RhythmIconData(this.name, this.strokeWidth, this.body);

  final String name;
  final double strokeWidth;

  /// SVG elements on a 24 by 24 grid; `currentColor` is the icon's colour.
  final String body;

  /// The full SVG document in [color] (with [strokeWidth] when given).
  String svg(Color color, {double? strokeWidth}) {
    final hex =
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final width = strokeWidth ?? this.strokeWidth;
    return '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="$width" '
        'stroke-linecap="round" stroke-linejoin="round">'
        '${body.replaceAll('currentColor', hex)}</svg>';
  }
}

class RhythmIcon extends StatelessWidget {
  const RhythmIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color = RhythmColors.ink,
    this.strokeWidth,
  });

  final RhythmIconData icon;
  final double size;
  final Color color;
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SvgPicture.string(
        icon.svg(color, strokeWidth: strokeWidth),
        width: size,
        height: size,
      ),
    );
  }
}
