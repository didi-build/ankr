// The white buttons at the foot of a My rhythm page.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';

class PageButton extends StatelessWidget {
  const PageButton({
    super.key,
    required this.text,
    required this.label,
    this.onTap,
    this.muted = false,
  });

  final String text;
  final String label;
  final VoidCallback? onTap;
  final bool muted;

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
          color: muted ? RhythmColors.inkMuted : RhythmColors.ink,
        ),
      ),
    ),
  );
}

/// "Remove Gym": takes two taps, the first asks.
class RemoveButton extends StatefulWidget {
  const RemoveButton({super.key, required this.what, this.onRemove});

  final String what;
  final VoidCallback? onRemove;

  @override
  State<RemoveButton> createState() => _RemoveButtonState();
}

class _RemoveButtonState extends State<RemoveButton> {
  bool _asking = false;

  @override
  Widget build(BuildContext context) => PageButton(
    text: _asking ? 'Tap again to remove' : 'Remove ${widget.what}',
    label: _asking
        ? 'Tap again to remove ${widget.what}'
        : 'Remove ${widget.what}',
    muted: true,
    onTap: widget.onRemove == null
        ? null
        : () => _asking ? widget.onRemove!() : setState(() => _asking = true),
  );
}
