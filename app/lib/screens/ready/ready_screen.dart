// The get-ready checklist (ADR 0031; the locked board screen, Didi 2026-12-19/20): what a
// commitment alarm's Start opens.
//
// - Top: the minutes until the commitment, big ("38 min until gym"), and its time.
// - The rail: every task in order. Done ones are ticked and muted; skipped ones struck through;
//   open ones show "~N min", olive-gold when you'd start but not finish them in time and red when
//   you'd never reach them. Tap any task that isn't done to make it current. Swipe a done one
//   left for Not done, if it was ticked by mistake (Didi, 2026-12-22).
// - The current task is a soft sea band across the rail: swipe it right for done, left to skip.
//   DONE and SKIP show in the strips under it as it moves; it peeks right, then left, now and
//   then, so the swipe explains itself (not with reduced motion).
// - The last row is "I'm at the gym": current after the tasks (or tapped early); swipe right to
//   arrive, left for no gym today.
// - Fixed at the bottom: "N of M done", ahead or behind (red when behind), and a done bar.
// - Then, for a moment: a check that draws itself over "At the gym. Arrived 8:14, 16 min early."
//   (or "No gym today."), and the page closes by itself: no page of its own (Didi, 2026-12-22).
//
// Pure presentation: the checklist and the time come in, steps go out (ReadyPage wires them).

import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/press.dart';
import '../../view/format.dart';
import '../../view/get_ready.dart';

const _gold = Color(0xFFB09C00);
const _red = Color(0xFFA33B30);
const _behindTrack = Color(0xFFF3DEDB);
const _behindBar = Color(0xFFC2564A);
const _skipStrip = Color(0xFFD6D6D1);
const _skipInk = Color(0xFF3A3A36);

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
    required this.onUndo,
    required this.onClose,
  });

  final ReadyRun run;
  final int now;
  final String zone;
  final VoidCallback onDone;
  final VoidCallback onSkip;
  final ValueChanged<String> onPick;
  final VoidCallback onArrival;
  final ValueChanged<String> onUndo;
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

  String get _name => inLine(run.name);

  Widget _checklist(BuildContext context, GetReadyView view) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
          child: _Head(
            minutes: view.minutesLeft,
            name: _name,
            at: clockTime(run.startAt, zone),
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
          child: _Status(
            done: run.doneCount,
            total: run.tasks.length,
            view: view,
          ),
        ),
      ],
    );
  }

  Widget _rail(GetReadyView view) {
    final rows = <Widget>[
      for (final t in run.tasks)
        if (t.id == run.current)
          _Band(
            key: ValueKey('band-${t.id}'),
            kick: _NowKick(minutes: t.minutes, risk: view.riskOf(t)),
            title: t.name,
            items: t.items,
            marker: const _Ring(),
            onDone: onDone,
            onSkip: onSkip,
            doneLabel: 'Done',
            skipLabel: 'Skip',
          )
        else
          t.status == ReadyStatus.done
              ? _DoneRow(
                  key: ValueKey('done-${t.id}'),
                  task: t,
                  onUndo: () => onUndo(t.id),
                )
              : _padded(
                  _TaskRow(
                    task: t,
                    risk: view.riskOf(t),
                    onTap: () => onPick(t.id),
                  ),
                ),
      if (run.current == arrival)
        _Band(
          key: const ValueKey('band-arrival'),
          kick: Text(
            '${_name.toUpperCase()} AT ${clockTime(run.startAt, zone)} · '
            '${view.arrivalLeft()}',
            style: RhythmType.kick.copyWith(color: RhythmColors.accentText),
          ),
          title: _arrivalTitle,
          marker: const _Flag(size: 20),
          onDone: onDone,
          onSkip: onSkip,
          doneLabel: 'Arrived',
          skipLabel: 'No ${run.name.toLowerCase()} today',
        )
      else
        _padded(
          _ArrivalRow(
            title: _arrivalTitle,
            at: clockTime(run.startAt, zone),
            onTap: onArrival,
          ),
        ),
    ];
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
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
      ],
    );
  }

  static Widget _padded(Widget row) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _pagePad),
    child: row,
  );

  String get _arrivalTitle => "I'm at the ${run.name.toLowerCase()}";

  Widget _finished(BuildContext context) {
    final arrived = run.arrivedAt;
    final line = run.noGym || arrived == null
        ? null
        : GetReadyView.arrivedLine(
            clockTime(arrived, zone),
            run.startAt,
            arrived,
          );
    return _Acknowledge(
      title: run.noGym
          ? 'No ${run.name.toLowerCase()} today.'
          : 'At the ${run.name.toLowerCase()}.',
      line: line,
      onEnd: onClose,
    );
  }
}

/// The arrival acknowledged: a sea circle pops in and its check draws itself, the words rise in,
/// and a moment later the page closes. Still under reduced motion; read out by TalkBack.
class _Acknowledge extends StatefulWidget {
  const _Acknowledge({required this.title, this.line, required this.onEnd});

  final String title;
  final String? line;
  final VoidCallback onEnd;

  /// How long it shows before the page closes.
  static const hold = Duration(milliseconds: 1700);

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
    Future<void>.delayed(_Acknowledge.hold, () {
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

/// A done task. Swipe it left and a Not done button shows at its end; a tap there opens it again
/// (ticked by mistake). Swipe back, or tap the row, to hide the button.
class _DoneRow extends StatefulWidget {
  const _DoneRow({super.key, required this.task, required this.onUndo});

  final ReadyTask task;
  final VoidCallback onUndo;

  @override
  State<_DoneRow> createState() => _DoneRowState();
}

class _DoneRowState extends State<_DoneRow>
    with SingleTickerProviderStateMixin {
  static const _reveal = 112.0;
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    upperBound: _reveal,
  );

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _settle({bool? open}) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final target = (open ?? _open.value > _reveal / 2) ? _reveal : 0.0;
    if (reduced) {
      _open.value = target;
    } else {
      _open.animateTo(target, curve: RhythmCurves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    return Semantics(
      label: '${task.name}, done',
      excludeSemantics: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Not done'): widget.onUndo,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (d) => _open.value -= d.delta.dx,
        onHorizontalDragEnd: (d) {
          final speed = d.velocity.pixelsPerSecond.dx;
          _settle(open: speed < -600 ? true : (speed > 600 ? false : null));
        },
        onTap: () => _settle(open: false),
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, child) => Stack(
              children: [
                if (_open.value > 0)
                  Positioned(
                    right: _pagePad,
                    top: 0,
                    bottom: 0,
                    child: Opacity(
                      opacity: (_open.value / _reveal).clamp(0.0, 1.0),
                      child: Center(
                        child: Press(
                          onTap: _open.value > _reveal / 2
                              ? widget.onUndo
                              : null,
                          label: 'Mark ${task.name} not done',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: RhythmColors.ink,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Not done',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RhythmColors.surface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(-_open.value, 0),
                  child: child,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _pagePad),
              child: _TaskRow(task: task, risk: TaskRisk.fits, onTap: () {}),
            ),
          ),
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.minutes, required this.name, required this.at});

  final int minutes;
  final String name;
  final String at;

  @override
  Widget build(BuildContext context) {
    final late = minutes < 0;
    return Semantics(
      label: late
          ? '${-minutes} minutes late for $name'
          : '$minutes minutes until $name',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '${minutes.abs()}',
            style: const TextStyle(
              fontSize: 80,
              fontWeight: FontWeight.w800,
              letterSpacing: -2.4,
              height: 1,
              fontFeatures: RhythmType.tabular,
              color: RhythmColors.ink,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              late ? 'min\nlate' : 'min\nuntil $name',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: RhythmColors.ink,
              ),
            ),
          ),
          Text(
            'at $at',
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
  const _TaskRow({required this.task, required this.risk, required this.onTap});

  final ReadyTask task;
  final TaskRisk risk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = task.status == ReadyStatus.done;
    final skipped = task.status == ReadyStatus.skipped;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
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
                color: done || skipped
                    ? RhythmColors.inkMuted
                    : RhythmColors.ink,
                decoration: skipped ? TextDecoration.lineThrough : null,
                decorationColor: RhythmColors.inkMuted,
              ),
            ),
          ),
          if (task.open) _Minutes(minutes: task.minutes, risk: risk),
        ],
      ),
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
          : '${task.name}. Do it now',
      child: row,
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
  final String at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$title, at $at',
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

/// The current item: a soft sea band across the rail, swiped right (done) or left (skip).
class _Band extends StatefulWidget {
  const _Band({
    super.key,
    required this.kick,
    required this.title,
    this.items = const [],
    required this.marker,
    required this.onDone,
    required this.onSkip,
    required this.doneLabel,
    required this.skipLabel,
  });

  final Widget kick;
  final String title;

  /// The task's small items, one a line under its name.
  final List<String> items;
  final Widget marker;
  final VoidCallback onDone;
  final VoidCallback onSkip;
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
    final goLeft = _dx < -width * 0.35 || (speed < -900 && _dx < 0);
    _animateTo(
      goRight
          ? width
          : goLeft
          ? -width
          : 0,
      () {
        if (goRight) widget.onDone();
        if (goLeft) widget.onSkip();
      },
    );
    if (goRight || goLeft) _leaving = true;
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
    return Semantics(
      label:
          '${widget.title}, now.'
          '${widget.items.isEmpty ? '' : ' Also: ${widget.items.join(', ')}.'}'
          ' Swipe right for ${widget.doneLabel.toLowerCase()}, '
          'left for ${widget.skipLabel.toLowerCase()}.',
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.doneLabel): widget.onDone,
        CustomSemanticsAction(label: widget.skipLabel): widget.onSkip,
      },
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          onHorizontalDragStart: _start,
          onHorizontalDragUpdate: _update,
          onHorizontalDragEnd: (d) => _end(d, box.maxWidth),
          child: AnimatedBuilder(
            animation: _peek,
            builder: (context, child) {
              final dx = _dragging || _leaving || _settle.isAnimating
                  ? _dx
                  : _peekAt(_peek.value);
              return ClipRect(
                child: Stack(
                  children: [
                    Positioned.fill(child: _Strips(showingDone: dx >= 0)),
                    Transform.translate(offset: Offset(dx, 0), child: child),
                  ],
                ),
              );
            },
            child: _card(),
          ),
        ),
      ),
    );
  }

  Widget _card() => DecoratedBox(
    decoration: const BoxDecoration(
      color: RhythmColors.accentSoft,
      boxShadow: [BoxShadow(color: Color(0x47042F2B), blurRadius: 16)],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(_pagePad, 16, _pagePad, 16),
      child: Row(
        children: [
          SizedBox(width: 20, child: Center(child: widget.marker)),
          const SizedBox(width: _railWidth - 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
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
                for (final item in widget.items)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '· $item',
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.25,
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

/// What shows under the band as it moves: DONE (sea, left) or SKIP (grey, right).
class _Strips extends StatelessWidget {
  const _Strips({required this.showingDone});

  final bool showingDone;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: showingDone ? RhythmColors.accent : _skipStrip,
    child: Align(
      alignment: showingDone ? Alignment.centerLeft : Alignment.centerRight,
      child: SizedBox(
        width: 30,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CustomPaint(
              size: const Size(16, 16),
              painter: _MarkPainter(
                check: showingDone,
                color: showingDone ? RhythmColors.onAccent : _skipInk,
              ),
            ),
            const SizedBox(height: 5),
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                showingDone ? 'DONE' : 'SKIP',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                  color: showingDone ? RhythmColors.onAccent : _skipInk,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({required this.check, required this.color});

  final bool check;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (check) {
      path
        ..moveTo(5 * s, 12 * s)
        ..lineTo(10 * s, 17 * s)
        ..lineTo(19 * s, 7 * s);
    } else {
      path
        ..moveTo(6 * s, 6 * s)
        ..lineTo(18 * s, 18 * s)
        ..moveTo(18 * s, 6 * s)
        ..lineTo(6 * s, 18 * s);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.check != check || old.color != color;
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
