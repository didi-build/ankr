// The white button at the foot of a My rhythm page.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class PageButton extends StatelessWidget {
  const PageButton({
    super.key,
    required this.text,
    required this.label,
    this.onTap,
  });

  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: Container(
      height: 50,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: RhythmColors.ink,
        ),
      ),
    ),
  );
}
