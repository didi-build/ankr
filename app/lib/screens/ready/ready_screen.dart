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
// - With a trip (ADR 0043) the minutes are until you leave, and the last row is "Head out": swipe it
//   right to go, whatever is still open, and the list is over (ADR 0046). Without one the list is over
//   after its last task. Nobody is asked to say they arrived.
// - The time at the top is a button: it moves when to be there, for this list only (ADR 0046).
// - The arrow by the dots, like Back, shrinks the list into the small header over the app; "Log food"
//   above the status does that and opens Log food (ADR 0045).
// - Eating is a step like the others, except that swiped right it opens Log food, and left it is brought
//   along; once logged, a second swipe right finishes it. A line above "Log food" changes when to eat
//   (ADR 0047).
// - Opened with "Not starting yet" (ADR 0052), the band says "Not started" and has a Start button: no
//   step's time counts until it is tapped. Swiped right without it, the step is done all the same.
// - "+ Add a step" ends the rail's tasks: a step thought of along the way, for this list only (ADR 0048).
// - Fixed at the bottom: "N of M done", ahead or behind (red when behind), and a done bar.
// - Three quiet dots at the top open a sheet with "Not today", which lets the whole list go on a
//   day it doesn't happen: out of the way, and never one tap (Didi, 2026-12-23; ADR 0038).
// - Then, for a moment: a check that draws itself over "On your way. Left 2:21, 4 min early." (or "No
//   gym today."), with Undo, and the page closes by itself: no page of its own (Didi, 2026-12-22).
//
// - Started by hand with no set time (ADR 0042), the top counts the minutes of steps left and nothing
//   is late. Steps done earlier that day come first, ticked, with when; swiped left they say Do
//   again.
//
// - A routine started against a time (ADR 0044) counts down to being ready, ending on "I'm ready", or
//   to leaving. What was left out before Start is struck through, a tap away.
//
// Pure presentation: the checklist and the time come in, steps go out (ReadyPage wires them).

import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/not_done_swipe.dart';
import '../../ui/press.dart';
import '../../ui/reorder_handle.dart' show liftedRow;
import '../../ui/rhythm_button.dart';
import '../../view/any_time.dart' show whenDone;
import '../../view/eating.dart';
import '../../view/format.dart';
import '../../view/get_ready.dart';
import 'ready_items.dart';
import 'swipe_band.dart';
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
    this.meal,
    this.onEat,
    required this.now,
    required this.zone,
    required this.onStart,
    required this.onDone,
    required this.onSkip,
    required this.onPick,
    required this.onArrival,
    required this.onLeave,
    required this.onRetime,
    required this.onUndo,
    required this.onItem,
    required this.onMove,
    required this.onAdd,
    required this.onMore,
    required this.onReopen,
    required this.onLogFood,
    required this.onClose,
  });

  final ReadyRun run;

  /// The meal this list has to do with, or null: "Change" beside it is [onEat] (ADR 0047).
  final Meal? meal;
  final ValueChanged<Meal>? onEat;
  final int now;
  final String zone;

  /// Start, while [ReadyRun.waiting].
  final VoidCallback onStart;
  final VoidCallback onDone;
  final VoidCallback onSkip;
  final ValueChanged<String> onPick;

  /// Tapped "I'm ready" early.
  final VoidCallback onArrival;

  /// Tapped "Head out" early.
  final VoidCallback onLeave;

  /// The time at the top: opens the sheet that moves it.
  final VoidCallback onRetime;
  final ValueChanged<String> onUndo;

  /// Task [taskId]'s small item [index] is now [status].
  final void Function(String taskId, int index, ReadyStatus status) onItem;

  /// Task [taskId] is dragged to place [to], counted without it.
  final void Function(String taskId, int to) onMove;

  /// "+ Add a step"; not shown on a list that is full.
  final VoidCallback onAdd;

  /// The dots at the top: opens [NotTodaySheet].
  final VoidCallback onMore;

  /// Takes "No gym today" or "On your way" back.
  final VoidCallback onReopen;

  /// Opens Log food, with the list as the header over it (ADR 0045).
  final VoidCallback onLogFood;

  /// Shrinks the list into the header, or ends the page once it is over.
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
                  onAt: onRetime,
                  onMore: onMore,
                  onShrink: onClose,
                )
              : _Head.steps(
                  minutes: view.stepsLeft,
                  name: run.alone ? null : _name,
                  onMore: onMore,
                  onShrink: onClose,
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
          child: Column(
            children: [
              if (meal case final meal?)
                _MealLine(
                  title: meal.title,
                  line: wayLine(run),
                  onTap: () => onEat?.call(meal),
                ),
              _LogFood(onTap: onLogFood),
              const SizedBox(height: 14),
              _Status(done: run.doneCount, total: run.total, view: view),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rail(GetReadyView view) {
    Widget row(ReadyTask t) => t.id == run.current
        ? _Band(
            key: ValueKey('band-${t.id}'),
            kick: switch (t.loggedAt) {
              final at? => Text(
                'LOGGED ${clockTime(at, zone)}',
                style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
              ),
              null => _NowKick(
                minutes: t.minutes,
                risk: view.riskOf(t),
                waiting: run.waiting,
              ),
            },
            title: t.title,
            note: t.id != eatStepId
                ? null
                : !t.toLog
                ? 'Swipe right when you’ve finished'
                : view.behind
                ? 'Short on time? Swipe left to bring it'
                : 'Swipe right to log it',
            items: t.items,
            onItem: (i, status) => onItem(t.id, i, status),
            marker: run.waiting ? const _Dot(filled: false) : const _Ring(),
            onStart: run.waiting ? onStart : null,
            onDone: onDone,
            onSkip: t.loggedAt == null ? onSkip : null,
            doneLabel: t.toLog ? 'Log' : 'Done',
            skipLabel: t.toLog ? 'Bring' : 'Skip',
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
    // Nothing comes after the tasks where there is nowhere to head out to in time.
    final last = leaveAt != null
        ? _leaving(leaveAt)
        : run.aim == ReadyAim.ready
        ? _ready(view)
        : null;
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
            if (run.canAdd) _padded(_AddStep(onTap: onAdd)),
            ?last,
          ],
        ),
      ],
    );
  }

  static Widget _padded(Widget row) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _pagePad),
    child: row,
  );

  Widget _leaving(int leaveAt) => run.current == leave
      ? _Band(
          key: const ValueKey('band-leave'),
          kick: Text(
            'BY ${clockTime(leaveAt, zone)}',
            style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
          ),
          title: 'Head out',
          marker: const _Flag(size: 20),
          onDone: onDone,
          doneLabel: 'Go',
        )
      : _padded(
          _LastRow(
            title: 'Head out',
            at: clockTime(leaveAt, zone),
            onTap: onLeave,
          ),
        );

  Widget _ready(GetReadyView view) => run.current == arrival
      ? _Band(
          key: const ValueKey('band-arrival'),
          kick: Text(
            'BY ${clockTime(run.startAt, zone)} · ${view.arrivalLeft()}',
            style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
          ),
          title: "I'm ready",
          marker: const _Flag(size: 20),
          onDone: onDone,
          doneLabel: 'Ready',
        )
      : _padded(
          _LastRow(
            title: "I'm ready",
            at: clockTime(run.startAt, zone),
            onTap: onArrival,
          ),
        );

  String get _notToday =>
      run.oneTime ? 'Not today' : 'No ${run.name.toLowerCase()} today';

  Widget _finished(BuildContext context) {
    final ready = run.aim == ReadyAim.ready;
    final at = run.leftAt ?? run.arrivedAt;
    final leaveAt = run.leaveAt;
    final clock = at == null ? '' : clockTime(at, zone);
    return _Acknowledge(
      title: run.noGym
          ? (run.alone || run.aim != null ? 'Left for now.' : '$_notToday.')
          : leaveAt != null
          ? 'On your way.'
          : ready
          ? "You're ready."
          : 'All ready.',
      line: run.noGym || at == null
          ? null
          : leaveAt != null
          ? GetReadyView.finishLine('Left', clock, leaveAt, at)
          : ready
          ? GetReadyView.finishLine('Ready at', clock, run.startAt, at)
          : 'Done at $clock.',
      onUndo: run.noGym || run.leftAt != null ? onReopen : null,
      onEnd: onClose,
    );
  }
}

/// The end acknowledged: a sea circle pops in and its check draws itself, the words rise in,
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
    required this.onAt,
    required this.onMore,
    required this.onShrink,
  }) : name = null;

  /// Minutes of steps left, with no start; [name] is what for, if anything.
  const _Head.steps({
    required this.minutes,
    this.name,
    required this.onMore,
    required this.onShrink,
  }) : at = null,
       onAt = null,
       unit = null;

  final int minutes;

  /// "until gym", "until you leave", "late"; null without a start.
  final String? unit;
  final String? name;

  /// When that is ("at 8:30", "by 2:30"); null without a start.
  final String? at;

  /// A tap on it.
  final VoidCallback? onAt;
  final VoidCallback onMore;
  final VoidCallback onShrink;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      _countdown(),
      // Level with the top of the number, its touch area out to the page's edge.
      Positioned(
        top: -8,
        right: -16,
        child: Row(
          children: [
            _Shrink(onTap: onShrink),
            _More(onTap: onMore),
          ],
        ),
      ),
    ],
  );

  Widget _countdown() {
    final ready = at == null && minutes == 0;
    final forWhat = name == null ? '' : 'for the $name';
    final number = Semantics(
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
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: number),
        if (at case final at?)
          _Time(at: at, onTap: onAt!)
        else
          const Text(
            'no set time',
            style: TextStyle(fontSize: 14, color: RhythmColors.inkMuted),
          ),
      ],
    );
  }
}

/// A quiet arrow up: the list shrinks into the header over the app.
class _Shrink extends StatelessWidget {
  const _Shrink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'Shrink the list',
    child: const SizedBox.square(
      dimension: 48,
      child: Center(
        child: RotatedBox(
          quarterTurns: 2,
          child: RhythmIcon(
            RhythmIcons.chevronDown,
            size: 20,
            color: RhythmColors.inkMuted,
          ),
        ),
      ),
    ),
  );
}

/// "at 8:30": a tap changes it.
class _Time extends StatelessWidget {
  const _Time({required this.at, required this.onTap});

  final String at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$at. Change the time',
    child: ExcludeSemantics(
      child: SizedBox(
        height: 48,
        child: Align(
          alignment: Alignment.bottomRight,
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: RhythmColors.accentSoft,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Text(
              at,
              style: const TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w700,
                color: RhythmColors.accentText,
                fontFeatures: RhythmType.tabular,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// "Breakfast · Before I go, ~20 min", and Change.
class _MealLine extends StatelessWidget {
  const _MealLine({
    required this.title,
    required this.line,
    required this.onTap,
  });

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$title: $line. Change when to eat',
    child: ExcludeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: RhythmColors.ink,
                  ),
                  children: [
                    TextSpan(
                      text: ' · $line',
                      style: const TextStyle(
                        fontWeight: FontWeight.w400,
                        color: RhythmColors.inkMuted,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 15),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Change',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: RhythmColors.accentText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Eating doesn't wait for the list: Log food, one tap away.
class _LogFood extends StatelessWidget {
  const _LogFood({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'Log food',
    child: ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: BoxDecoration(
          color: RhythmColors.accentSoft,
          borderRadius: BorderRadius.circular(25),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RhythmIcon(
              RhythmIcons.food,
              size: 20,
              color: RhythmColors.onAccent,
            ),
            SizedBox(width: 10),
            Text(
              'Log food',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: RhythmColors.onAccent,
              ),
            ),
          ],
        ),
      ),
    ),
  );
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
  const _NowKick({
    required this.minutes,
    required this.risk,
    this.waiting = false,
  });

  final int minutes;
  final TaskRisk risk;
  final bool waiting;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        waiting ? 'NOT STARTED · ' : 'NOW · ',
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

/// "+ Add a step", its plus in the rail's place for a dot.
class _AddStep extends StatelessWidget {
  const _AddStep({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: 'Add a step',
    child: const ExcludeSemantics(
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            SizedBox(
              width: _railWidth,
              child: Align(
                alignment: Alignment.centerLeft,
                // Over the rail, as the dots are.
                child: ColoredBox(
                  color: RhythmColors.surface,
                  child: RhythmIcon(
                    RhythmIcons.plus,
                    size: 20,
                    color: RhythmColors.accentText,
                  ),
                ),
              ),
            ),
            Text(
              'Add a step',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: RhythmColors.accentText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The last thing on the list, "Head out" or "I'm ready", and by when.
class _LastRow extends StatelessWidget {
  const _LastRow({required this.title, required this.at, required this.onTap});

  final String title;
  final String at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$title, by $at',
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
            at,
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
    this.note,
    this.items = const [],
    this.onItem,
    required this.marker,
    this.onStart,
    required this.onDone,
    this.onSkip,
    required this.doneLabel,
    this.skipLabel = '',
  });

  final Widget kick;
  final String title;

  /// A line under the title: what a swipe does here, where it isn't the usual.
  final String? note;

  /// The task's small items, under its name; [onItem] takes what happened to one.
  final List<ReadyItem> items;
  final void Function(int index, ReadyStatus status)? onItem;
  final Widget marker;

  /// Shows Start: the task hasn't begun.
  final VoidCallback? onStart;
  final VoidCallback onDone;

  /// Null where there is nothing to skip: it doesn't move left.
  final VoidCallback? onSkip;
  final String doneLabel;
  final String skipLabel;

  @override
  State<_Band> createState() => _BandState();
}

class _BandState extends State<_Band> {
  /// Swiped done with small items still open: the kick asks for them.
  bool _asked = false;

  int get _left => widget.items.where((i) => i.open).length;

  void _ask() {
    setState(() => _asked = true);
    SemanticsService.sendAnnouncement(
      View.of(context),
      itemsFirst(_left),
      Directionality.of(context),
    ).ignore();
  }

  @override
  Widget build(BuildContext context) => SwipeBand(
    onDone: widget.onDone,
    onSkip: widget.onSkip,
    itemsLeft: _left,
    onItemsLeft: _ask,
    right: switch (widget.doneLabel) {
      'Go' => const SwipeStrip.go(),
      'Log' => const SwipeStrip.log(),
      _ => const SwipeStrip.done(),
    },
    left: widget.skipLabel == 'Bring'
        ? const SwipeStrip.bring()
        : const SwipeStrip.skip(),
    returns: widget.doneLabel == 'Log',
    peek: widget.onStart == null,
    child: _card(),
  );

  Widget _card() => DecoratedBox(
    decoration: const BoxDecoration(
      color: RhythmColors.accentSoft,
      boxShadow: [BoxShadow(color: Color(0x47042F2B), blurRadius: 16)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _head(),
        if (widget.onStart case final start?)
          Padding(
            padding: EdgeInsets.fromLTRB(
              _pagePad + _railWidth,
              widget.items.isEmpty ? 0 : 6,
              _pagePad,
              16,
            ),
            child: RhythmButton(
              label: 'Start',
              variant: RhythmButtonVariant.accent,
              size: RhythmButtonSize.lg,
              full: true,
              onPressed: start,
            ),
          ),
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
        '${widget.title}, ${widget.onStart == null ? 'now' : 'not started'}.'
        '${_left == 0 ? '' : ' ${itemsFirst(_left)}.'}'
        ' Swipe right for ${widget.doneLabel.toLowerCase()}'
        '${widget.onSkip == null ? '' : ', '
                  'left for ${widget.skipLabel.toLowerCase()}'}.',
    customSemanticsActions: {
      CustomSemanticsAction(label: widget.doneLabel): _left == 0
          ? widget.onDone
          : _ask,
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
                if (widget.note case final note?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      note,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        color: RhythmColors.accentSoftText,
                      ),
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

/// The flag at the end of the rail.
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
