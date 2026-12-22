// The update toast at the top of Today (ADR 0034): one slim ink line over the page, in the space
// above the date, so nothing on the page moves. It drops in when a newer Ankr is out and stays until
// it is used, closed with × or swiped up. While downloading, a thin accent line fills along its foot.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/update.dart';
import 'press.dart';

class UpdateToast extends StatelessWidget {
  const UpdateToast({
    super.key,
    required this.view,
    required this.onAction,
    required this.onClose,
  });

  /// What it says; null slides it away.
  final UpdateToastView? view;

  /// Download, Install or Try again.
  final VoidCallback onAction;
  final VoidCallback onClose;

  /// Its height: it fits between the status bar and Today's date.
  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    final view = this.view;
    final line = view == null
        ? const SizedBox.shrink()
        : _Line(
            // One key for every step, so only its words change while it is up.
            key: const ValueKey('update'),
            view: view,
            onAction: onAction,
            onClose: onClose,
          );
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return line;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 200),
      switchInCurve: RhythmCurves.easeOut,
      switchOutCurve: RhythmCurves.easeOut.flipped,
      transitionBuilder: (child, t) => FadeTransition(
        opacity: t,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, -1),
            end: Offset.zero,
          ).animate(t),
          child: child,
        ),
      ),
      child: line,
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.view,
    required this.onAction,
    required this.onClose,
  });

  final UpdateToastView view;
  final VoidCallback onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // Any pull up closes it: a short flick can report no speed, so speed isn't asked.
    onVerticalDragUpdate: (drag) {
      if (drag.delta.dy < 0) onClose();
    },
    child: DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: _round,
        boxShadow: [
          BoxShadow(
            color: Color(0x66000000),
            offset: Offset(0, 10),
            blurRadius: 24,
            spreadRadius: -12,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _round,
        child: ColoredBox(
          color: RhythmColors.ink,
          child: Stack(
            children: [
              SizedBox(
                height: UpdateToast.height,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 16),
                    Semantics(
                      liveRegion: view.progress == null,
                      child: Text(view.text, style: _text),
                    ),
                    if (view.action case final action?)
                      Press(
                        onTap: onAction,
                        label: '$action the update',
                        child: Padding(
                          padding: const EdgeInsets.only(left: 14, right: 4),
                          child: SizedBox(
                            height: UpdateToast.height,
                            child: Center(
                              widthFactor: 1,
                              child: ExcludeSemantics(
                                child: Text(action, style: _action),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Press(
                      onTap: onClose,
                      label: 'Close',
                      child: const SizedBox(
                        width: 40,
                        height: UpdateToast.height,
                        child: Center(
                          child: ExcludeSemantics(child: Text('×', style: _x)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (view.progress case final progress?)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 3,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress,
                    child: const ColoredBox(color: RhythmColors.accent),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  static const _round = BorderRadius.all(Radius.circular(22));

  static const _text = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    fontFeatures: RhythmType.tabular,
    color: RhythmColors.surface,
  );

  static final _action = _text.copyWith(
    fontWeight: FontWeight.w800,
    color: RhythmColors.accent,
  );

  static const _x = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    color: RhythmColors.rail,
  );
}
