// "Lunch deleted · Undo" over the foot of the page, above the nav (ADR 0040). It rises in, and goes
// by itself after a few seconds (lib/data/log_edits.dart).

import 'package:flutter/widgets.dart';

import '../data/log_edits.dart';
import '../shell/nav_bar.dart';
import '../theme/rhythm.dart';
import 'press.dart';

class EditNoticeBar extends StatelessWidget {
  const EditNoticeBar({super.key, required this.edits});

  final LogEdits edits;

  static const _text = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: RhythmColors.surface,
  );

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        navBarHeight + 8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: ValueListenableBuilder<EditNotice?>(
        valueListenable: edits,
        builder: (context, notice, _) => AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 300),
          reverseDuration: Duration(milliseconds: still ? 0 : 180),
          switchInCurve: RhythmCurves.easeOut,
          switchOutCurve: RhythmCurves.easeOut.flipped,
          transitionBuilder: (child, t) => FadeTransition(
            opacity: t,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.4),
                end: Offset.zero,
              ).animate(t),
              child: child,
            ),
          ),
          child: notice == null
              ? const SizedBox.shrink()
              : _bar(notice, key: ValueKey(notice)),
        ),
      ),
    );
  }

  Widget _bar(EditNotice notice, {required Key key}) => Container(
    key: key,
    height: 54,
    padding: const EdgeInsets.only(left: 22, right: 8),
    decoration: BoxDecoration(
      color: RhythmColors.ink,
      borderRadius: BorderRadius.circular(27),
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              notice.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text,
            ),
          ),
        ),
        if (notice.canUndo)
          Press(
            onTap: edits.undo,
            label: 'Undo',
            child: SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  widthFactor: 1,
                  child: ExcludeSemantics(
                    child: Text(
                      'Undo',
                      style: _text.copyWith(
                        fontWeight: FontWeight.w800,
                        color: RhythmColors.accent,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
