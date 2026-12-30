// The get-ready list as a small header over every screen (ADR 0045; Didi, 2026-12-27): the minutes
// left, what to do now, and an arrow down. A tap opens the full list. Swiped like the list's band: right
// is done, left skips. A task with small items still open is finished on the full list, which shows
// them. "Not today" is only there too.

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/press.dart';
import '../../view/get_ready.dart';
import 'swipe_band.dart';
import 'swipe_strip.dart';

class ReadyHeader extends StatelessWidget {
  const ReadyHeader({
    super.key,
    required this.run,
    required this.now,
    required this.onOpen,
    required this.onDone,
    required this.onSkip,
  });

  final ReadyRun run;
  final int now;
  final VoidCallback onOpen;
  final VoidCallback onDone;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final view = GetReadyView(run, now);
    final task = view.currentTask;
    final itemsLeft = task?.items.where((i) => i.open).length ?? 0;
    final toLog = run.toLog;
    // Eating is brought along rather than skipped, and once logged only finished (ADR 0047).
    final canSkip = task != null && task.loggedAt == null;
    final done = itemsLeft == 0 ? onDone : onOpen;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: RhythmColors.accentSoft,
        boxShadow: [
          BoxShadow(
            color: Color(0x66042F2B),
            offset: Offset(0, 6),
            blurRadius: 18,
            spreadRadius: -10,
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: SwipeBand(
          key: ValueKey('header-${run.id}-${run.current}'),
          onDone: onDone,
          onSkip: canSkip ? onSkip : null,
          itemsLeft: itemsLeft,
          onItemsLeft: onOpen,
          right: run.current == leave
              ? const SwipeStrip.go()
              : toLog
              ? const SwipeStrip.log()
              : const SwipeStrip.done(),
          left: toLog
              ? const SwipeStrip.bring(flat: true)
              : const SwipeStrip.skip(),
          returns: toLog,
          child: Semantics(
            container: true,
            button: true,
            label:
                '${view.bigMinutes} ${view.bigUnit}. '
                '${run.waiting ? 'Not started' : 'Now'}: ${view.nowTitle}. '
                'Open the list',
            onTap: onOpen,
            customSemanticsActions: {
              CustomSemanticsAction(label: toLog ? 'Log it' : 'Done'): done,
              if (canSkip)
                CustomSemanticsAction(label: toLog ? 'Bring it' : 'Skip'):
                    onSkip,
            },
            excludeSemantics: true,
            child: Press(onTap: onOpen, child: _row(view)),
          ),
        ),
      ),
    );
  }

  Widget _row(GetReadyView view) => Container(
    constraints: const BoxConstraints(minHeight: 72),
    padding: const EdgeInsets.fromLTRB(20, 8, 16, 10),
    color: RhythmColors.accentSoft,
    child: Row(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 40),
          child: Text(
            '${view.bigMinutes}',
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              height: 1,
              fontFeatures: RhythmType.tabular,
              color: RhythmColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                run.waiting ? '${view.bigUnit} · not started' : view.bigUnit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.accentSoftText,
                ),
              ),
              Text(
                view.nowTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: RhythmColors.ink,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const RhythmIcon(
          RhythmIcons.chevronDown,
          size: 20,
          color: RhythmColors.accentSoftText,
        ),
      ],
    ),
  );
}
