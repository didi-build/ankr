// One day on Looking back › Photos (components/day-strip): each log's dot sits at its true time
// on a 6 am to 2 am line; photos and times alternate above and below the line, each joined to its
// dot by a short stem (lib/view/lanes.dart places them). A commitment (the gym) is a tile among
// them at its arrival time, with its tasks done (ADR 0031).
//
// A tap on any of them opens it inside the card, under the line; a sideways swipe there moves to
// the day's next or previous one, food or gym, and a second tap closes it (Didi, 2026-12-22).

import 'package:flutter/widgets.dart';

import '../data/models.dart' show DayRun;
import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/days.dart';
import '../view/lanes.dart';
import '../view/routine_history.dart';
import '../shell/nav_bar.dart';
import 'day_detail.dart';
import 'inline_pager.dart';
import 'motion.dart';
import 'photo_stack.dart';
import 'press.dart';

class DayStrip extends StatefulWidget {
  const DayStrip({
    super.key,
    required this.day,
    this.onEditLog,
    this.onDeleteRun,
  });

  final DayStripData day;

  /// Edit on an opened log.
  final ValueChanged<DayLog>? onEditLog;

  /// Takes an opened commitment, called [name], off this day (ADR 0040).
  final void Function(DayRun run, String name)? onDeleteRun;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip>
    with SingleTickerProviderStateMixin {
  /// What is open under the line, by log or run id.
  String? _open;
  final _detail = GlobalKey();

  /// How far what's open has unfolded; it folds back before it goes.
  late final _fold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 160),
  );
  late final _unfold = CurvedAnimation(
    parent: _fold,
    curve: RhythmCurves.easeOut,
    reverseCurve: RhythmCurves.easeOut.flipped,
  );

  @override
  void dispose() {
    _unfold.dispose();
    _fold.dispose();
    super.dispose();
  }

  DayStripData get day => widget.day;

  /// Logs and commitments in time order.
  List<Object> get _items =>
      <Object>[...day.logs, ...day.commitments]
        ..sort((a, b) => _hour(a).compareTo(_hour(b)));

  void _tap(String id) {
    // A tap while it folds away brings it back.
    final folding = _fold.status == AnimationStatus.reverse;
    if (_open != id || folding) {
      setState(() => _open = id);
      if (folding) _unfoldNow();
      return;
    }
    if (_still) {
      _fold.value = 0;
      setState(() => _open = null);
      return;
    }
    _fold.reverse().then((_) {
      if (mounted) setState(() => _open = null);
    });
  }

  /// Once the opened item has its height: unfolds it, then scrolls it into view.
  void _unfoldNow() {
    if (_still) {
      _fold.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
      return;
    }
    _fold.forward().then((_) => _reveal());
  }

  /// Scrolls the page just enough to show what opened, clear of the nav floating over the list.
  void _reveal() {
    final box = _detail.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox) return;
    final covered = navBarHeight + MediaQuery.paddingOf(context).bottom + 20;
    box.showOnScreen(
      rect: Offset.zero & Size(box.size.width, box.size.height + covered),
      duration: _still ? Duration.zero : const Duration(milliseconds: 260),
      curve: RhythmCurves.easeOut,
    );
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Line position and stem ends, in px from the track's top (DayStrip.css).
  static const _lineY = 72.0;
  static const _stemAboveTop = 56.0;
  static const _stemBelowBottom = 89.0;

  static const _small = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: RhythmColors.inkMuted,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final open = items.indexWhere((i) => _id(i) == _open);
    // What was open is gone (deleted): an Undo brings it back closed.
    if (open < 0 && _open != null) {
      _open = null;
      _fold.value = 0;
    }
    return RhythmEnter.rise(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              offset: Offset(0, 1),
              blurRadius: 2,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    day.label,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: RhythmColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(day.meta, style: _small),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, box) => _track(items, box.maxWidth),
            ),
            const SizedBox(height: 6),
            Text(day.gaps, style: _small),
            for (final c in day.commitments) ...[
              const SizedBox(height: 4),
              Text(
                c.caption,
                style: _small.copyWith(
                  fontWeight: FontWeight.w700,
                  color: RhythmColors.accentText,
                ),
              ),
            ],
            if (open >= 0)
              SizeTransition(
                sizeFactor: _unfold,
                alignment: Alignment.topCenter,
                child: InlinePager(
                  key: _detail,
                  ids: [for (final i in items) _id(i)],
                  page: open,
                  onPage: (i) => setState(() => _open = _id(items[i])),
                  onMeasured: _unfoldNow,
                  pageBuilder: (context, i) => switch (items[i]) {
                    final DayLog log => LogDetail(
                      log: log,
                      onEdit: widget.onEditLog == null
                          ? null
                          : () => widget.onEditLog!(log),
                    ),
                    final CommitmentDay c => CommitmentDetail(
                      commitment: c,
                      day: dayInLine(day.label),
                      onDelete: widget.onDeleteRun == null
                          ? null
                          : () => widget.onDeleteRun!(c.run, c.name),
                    ),
                    _ => const SizedBox(),
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _track(List<Object> items, double width) {
    final places = placeLogs([for (final i in items) _hour(i)], width);
    final hasBelow = places.any((p) => p.lane == Lane.below);
    return SizedBox(
      height: hasBelow ? 148 : 82,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 71,
            height: 2,
            child: ColoredBox(color: RhythmColors.line),
          ),
          Positioned.fill(child: CustomPaint(painter: _Stems(places))),
          for (final p in places)
            Positioned(
              left: p.dotX - 5,
              top: 67,
              width: 10,
              height: 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: RhythmColors.ink,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: RhythmColors.surface,
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
              ),
            ),
          for (final (i, item) in items.indexed)
            Positioned(
              left: places[i].itemX - itemWidth / 2,
              top: places[i].lane == Lane.above ? 0 : 91,
              width: itemWidth,
              child: switch (item) {
                final DayLog log => Press(
                  onTap: () => _tap(log.id),
                  label: '${log.name} at ${log.time}',
                  child: _Log(
                    log: log,
                    open: _open == log.id,
                    above: places[i].lane == Lane.above,
                  ),
                ),
                final CommitmentDay c => Press(
                  onTap: () => _tap(c.id),
                  label:
                      '${c.caption}. ${_open == c.id ? 'Hide' : 'Show'} tasks',
                  child: _Commitment(
                    commitment: c,
                    open: _open == c.id,
                    above: places[i].lane == Lane.above,
                  ),
                ),
                _ => const SizedBox(),
              },
            ),
        ],
      ),
    );
  }
}

double _hour(Object item) => switch (item) {
  final DayLog l => l.hour,
  final CommitmentDay c => c.hour,
  _ => 0,
};

String _id(Object item) => switch (item) {
  final DayLog l => l.id,
  final CommitmentDay c => c.id,
  _ => '',
};

/// A commitment's tile: a flag and "3/5"; its time. A check in place of the flag on a routine done
/// without its commitment.
class _Commitment extends StatelessWidget {
  const _Commitment({
    required this.commitment,
    required this.open,
    required this.above,
  });

  final CommitmentDay commitment;
  final bool open;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final c = commitment;
    const ink = RhythmColors.onAccent;
    final tile = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: RhythmColors.accentSoft,
        borderRadius: BorderRadius.circular(9),
        border: open ? Border.all(color: ink, width: 2) : null,
      ),
      child: Stack(
        children: [
          Positioned(
            left: 5,
            top: 5,
            child: c.arrival == null
                ? const RhythmIcon(RhythmIcons.check, size: 12, color: ink)
                : const SizedBox(
                    width: 9,
                    height: 11,
                    child: CustomPaint(painter: _FlagPainter(ink)),
                  ),
          ),
          Positioned(
            right: 4,
            bottom: 3,
            child: Text(
              c.count,
              style: TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: ink,
                fontFeatures: RhythmType.tabular,
              ),
            ),
          ),
        ],
      ),
    );
    final time = Text(
      c.time,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 11,
        height: 14 / 11,
        fontWeight: FontWeight.w700,
        color: RhythmColors.ink,
        fontFeatures: RhythmType.tabular,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: above
          ? [tile, const SizedBox(height: 5), time]
          : [time, const SizedBox(height: 5), tile],
    );
  }
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(1, 0.5), Offset(1, size.height - 0.5), paint);
    canvas.drawPath(
      Path()
        ..moveTo(2, 0.5)
        ..lineTo(size.width, 3)
        ..lineTo(2, 6)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_FlagPainter old) => old.color != color;
}

class _Log extends StatelessWidget {
  const _Log({required this.log, required this.open, required this.above});

  final DayLog log;
  final bool open;
  final bool above;

  @override
  Widget build(BuildContext context) {
    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        PhotoStack(photos: log.photos, size: 34, small: true),
        // Under the count badge's corner the ring would cross it, so it sits just outside.
        if (open)
          Positioned.fill(
            left: -3,
            top: -3,
            right: -3,
            bottom: -3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: RhythmColors.onAccent, width: 2),
              ),
            ),
          ),
      ],
    );
    final time = Text(
      log.time,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 11,
        height: 14 / 11,
        fontWeight: FontWeight.w700,
        color: RhythmColors.ink,
        fontFeatures: RhythmType.tabular,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: above
          ? [stack, const SizedBox(height: 5), time]
          : [time, const SizedBox(height: 5), stack],
    );
  }
}

/// The short stems from each log to its dot, leaning when the photo slid over.
class _Stems extends CustomPainter {
  const _Stems(this.places);

  final List<LogPlace> places;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = RhythmColors.ink
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final p in places) {
      if (p.lane == Lane.above) {
        canvas.drawLine(
          Offset(p.itemX, _DayStripState._stemAboveTop),
          Offset(p.dotX, _DayStripState._lineY - 5),
          paint,
        );
      } else {
        canvas.drawLine(
          Offset(p.dotX, _DayStripState._lineY + 5),
          Offset(p.itemX, _DayStripState._stemBelowBottom),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Stems old) => old.places != places;
}
