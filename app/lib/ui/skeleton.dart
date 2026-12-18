// A placeholder block while a page waits for its first data (ADR 0023, `.r-skel`): the shape of
// what is coming, in the line grey, breathing softly. Never text, never colour.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
    this.widthFactor,
  });

  final double? width;
  final double height;
  final double radius;

  /// A share of the width it is given, instead of [width].
  final double? widthFactor;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: RhythmColors.line,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    );
    return FadeTransition(
      opacity: Tween<double>(
        begin: 1,
        end: 0.5,
      ).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut)),
      child: widget.widthFactor == null
          ? block
          : FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: widget.widthFactor,
              child: block,
            ),
    );
  }
}
