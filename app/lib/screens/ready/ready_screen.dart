// The get-ready checklist (ADR 0031; the locked board screen, Didi 2026-12-19/20): what a
// commitment alarm's Start opens.
//
// - Top: the minutes until the commitment, big ("38 min until gym"), and its time.
// - The rail: every task in order. Done ones are ticked and muted; skipped ones struck through;
//   open ones show "~N min", olive-gold when you'd start but not finish them in time and red when
//   you'd never reach them. Tap any task that isn't done to make it current. Swipe a done one
//   left for Not done, if it was ticked by mistake (Didi, 2026-12-22). Hold an open one and drag it
//   to change the order for this time only (ADR 0037).
// - The current task is a soft sea band across the rail: swipe it right for done, left to skip.
//   DONE and SKIP show in the strips under it as it moves; it peeks right, then left, now and
//   then, so the swipe explains itself (not with reduced motion). Its small items sit under its
//   name, each ticked or skipped on its own (ready_items.dart); while one is open the band gives
//   only a little to the right, springs back, and says how many are left (ADR 0035).
// - The last row is "I'm at the gym": current after the tasks (or tapped early); swipe right to
//   arrive, left for no gym today.
// - With a trip (ADR 0043) the minutes are until you leave, and "Head out" comes between the tasks and
//   the arrival: swipe right to go. Then the minutes are until the start, and it reads "Headed out",
//   swiped left for Not yet. Something set just once ends on "I'm there", with nothing on its left:
//   "Not today" is behind the dots.
// - Fixed at the bottom: "N of M done", ahead or behind (red when behind), and a done bar.
// - Three quiet dots at the top open a sheet with "Not today", which lets the whole list go on a
//   day it doesn't happen: out of the way, and never one tap (Didi, 2026-12-23; ADR 0038).
// - Then, for a moment: a check that draws itself over "At the gym. Arrived 8:14, 16 min early."
//   (or "No gym today.", a little longer, with Undo), and the page closes by itself: no page of its own (Didi, 2026-12-22).
//
// - Started by hand with no set time (ADR 0042), the top counts the minutes of steps left and nothing
//   is late. Steps done earlier that day come first, ticked, with when; swiped left they say Do
//   again. A routine on its own has no arrival row: it is over after its last step.
//
// - A routine started against a time (ADR 0044) counts down to being ready, ending on "I'm ready", or
//   to leaving and then being there. What was left out before Start is struck through, a tap away.
//
// Pure presentation: the checklist and the time come in, steps go out (ReadyPage wires them).

import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/not_done_swipe.dart';
import '../../ui/press.dart';
import '../../ui/reorder_handle.dart' show liftedRow;
import '../../ui/rhythm_button.dart';
import '../../view/any_time.dart' show whenDone;
import '../../view/format.dart';
import '../../view/get_ready.dart';
import 'ready_items.dart';
import 'swipe_strip.dart';

const _gold = Color(0xFFB09C00);
const _red = RhythmColors.danger;
const _behindTrack = Color(0xFFF3DEDB);
const _behindBar = Color(0xFFC2564A);

/// The page's side padding; the band reaches out over it.
const _pagePad = 24.0;

/// The rail's column: the line runs at 10, each row's name starts after it.
const _railWidth = 36.0;

class ReadyScreen extends StatelessWidget {
  const ReadyScreen({
    super.key,
    required this.run,
    required this.now,
    required this.zone,
    required this.onDone,
    required this.onSkip,
    required this.onPick,
    required this.onArrival,
    required this.onLeave,
    required this.onNotLeft,
    required this.onUndo,
    required this.onItem,
    required this.onMove,
    required this.onMore,
    required this.onReopen,
    required this.onClose,
  });

  final ReadyRun run;
  final int now;
  final String zone;
  final VoidCallback onDone;
  final VoidCallback onSkip;
  final ValueChanged<String> onPick;
  final VoidCallback onArrival;

  /// Tapped "Head out" early.
  final VoidCallback onLeave;

  /// Not on the way after all.
  final VoidCallback onNotLeft;
  final ValueChanged<String> onUndo;

  /// Task [taskId]'s small item [index] is now [status].
  final void Function(String taskId, int index, ReadyStatus status) onItem;

  /// Task [taskId] is dragged to place [to], counted without it.
  final void Function(String taskId, int to) onMove;

  /// The dots at the top: opens [NotTodaySheet].
  final VoidCallback onMore;

  /// Takes "No gym today" back.
  final VoidCallback onReopen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final view = GetReadyView(run, now);
    return ColoredBox(
      color: RhythmColors.surface,
      child: SafeArea(
        child: run.done ? _finished(context) : _checklist(context, view),
      ),
    );
  }

  String get _name => run.oneTime ? run.name : inLine(run.name);

  Widget _checklist(BuildContext context, GetReadyView view) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
          child: run.countdown
              ? _Head.until(
                  minutes: view.minutesLeft,
                  unit: view.unit,
                  at: '${run.aim == null ? 'at' : 'by'} ${clockTime(run.target, zone)}',
                  onMore: onMore,
                )
              : _Head.steps(
                  minutes: view.stepsLeft,
                  name: run.alone ? null : _name,
                  onMore: onMore,
                ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 12),
            child: _rail(view),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: _Status(done: run.doneCount, total: run.total, view: view),
        ),
      ],
    );
  }

  Widget _rail(GetReadyView view) {
    Widget row(ReadyTask t) => t.id == run.current
        ? _Band(
            key: ValueKey('band-${t.id}'),
            kick: _NowKick(minutes: t.minutes, risk: view.riskOf(t)),
            title: t.name,
            items: t.items,
            onItem: (i, status) => onItem(t.id, i, status),
            marker: const _Ring(),
            onDone: onDone,
            onSkip: onSkip,
            doneLabel: 'Done',
            skipLabel: 'Skip',
          )
        : t.status == ReadyStatus.done
        ? NotDoneSwipe(
            key: ValueKey('done-${t.id}'),
            name: t.name,
            end: _pagePad,
            action: t.earlierAt == null ? 'Not done' : 'Do again',
            onUndo: () => onUndo(t.id),
            child: _padded(
              _TaskRow(
                task: t,
                risk: TaskRisk.fits,
                earlier: switch (t.earlierAt) {
                  final at? => clockTime(at, zone),
                  null => null,
                },
                onTap: () {},
              ),
            ),
          )
        : _padded(
            _TaskRow(task: t, risk: view.riskOf(t), onTap: () => onPick(t.id)),
          );
    final leaveAt = run.leaveAt;
    final leftAt = run.leftAt;
    final out = leaveAt == null
        ? null
        : leftAt != null
        ? NotDoneSwipe(
            key: const ValueKey('left'),
            name: 'Headed out at ${clockTime(leftAt, zone)}',
            end: _pagePad,
            action: 'Not yet',
            onUndo: onNotLeft,
            child: _padded(
              _LeaveRow(left: true, at: clockTime(leftAt, zone), onTap: null),
            ),
          )
        : run.current == leave
        ? _Band(
            key: const ValueKey('band-leave'),
            kick: Text(
              'BY ${clockTime(leaveAt, zone)}',
              style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
            ),
            title: 'Head out',
            marker: const _Ring(),
            onDone: onDone,
            doneLabel: 'Go',
          )
        : _padded(
            _LeaveRow(
              left: false,
              at: clockTime(leaveAt, zone),
              onTap: onLeave,
            ),
          );
    final last = run.current == arrival
        ? _Band(
            key: const ValueKey('band-arrival'),
            kick: Text(
              run.aim != null
                  ? 'BY ${clockTime(run.startAt, zone)}'
                        '${run.toLeave ? '' : ' · ${view.arrivalLeft()}'}'
                  : run.countdown
                  ? '${_name.toUpperCase()} AT ${clockTime(run.startAt, zone)}'
                        '${run.toLeave ? '' : ' · ${view.arrivalLeft()}'}'
                  : '${_name.toUpperCase()} · TODAY',
              style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
            ),
            title: _arrivalTitle,
            marker: const _Flag(size: 20),
            onDone: onDone,
            onSkip: run.oneTime || run.aim != null ? null : onSkip,
            doneLabel: run.aim == ReadyAim.ready ? 'Ready' : 'Arrived',
            skipLabel: _notToday,
          )
        : _padded(
            _ArrivalRow(
              title: _arrivalTitle,
              at: run.countdown ? clockTime(run.startAt, zone) : null,
              onTap: onArrival,
            ),
          );
    final earlier = run.tasks.where((t) => t.earlierAt != null).toList();
    return Stack(
      children: [
        // The rail line, behind the dots.
        const Positioned(
          left: _pagePad + 9,
          top: 10,
          bottom: 22,
          child: SizedBox(
            width: 2,
            child: ColoredBox(color: RhythmColors.line),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (earlier.isNotEmpty)
              _padded(
                _EarlierHead(
                  when: whenDone(earlier.map((t) => t.earlierAt!), zone),
                ),
              ),
            ReorderableList(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: run.tasks.length,
              onReorderStart: (_) => HapticFeedback.mediumImpact().ignore(),
              onReorderItem: (from, to) => onMove(run.tasks[from].id, to),
              proxyDecorator: liftedRow,
              itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
                key: ValueKey('row-${run.tasks[i].id}'),
                index: i,
                enabled: run.tasks[i].open,
                child: row(run.tasks[i]),
              ),
            ),
            ?out,
            if (!run.alone) last,
          ],
        ),
      ],
    );
  }

  static Widget _padded(Widget row) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _pagePad),
    child: row,
  );

  String get _notToday =>
      run.oneTime ? 'Not today' : 'No ${run.name.toLowerCase()} today';

  String get _arrivalTitle => run.aim == ReadyAim.ready
      ? "I'm ready"
      : run.oneTime || run.aim == ReadyAim.there
      ? "I'm there"
      : "I'm at the ${run.name.toLowerCase()}";

  Widget _finished(BuildContext context) {
    final arrived = run.arrivedAt;
    if (run.aim case final aim?) {
      final there = arrived != null && !run.noGym;
      return _Acknowledge(
        title: !there
            ? 'Left for now.'
            : aim == ReadyAim.ready
            ? "You're ready."
            : "You're there.",
        line: there
            ? GetReadyView.aimedLine(
                aim,
                clockTime(arrived, zone),
                run.startAt,
                arrived,
              )
            : null,
        onUndo: run.noGym ? onReopen : null,
        onEnd: onClose,
      );
    }
    if (!run.countdown && arrived != null && !run.noGym) {
      final clock = clockTime(arrived, zone);
      return _Acknowledge(
        title: run.alone ? 'All ready.' : 'At the $_name.',
        line: run.alone ? 'Done at $clock.' : 'Arrived $clock. Glad you went.',
        onEnd: onClose,
      );
    }
    final line = run.noGym || arrived == null
        ? null
        : GetReadyView.arrivedLine(
            clockTime(arrived, zone),
            run.startAt,
            arrived,
          );
    return _Acknowledge(
      title: run.noGym && run.alone
          ? 'Left for now.'
          : run.noGym
          ? '$_notToday.'
          : run.oneTime
          ? "You're there."
          : 'At the ${run.name.toLowerCase()}.',
      line: line,
      onUndo: run.noGym ? onReopen : null,
      onEnd: onClose,
    );
  }
}

/// The arrival acknowledged: a sea circle pops in and its check draws itself, the words rise in,
/// and a moment later the page closes. Still under reduced motion; read out by TalkBack.
class _Acknowledge extends StatefulWidget {
  const _Acknowledge({
    required this.title,
    this.line,
    this.onUndo,
    required this.onEnd,
  });

  final String title;
  final String? line;

  /// Shows Undo, which takes it back; null for an ending with nothing to take back.
  final VoidCallback? onUndo;
  final VoidCallback onEnd;

  /// How long it shows before the page closes; longer with an Undo to reach.
  Duration get hold => Duration(milliseconds: onUndo == null ? 1700 : 5000);

  @override
  State<_Acknowledge> createState() => _AcknowledgeState();
}

class _AcknowledgeState extends State<_Acknowledge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _in.value = 1;
    } else {
      _in.forward();
    }
    final words = widget.line == null
        ? widget.title
        : '${widget.title} ${widget.line}';
    SemanticsService.sendAnnouncement(
      View.of(context),
      words,
      Directionality.of(context),
    ).ignore();
    Future<void>.delayed(widget.hold, () {
      if (mounted) widget.onEnd();
    });
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  static double _part(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _in,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_in.value);
        final pop = _part(t, 0.1, 0.55);
        final words = _part(t, 0.35, 0.8);
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: pop,
              child: Transform.scale(
                scale: 0.95 + 0.05 * pop,
                child: CustomPaint(
                  size: const Size.square(88),
                  painter: _CheckPainter(_part(t, 0.45, 1)),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Opacity(
              opacity: words,
              child: Transform.translate(
                offset: Offset(0, (1 - words) * 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    children: [
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                          color: RhythmColors.ink,
                        ),
                      ),
                      if (widget.line != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          widget.line!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            color: RhythmColors.inkMuted,
                          ),
                        ),
                      ],
                      if (widget.onUndo case final undo?) ...[
                        const SizedBox(height: 10),
                        _QuietButton(
                          text: 'Undo',
                          label: 'Undo',
                          color: RhythmColors.accentText,
                          onTap: undo,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A sea circle with a white check drawn up to [progress] (0 to 1).
class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, size.width / 2, Paint()..color = RhythmColors.accent);
    if (progress <= 0) return;
    final s = size.width / 88;
    final a = c + Offset(-17 * s, 1 * s);
    final b = c + Offset(-5 * s, 13 * s);
    final e = c + Offset(19 * s, -12 * s);
    final pen = Paint()
      ..color = RhythmColors.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final first = math.min(1.0, progress / 0.4);
    canvas.drawLine(a, Offset.lerp(a, b, first)!, pen);
    if (progress > 0.4) {
      canvas.drawLine(b, Offset.lerp(b, e, (progress - 0.4) / 0.6)!, pen);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}

class _Head extends StatelessWidget {
  /// Minutes until leaving, or the start; [unit] says which.
  const _Head.until({
    required this.minutes,
    required String this.unit,
    required String this.at,
    required this.onMore,
  }) : name = null;

  /// Minutes of steps left, with no start; [name] is what for, if anything.
  const _Head.steps({required this.minutes, this.name, required this.onMore})
    : at = null,
      unit = null;

  final int minutes;

  /// "until gym", "until you leave", "late"; null without a start.
  final String? unit;
  final String? name;

  /// When that is ("at 8:30", "by 2:30"); null without a start.
  final String? at;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      _countdown(),
      // Level with the top of the number, its touch area out to the page's edge.
      Positioned(top: -8, right: -16, child: _More(onTap: onMore)),
    ],
  );

  Widget _countdown() {
    final ready = at == null && minutes == 0;
    final forWhat = name == null ? '' : 'for the $name';
    return Semantics(
      label: ready
          ? 'All ready $forWhat'
          : at == null
          ? '$minutes minutes of steps left'
          : '${minutes.abs()} minutes $unit',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          // Kept, unseen, once all is ready, so nothing below it jumps.
          Text(
            ready ? '' : '${minutes.abs()}',
            style: const TextStyle(
              fontSize: 80,
              fontWeight: FontWeight.w800,
              letterSpacing: -2.4,
              height: 1,
              fontFeatures: RhythmType.tabular,
              color: RhythmColors.ink,
            ),
          ),
          if (!ready) const SizedBox(width: 10),
          Expanded(
            child: Text(
              ready
                  ? 'All ready\n$forWhat'.trim()
                  : at == null
                  ? 'min of\nsteps left'
                  : 'min\n$unit',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: RhythmColors.ink,
              ),
            ),
          ),
          Text(
            at ?? 'no set time',
            style: const TextStyle(
              fontSize: 14,
              color: RhythmColors.inkMuted,
              fontFeatures: RhythmType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Three quiet dots.
class _More extends StatelessWidget {
  const _More({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'More',
    child: SizedBox.square(
      dimension: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: SizedBox.square(
                dimension: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: RhythmColors.inkMuted,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Behind the dots: lets the whole list go for today, whatever is left on it.
class NotTodaySheet extends StatelessWidget {
  const NotTodaySheet({
    super.key,
    required this.sheetKey,
    required this.name,
    this.alone = false,
    this.oneTime = false,
    required this.onNotToday,
    required this.onClose,
  });

  final GlobalKey<DragSheetState> sheetKey;

  /// The commitment's name ("Gym").
  final String name;

  /// A routine on its own: there is nowhere not to make it to.
  final bool alone;

  /// Set for this day only: there is no next time.
  final bool oneTime;
  final VoidCallback onNotToday;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final title = alone
        ? 'Leave this for now?'
        : oneTime
        ? 'Not going to $name?'
        : 'Not making it to the ${inLine(name)}?';
    return DragSheet(
      key: sheetKey,
      label: title,
      color: RhythmColors.surface,
      fits: true,
      onClose: onClose,
      header: Text(
        title,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          height: 1.2,
          color: RhythmColors.ink,
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                alone
                    ? "That's fine. What you ticked stays on your day."
                    : oneTime
                    ? "That's fine. The list goes away."
                    : "That's fine. The list goes away until next time.",
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: RhythmColors.inkMuted,
                ),
              ),
              const SizedBox(height: 20),
              RhythmButton(
                label: alone ? 'Leave it' : 'Not today',
                variant: RhythmButtonVariant.outline,
                size: RhythmButtonSize.lg,
                full: true,
                onPressed: onNotToday,
              ),
              const SizedBox(height: 4),
              Center(
                child: _QuietButton(
                  text: 'Keep the list',
                  label: 'Keep the list',
                  onTap: () => sheetKey.currentState?.close(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "~3 min" in its risk colour, bold when at risk.
class _Minutes extends StatelessWidget {
  const _Minutes({
    required this.minutes,
    required this.risk,
    this.size = 14,
    this.fits,
  });

  final int minutes;
  final TaskRisk risk;
  final double size;
  final Color? fits;

  @override
  Widget build(BuildContext context) => Text(
    '~$minutes min',
    style: TextStyle(
      fontSize: size,
      fontWeight: risk == TaskRisk.fits ? FontWeight.w400 : FontWeight.w800,
      fontFeatures: RhythmType.tabular,
      color: switch (risk) {
        TaskRisk.fits => fits ?? RhythmColors.inkMuted,
        TaskRisk.wontFinish => _gold,
        TaskRisk.wontReach => _red,
      },
    ),
  );
}

class _NowKick extends StatelessWidget {
  const _NowKick({required this.minutes, required this.risk});

  final int minutes;
  final TaskRisk risk;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        'NOW · ',
        style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
      ),
      _Minutes(
        minutes: minutes,
        risk: risk,
        size: 12,
        fits: RhythmColors.accentText,
      ),
    ],
  );
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.risk,
    required this.onTap,
    this.earlier,
  });

  final ReadyTask task;
  final TaskRisk risk;
  final VoidCallback onTap;

  /// When it was done, if before this list ("8:04").
  final String? earlier;

  @override
  Widget build(BuildContext context) {
    final done = task.status == ReadyStatus.done;
    final skipped = task.status == ReadyStatus.skipped;
    final line = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: _railWidth,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 3),
              child: _Dot(filled: done),
            ),
          ),
        ),
        Expanded(
          child: Text(
            task.name,
            style: TextStyle(
              fontSize: 15,
              color: done || skipped ? RhythmColors.inkMuted : RhythmColors.ink,
              decoration: skipped ? TextDecoration.lineThrough : null,
              decorationColor: RhythmColors.inkMuted,
            ),
          ),
        ),
        if (task.open) _Minutes(minutes: task.minutes, risk: risk),
        if (earlier case final at?)
          Text(
            at,
            style: const TextStyle(
              fontSize: 14,
              color: RhythmColors.inkMuted,
              fontFeatures: RhythmType.tabular,
            ),
          ),
      ],
    );
    final items = task.items.map((i) => i.name);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: task.open && items.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line,
                Padding(
                  padding: const EdgeInsets.only(left: _railWidth, top: 2),
                  child: Text(
                    items.join(' · '),
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      color: RhythmColors.inkMuted,
                    ),
                  ),
                ),
              ],
            )
          : line,
    );
    if (done) {
      return Semantics(
        label: '${task.name}, done',
        excludeSemantics: true,
        child: row,
      );
    }
    return Press(
      onTap: onTap,
      label: skipped
          ? '${task.name}, skipped. Do it now'
          : '${task.name}. '
                '${items.isEmpty ? '' : 'With ${items.join(', ')}. '}Do it now',
      child: ExcludeSemantics(child: row),
    );
  }
}

/// Over the steps done before this list: "Done this morning", and how to do one again.
class _EarlierHead extends StatelessWidget {
  const _EarlierHead({required this.when});

  final String when;

  @override
  Widget build(BuildContext context) => ColoredBox(
    // Over the rail, which starts at the first step.
    color: RhythmColors.surface,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Done $when',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: RhythmColors.accentText,
              ),
            ),
          ),
          const Text(
            'swipe left to do again',
            style: TextStyle(fontSize: 13, color: RhythmColors.inkMuted),
          ),
        ],
      ),
    ),
  );
}

/// "Head out" with when to go, or "Headed out" with when you did.
class _LeaveRow extends StatelessWidget {
  const _LeaveRow({required this.left, required this.at, required this.onTap});

  final bool left;
  final String at;

  /// Null once left.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: _railWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 3),
                child: _Dot(filled: left),
              ),
            ),
          ),
          Expanded(
            child: Text(
              left ? 'Headed out' : 'Head out',
              style: TextStyle(
                fontSize: 15,
                fontWeight: left ? FontWeight.w400 : FontWeight.w800,
                color: left ? RhythmColors.inkMuted : RhythmColors.ink,
              ),
            ),
          ),
          Text(
            at,
            style: TextStyle(
              fontSize: 14,
              fontWeight: left ? FontWeight.w400 : FontWeight.w600,
              color: RhythmColors.inkMuted,
              fontFeatures: RhythmType.tabular,
            ),
          ),
        ],
      ),
    );
    if (left) return row;
    return Press(
      onTap: onTap,
      label: 'Head out, by $at',
      child: ExcludeSemantics(child: row),
    );
  }
}

class _ArrivalRow extends StatelessWidget {
  const _ArrivalRow({
    required this.title,
    required this.at,
    required this.onTap,
  });

  final String title;

  /// The start; null without one.
  final String? at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: at == null ? title : '$title, at $at',
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const SizedBox(
            width: _railWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(left: 1),
                child: _Flag(size: 18),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: RhythmColors.ink,
              ),
            ),
          ),
          Text(
            at ?? '',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: RhythmColors.inkMuted,
              fontFeatures: RhythmType.tabular,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The current item: a soft sea band across the rail, swiped right (done) or left (skip, where there
/// is one).
class _Band extends StatefulWidget {
  const _Band({
    super.key,
    required this.kick,
    required this.title,
    this.items = const [],
    this.onItem,
    required this.marker,
    required this.onDone,
    this.onSkip,
    required this.doneLabel,
    this.skipLabel = '',
  });

  final Widget kick;
  final String title;

  /// The task's small items, under its name; [onItem] takes what happened to one.
  final List<ReadyItem> items;
  final void Function(int index, ReadyStatus status)? onItem;
  final Widget marker;
  final VoidCallback onDone;

  /// Null where there is nothing to skip: it doesn't move left.
  final VoidCallback? onSkip;
  final String doneLabel;
  final String skipLabel;

  @override
  State<_Band> createState() => _BandState();
}

/// The peek, as on the board: right twice (DONE), a long pause, left twice (SKIP), a longer one.
const _peekMs = 18000;

double _peekAt(double t) {
  // Keyframes in fractions of the loop: (time, px).
  const keys = [
    (0.0, 0.0),
    (0.03, 32.0),
    (0.06, 0.0),
    (0.09, 26.0),
    (0.12, 0.0),
    (0.38, 0.0),
    (0.41, -32.0),
    (0.44, 0.0),
    (0.47, -26.0),
    (0.50, 0.0),
    (1.0, 0.0),
  ];
  for (var i = 1; i < keys.length; i++) {
    final (t1, v1) = keys[i];
    final (t0, v0) = keys[i - 1];
    if (t <= t1) {
      final u = ((t - t0) / (t1 - t0)).clamp(0.0, 1.0);
      return v0 + (v1 - v0) * const Cubic(0.45, 0, 0.55, 1).transform(u);
    }
  }
  return 0;
}

class _BandState extends State<_Band> with TickerProviderStateMixin {
  late final AnimationController _peek = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _peekMs),
  );
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _dx = 0;
  bool _dragging = false;
  bool _leaving = false;

  /// Swiped done with small items still open: the kick asks for them.
  bool _asked = false;

  int get _left => widget.items.where((i) => i.open).length;

  /// How far the band follows the finger: only a little to the right while items are open.
  double _give(double dx) => dx < 0 && widget.onSkip == null
      ? 0
      : _left > 0 && dx > 0
      ? math.min(64, dx * 0.4)
      : dx;

  void _done() {
    if (_left == 0) return widget.onDone();
    setState(() => _asked = true);
    SemanticsService.sendAnnouncement(
      View.of(context),
      itemsFirst(_left),
      Directionality.of(context),
    ).ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _peek.stop();
      _peek.value = 0;
    } else if (!_peek.isAnimating && !_dragging) {
      // A second in, as on the board.
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_dragging && !_leaving) _peek.repeat();
      });
    }
  }

  @override
  void dispose() {
    _peek.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _start(DragStartDetails _) {
    _peek.stop();
    _peek.value = 0;
    _settle.stop();
    setState(() => _dragging = true);
  }

  void _update(DragUpdateDetails d) => setState(() => _dx += d.delta.dx);

  void _end(DragEndDetails d, double width) {
    _dragging = false;
    final speed = d.velocity.pixelsPerSecond.dx;
    final goRight = _dx > width * 0.35 || (speed > 900 && _dx > 0);
    final goLeft =
        widget.onSkip != null &&
        (_dx < -width * 0.35 || (speed < -900 && _dx < 0));
    final stays = goRight && _left > 0;
    if (stays || _dx < 0) _dx = _give(_dx);
    _animateTo(
      stays
          ? 0
          : goRight
          ? width
          : goLeft
          ? -width
          : 0,
      () {
        if (goRight && !stays) widget.onDone();
        if (goLeft) widget.onSkip?.call();
      },
    );
    if (stays) _done();
    _leaving = (goRight && !stays) || goLeft;
  }

  void _animateTo(double target, VoidCallback then) {
    final from = _dx;
    final curve = CurvedAnimation(parent: _settle, curve: RhythmCurves.easeOut);
    void follow() => setState(() => _dx = from + (target - from) * curve.value);
    _settle.addListener(follow);
    _settle.forward(from: 0).whenCompleteOrCancel(() {
      _settle.removeListener(follow);
      curve.dispose();
      if (mounted) then();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        // TalkBack gets the swipes as named actions on the head.
        excludeFromSemantics: true,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: (d) => _end(d, box.maxWidth),
        child: AnimatedBuilder(
          animation: _peek,
          builder: (context, child) {
            final dx = _dragging
                ? _give(_dx)
                : _leaving || _settle.isAnimating
                ? _dx
                : _give(_peekAt(_peek.value));
            return ClipRect(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: dx < 0
                          ? const SwipeStrip.skip()
                          : _left > 0
                          ? SwipeStrip.left(_left)
                          : widget.doneLabel == 'Go'
                          ? const SwipeStrip.go()
                          : const SwipeStrip.done(),
                    ),
                  ),
                  Transform.translate(offset: Offset(dx, 0), child: child),
                ],
              ),
            );
          },
          child: _card(),
        ),
      ),
    );
  }

  Widget _card() => DecoratedBox(
    decoration: const BoxDecoration(
      color: RhythmColors.accentSoft,
      boxShadow: [BoxShadow(color: Color(0x47042F2B), blurRadius: 16)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _head(),
        if (widget.items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ReadyItems(
              items: widget.items,
              asked: _asked,
              start: _pagePad + _railWidth,
              end: _pagePad,
              onMark: (i, status) => widget.onItem?.call(i, status),
            ),
          ),
      ],
    ),
  );

  Widget _head() => Semantics(
    container: true,
    label:
        '${widget.title}, now.'
        '${_left == 0 ? '' : ' ${itemsFirst(_left)}.'}'
        ' Swipe right for ${widget.doneLabel.toLowerCase()}'
        '${widget.onSkip == null ? '' : ', '
                  'left for ${widget.skipLabel.toLowerCase()}'}.',
    customSemanticsActions: {
      CustomSemanticsAction(label: widget.doneLabel): _done,
      if (widget.onSkip != null)
        CustomSemanticsAction(label: widget.skipLabel): widget.onSkip!,
    },
    excludeSemantics: true,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        _pagePad,
        16,
        _pagePad,
        widget.items.isEmpty ? 16 : 6,
      ),
      child: Row(
        children: [
          SizedBox(width: 20, child: Center(child: widget.marker)),
          const SizedBox(width: _railWidth - 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_asked && _left > 0)
                  Text(
                    itemsFirst(_left),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: RhythmColors.accentText,
                    ),
                  )
                else
                  widget.kick,
                const SizedBox(height: 6),
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                    letterSpacing: -0.6,
                    color: RhythmColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 14,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? RhythmColors.accent : RhythmColors.surface,
      border: filled
          ? null
          : Border.all(color: const Color(0xFFB8B8B2), width: 2),
    ),
  );
}

/// The current task's marker on the band: a ring.
class _Ring extends StatelessWidget {
  const _Ring();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: RhythmColors.surface,
      border: Border.all(color: RhythmColors.onAccent, width: 5),
    ),
  );
}

/// The flag at the end of the rail: the commitment.
class _Flag extends StatelessWidget {
  const _Flag({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _FlagPainter());
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = RhythmColors.onAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * s;
    canvas.drawPath(
      Path()
        ..moveTo(5 * s, 21 * s)
        ..lineTo(5 * s, 4 * s)
        ..lineTo(17 * s, 4 * s)
        ..lineTo(15 * s, 8 * s)
        ..lineTo(17 * s, 12 * s)
        ..lineTo(5 * s, 12 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(_FlagPainter old) => false;
}

/// "2 of 5 done · 14 min ahead" over the done bar; red when behind.
/// A quiet word to tap, with a full touch area.
class _QuietButton extends StatelessWidget {
  const _QuietButton({
    required this.text,
    required this.label,
    required this.onTap,
    this.color = RhythmColors.inkMuted,
  });

  final String text;

  /// What TalkBack says.
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15,
            height: 20 / 15,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status({required this.done, required this.total, required this.view});

  final int done;
  final int total;
  final GetReadyView view;

  @override
  Widget build(BuildContext context) {
    final behind = view.behind;
    final share = total == 0 ? 0.0 : done / total;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$done of $total',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(
                        text: ' done',
                        style: TextStyle(color: RhythmColors.inkMuted),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14, color: RhythmColors.ink),
                ),
                const Spacer(),
                Text(
                  view.paceLabel,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: behind ? _red : RhythmColors.accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        color: behind ? _behindTrack : RhythmColors.line,
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: math.max(0, math.min(1, share)),
                      heightFactor: 1,
                      child: ColoredBox(
                        color: behind ? _behindBar : RhythmColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
