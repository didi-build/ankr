// Today's entries as full-screen pages (components/entry-pager): swipe sideways or use the step
// buttons, tap the stack to see each photo. It grows out of the tapped card and closes by sliding
// down like a sheet (Didi, 2026-12-15); a downward drag past 110 px, or a flick, closes it too.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/today.dart';
import 'chip.dart';
import 'edit_pill.dart';
import 'photo.dart';
import 'press.dart';

/// Grow from the card, then close as a sheet (rhythm.css curves).
const growMs = 420;
const closeMs = 320;

/// A downward drag past this, or a flick faster than [closeFlick] (px per ms), closes.
const closeDragPx = 110.0;
const closeFlick = 0.5;

/// Past 160 px the pager follows the finger at half speed, so it feels elastic.
double elasticDrag(double raw) {
  final y = math.max(0.0, raw);
  return y < 160 ? y : 160 + (y - 160) * 0.5;
}

class EntryPager extends StatefulWidget {
  const EntryPager({
    super.key,
    required this.entries,
    this.startIndex = 0,
    this.cardRect,
    this.onChange,
    this.onEdit,
    this.onClosing,
    this.onClose,
  });

  final List<PagerEntry> entries;
  final int startIndex;

  /// Where entry [id]'s card is, in global coordinates; the pager grows from it. Null (or a card
  /// that can't be found) opens without growing.
  final Rect? Function(String id)? cardRect;

  /// The page moved to another entry (the screen hides that entry's card while open).
  final ValueChanged<int>? onChange;

  /// Edit, or a tap on the note.
  final ValueChanged<PagerEntry>? onEdit;

  /// Closing started: the screen brings its nav and the card back while the pager slides away.
  final VoidCallback? onClosing;

  /// Closing finished: remove the pager.
  final VoidCallback? onClose;

  @override
  State<EntryPager> createState() => EntryPagerState();
}

class EntryPagerState extends State<EntryPager> with TickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.startIndex);
  late int _current = widget.startIndex;
  late final _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: growMs),
  );
  late final _close = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: closeMs),
  );
  late final _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// The card the pager grew from, in the pager's own coordinates.
  Rect? _from;
  double _dragRaw = 0;
  double _settleFrom = 0;
  bool _dragging = false;

  /// The drag's first and latest event times, from the touch events themselves (not the wall
  /// clock, which a busy frame or a test can stretch or shrink).
  Duration? _dragStartAt;
  Duration? _dragLastAt;
  bool _closing = false;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  double get _dragY => _dragging
      ? elasticDrag(_dragRaw)
      : _settleFrom * (1 - RhythmCurves.easeOut.transform(_settle.value));

  @override
  void initState() {
    super.initState();
    _settle.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = widget.entries[widget.startIndex].id;
      final card = widget.cardRect?.call(id);
      final box = context.findRenderObject() as RenderBox?;
      if (card != null && box != null && !_still) {
        final origin = box.localToGlobal(Offset.zero);
        setState(() => _from = card.shift(-origin));
        _grow.forward();
      } else {
        _grow.value = 1;
      }
    });
  }

  @override
  void dispose() {
    if (!_closed.isCompleted) _closed.complete();
    _pages.dispose();
    _grow.dispose();
    _close.dispose();
    _settle.dispose();
    super.dispose();
  }

  final _closed = Completer<void>();

  /// Slides the pager away, then tells the screen. Back, the close button and a drag call it.
  /// Settles once it is gone.
  Future<void> close() {
    if (_closing) return _closed.future;
    _closing = true;
    widget.onClosing?.call();
    if (_still) {
      _gone();
      return _closed.future;
    }
    _settleFrom = _dragY;
    _dragging = false;
    _close.forward().whenComplete(() {
      if (mounted) _gone();
    });
    setState(() {});
    return _closed.future;
  }

  void _gone() {
    widget.onClose?.call();
    _closed.complete();
  }

  void _go(int delta) => _pages.animateToPage(
    _current + delta,
    duration: const Duration(milliseconds: 380),
    curve: RhythmCurves.easeMove,
  );

  // --- Drag down to close ------------------------------------------------------------------------

  bool get _canDrag => !_closing && _grow.value == 1;

  void _dragBy(double dy, Duration? at) {
    if (!_canDrag) return;
    if (!_dragging) {
      if (dy <= 0) return;
      _dragging = true;
      _dragRaw = 0;
      _dragStartAt = at;
      _settle.value = 1;
    }
    _dragLastAt = at;
    setState(() => _dragRaw = math.max(0, _dragRaw + dy));
  }

  void _release([double velocityPxPerS = 0]) {
    if (!_dragging) return;
    final y = elasticDrag(_dragRaw);
    // The release velocity, or the drag's average speed where the events carry times (a drag
    // handed over from a scroll view can report too little velocity).
    final start = _dragStartAt;
    final last = _dragLastAt;
    final average = start == null || last == null
        ? 0.0
        : y / math.max(1, (last - start).inMilliseconds);
    final speed = math.max(velocityPxPerS / 1000, average);
    _settleFrom = y;
    _dragging = false;
    if (y > closeDragPx || speed > closeFlick) {
      close();
    } else {
      _settle.forward(from: 0);
      setState(() {});
    }
  }

  /// A page's scroll view at its top hands downward drags to the pager.
  bool _onScroll(ScrollNotification n) {
    // The pages' own scroll views (the page view itself scrolls sideways).
    if (n.metrics.axis != Axis.vertical) return false;
    switch (n) {
      // Past the top, a drag down pulls the pager; back up, it lets go of it.
      case OverscrollNotification(:final overscroll, :final dragDetails?):
        _dragBy(-overscroll, dragDetails.sourceTimeStamp);
      case ScrollEndNotification(:final dragDetails):
        _release(dragDetails?.velocity.pixelsPerSecond.dy ?? 0);
      default:
    }
    return false;
  }

  /// The handle, head and foot drag the pager directly.
  Widget _draggable(Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragUpdate: (d) => _dragBy(d.delta.dy, d.sourceTimeStamp),
    onVerticalDragEnd: (d) => _release(d.velocity.pixelsPerSecond.dy),
    onVerticalDragCancel: _release,
    child: child,
  );

  // --- Drawing -----------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final atFirst = _current == 0;
    final atLast = _current >= entries.length - 1;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final top = MediaQuery.paddingOf(context).top;

    final body = ColoredBox(
      color: RhythmColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _draggable(
            Padding(
              padding: EdgeInsets.only(top: top),
              child: Column(
                children: [
                  const SizedBox(
                    height: 30,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: SizedBox(
                        width: 40,
                        height: 5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: RhythmColors.rail,
                            borderRadius: BorderRadius.all(Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Press(
                              onTap: close,
                              label: 'Close',
                              child: const SizedBox.square(
                                dimension: 44,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: RhythmColors.ground,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: RhythmIcon(
                                      RhythmIcons.chevronDown,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        _Dots(count: entries.length, current: _current),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: widget.onEdit == null
                                ? null
                                : EditPill(
                                    what: entries[_current].name,
                                    onTap: () =>
                                        widget.onEdit!(entries[_current]),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: PageView(
                controller: _pages,
                onPageChanged: (i) {
                  setState(() => _current = i);
                  widget.onChange?.call(i);
                },
                children: [
                  for (final e in entries)
                    _Page(entry: e, onEdit: widget.onEdit),
                ],
              ),
            ),
          ),
          _draggable(
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 30 + bottom),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Step(
                    label: atFirst ? 'Start' : entries[_current - 1].name,
                    previous: true,
                    onTap: atFirst ? null : () => _go(-1),
                  ),
                  _Step(
                    label: atLast ? 'Latest' : entries[_current + 1].name,
                    previous: false,
                    onTap: atLast ? null : () => _go(1),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Entries for today',
      child: LayoutBuilder(
        builder: (context, box) {
          final full = Offset.zero & box.biggest;
          return AnimatedBuilder(
            animation: Listenable.merge([_grow, _close, _settle]),
            child: body,
            builder: (context, body) {
              final grow = RhythmCurves.easeMove.transform(_grow.value);
              final from = _from;
              final rect = from == null ? full : Rect.lerp(from, full, grow)!;
              final shut = RhythmCurves.easeSheet.transform(_close.value);
              final y = _closing
                  ? _settleFrom + (box.maxHeight - _settleFrom) * shut
                  : _dragY;
              final radius = from != null && _grow.value < 1
                  ? 14 * (1 - grow)
                  : (y > 0 || _closing ? 28.0 : 0.0);
              // The content fades in as the pager grows from the card (`.is-card` → open).
              final fade = from == null
                  ? 1.0
                  : RhythmCurves.easeOut.transform(
                      ((_grow.value * growMs - 120) / 260).clamp(0, 1),
                    );
              return Transform.translate(
                offset: Offset(0, y),
                child: ClipRRect(
                  clipper: _RectClipper(rect, radius),
                  child: Opacity(opacity: fade, child: body),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RectClipper extends CustomClipper<RRect> {
  const _RectClipper(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_RectClipper old) =>
      old.rect != rect || old.radius != radius;
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: RhythmCurves.easeOut,
              width: i == current ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == current ? RhythmColors.ink : RhythmColors.rail,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.previous, this.onTap});

  final String label;
  final bool previous;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final icon = RhythmIcon(
      previous ? RhythmIcons.chevronLeft : RhythmIcons.chevronRight,
      size: 18,
    );
    final text = Text(
      label,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: RhythmColors.ink,
      ),
    );
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Press(
        onTap: onTap,
        label: label,
        child: Container(
          height: 48,
          padding: previous
              ? const EdgeInsets.fromLTRB(12, 0, 18, 0)
              : const EdgeInsets.fromLTRB(18, 0, 12, 0),
          decoration: BoxDecoration(
            color: RhythmColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: RhythmColors.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: previous
                ? [icon, const SizedBox(width: 4), text]
                : [text, const SizedBox(width: 4), icon],
          ),
        ),
      ),
    );
  }
}

/// One entry, full screen.
class _Page extends StatelessWidget {
  const _Page({required this.entry, this.onEdit});

  final PagerEntry entry;
  final ValueChanged<PagerEntry>? onEdit;

  static const _note = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 17,
    height: 1.45,
    fontWeight: FontWeight.w500,
    color: RhythmColors.ink,
  );

  @override
  Widget build(BuildContext context) {
    final count = entry.photos.length;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      dragStartBehavior: DragStartBehavior.down,
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 10),
            child: _PagerStack(photos: entry),
          ),
          const SizedBox(height: 14),
          Text(
            '${entry.time} · ${entry.dateLabel}'.toUpperCase(),
            style: RhythmType.kick.copyWith(fontFeatures: RhythmType.tabular),
          ),
          const SizedBox(height: 14),
          Text(
            entry.name,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 40,
              height: 1,
              fontWeight: FontWeight.w800,
              letterSpacing: 40 * -0.02,
              color: RhythmColors.ink,
            ),
          ),
          if (onEdit case final edit?) ...[
            const SizedBox(height: 14),
            Press(
              onTap: () => edit(entry),
              label: entry.note.isEmpty
                  ? 'Add a note'
                  : '${entry.note}. Edit the note',
              child: ExcludeSemantics(
                child: Text(
                  entry.note.isEmpty ? 'Add a note' : entry.note,
                  style: entry.note.isEmpty
                      ? _note.copyWith(
                          fontWeight: FontWeight.w700,
                          color: RhythmColors.accentText,
                        )
                      : _note,
                ),
              ),
            ),
          ] else if (entry.note.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(entry.note, style: _note),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RhythmChip(count > 1 ? '$count photos' : '1 photo'),
              if (entry.gapLabel case final gap?)
                RhythmChip(gap, tone: ChipTone.soft),
            ],
          ),
        ],
      ),
    );
  }
}

/// The entry's photos, big: tap to send the front photo to the back.
class _PagerStack extends StatefulWidget {
  const _PagerStack({required this.photos});

  final PagerEntry photos;

  @override
  State<_PagerStack> createState() => _PagerStackState();
}

class _PagerStackState extends State<_PagerStack> {
  int _front = 0;

  static const _deg = math.pi / 180;

  /// Depth 0 sits straight; the next two lean out to either side.
  static (double, double) _tilt(int depth) => switch (depth) {
    0 => (0, 0),
    1 => (-6 * _deg, -16),
    _ => (7 * _deg, 18),
  };

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos.photos;
    final n = photos.length;
    final multi = n > 1;
    final order = [
      for (var k = 0; k < n; k++) (k: k, depth: (k - _front + n) % n),
    ]..sort((a, b) => b.depth.compareTo(a.depth));
    return Semantics(
      button: multi,
      label: multi
          ? 'Photo ${_front + 1} of $n. Tap for the next photo'
          : 'Photo',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: multi ? () => setState(() => _front = (_front + 1) % n) : null,
        child: SizedBox(
          height: 290,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              for (final (:k, :depth) in order)
                Positioned(
                  key: ValueKey(k),
                  top: 10,
                  width: 250,
                  height: 270,
                  child: TweenAnimationBuilder<(double, double)>(
                    tween: _TiltTween(_tilt(depth)),
                    duration: const Duration(milliseconds: 380),
                    curve: RhythmCurves.easeMove,
                    builder: (context, tilt, child) => Transform.rotate(
                      angle: tilt.$1,
                      child: Transform.translate(
                        offset: Offset(tilt.$2, 0),
                        child: child,
                      ),
                    ),
                    child: PhotoTile(
                      photo: photos[k],
                      radius: 22,
                      decodeWidth: 250,
                    ),
                  ),
                ),
              if (multi)
                // `right: calc(50% - 145px)`: the badge ends 145 px right of the middle.
                Positioned.fill(
                  child: Center(
                    child: SizedBox(
                      width: 290,
                      child: Align(
                        alignment: const Alignment(1, 1),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Container(
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: RhythmColors.ink,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFFFFFFF),
                                width: 2,
                              ),
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Text(
                                '${_front + 1} / $n',
                                style: const TextStyle(
                                  fontFamily: RhythmType.family,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFFFFF),
                                  fontFeatures: RhythmType.tabular,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TiltTween extends Tween<(double, double)> {
  _TiltTween((double, double) end) : super(begin: end, end: end);

  @override
  (double, double) lerp(double t) => (
    begin!.$1 + (end!.$1 - begin!.$1) * t,
    begin!.$2 + (end!.$2 - begin!.$2) * t,
  );
}
