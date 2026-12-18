// The bottom sheet on Looking back (components/entry-sheet): a day's photos, one per page, with the
// name, time and note of the log the current photo belongs to, over a dim scrim. It opens on the
// log that was tapped; a sideways swipe moves through every photo of that day in time order, and
// the neighbouring photos peek in at the edges to show there is more (Didi, 2026-12-18).
//
// It slides up (360 ms) and closes faster (200 ms) from the scrim, Android's back (through
// [EntrySheetState.close]) or a drag down: the sheet follows the finger and the scrim fades with
// it; past 110 px or a downward flick it closes, otherwise it springs back. There is no Done
// button: the drag is the way out.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';
import 'photo.dart';
import 'sheet_drag.dart';

/// The photo's height on a page.
const _photoHeight = 240.0;

/// The gap between two photos; half of it sits on each side of a page.
const _pageGap = 10.0;

/// The sheet's side padding; a photo is as wide as the text below it.
const _side = 24.0;

/// More pages than this show "3 / 14" instead of dots.
const _maxDots = 12;

class EntrySheet extends StatefulWidget {
  const EntrySheet({
    super.key,
    required this.sheet,
    this.onClosing,
    this.onClose,
  });

  final DaySheetData sheet;

  /// Closing started: the page brings its nav back.
  final VoidCallback? onClosing;

  /// Closing finished: take the sheet away.
  final VoidCallback? onClose;

  @override
  State<EntrySheet> createState() => EntrySheetState();
}

class EntrySheetState extends State<EntrySheet> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 200),
  );

  /// How far the finger has pulled the sheet down, in px; springs back to 0.
  late final AnimationController _pull = AnimationController.unbounded(
    vsync: this,
  );

  PageController? _pages;
  late int _page = widget.sheet.start;
  bool _closing = false;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page is the photo plus half a gap each side, so the neighbours peek in by the rest of
    // the side padding.
    final width = MediaQuery.sizeOf(context).width;
    _pages ??= PageController(
      initialPage: widget.sheet.start,
      viewportFraction: width > 0
          ? ((width - 2 * _side + _pageGap) / width).clamp(0.1, 1.0)
          : 1.0,
    );
    if (_in.status == AnimationStatus.dismissed && !_closing) {
      if (_still) {
        _in.value = 1;
      } else {
        _in.forward();
      }
    }
  }

  void close() {
    if (_closing) return;
    _closing = true;
    widget.onClosing?.call();
    if (_still) {
      _in.value = 0;
      widget.onClose?.call();
      return;
    }
    _in.reverse().whenCompleteOrCancel(() {
      if (mounted) widget.onClose?.call();
    });
  }

  // --- Drag down to close ------------------------------------------------------------------------

  void _dragStart(DragStartDetails _) {
    if (_closing) return;
    _pull.stop();
  }

  void _dragBy(DragUpdateDetails d) {
    if (_closing) return;
    _pull.value = (_pull.value + d.delta.dy).clamp(0.0, double.infinity);
  }

  void _letGo(DragEndDetails d) {
    if (_closing) return;
    final speed = (d.primaryVelocity ?? 0) / 1000;
    if (closesOnRelease(_pull.value, speed)) {
      close();
    } else {
      _pull.animateTo(
        0,
        duration: _still ? Duration.zero : const Duration(milliseconds: 260),
        curve: RhythmCurves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _pull.dispose();
    _pages?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheet;
    final pages = sheet.pages;
    final page = pages.isEmpty ? 0 : _page.clamp(0, pages.length - 1);
    final entry = pages.isEmpty
        ? (sheet.entries.isEmpty ? null : sheet.entries.first)
        : sheet.entries[pages[page].entry];
    final bottom = MediaQuery.paddingOf(context).bottom;
    final screen = MediaQuery.sizeOf(context).height;
    final photoWidth = MediaQuery.sizeOf(context).width - 2 * _side;
    const fade = Duration(milliseconds: 180);
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _pull]),
      builder: (context, child) {
        final t = _closing
            ? RhythmCurves.easeOut.transform(_in.value)
            : RhythmCurves.easeSheet.transform(_in.value);
        final pulled = _pull.value;
        final scrim = _in.value * (1 - (pulled / (screen / 2)).clamp(0.0, 1.0));
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: close,
                child: ColoredBox(
                  color: Color.fromRGBO(13, 13, 13, 0.32 * scrim),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Transform.translate(
                offset: Offset(0, pulled),
                child: FractionalTranslation(
                  translation: Offset(0, 1 - t),
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      // Vertical drags anywhere on the sheet pull it down; sideways ones go to the photos.
      child: GestureDetector(
        onVerticalDragStart: _dragStart,
        onVerticalDragUpdate: _dragBy,
        onVerticalDragEnd: _letGo,
        onVerticalDragCancel: () => _letGo(DragEndDetails()),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: entry?.title ?? '',
          child: Container(
            padding: EdgeInsets.fromLTRB(0, 12, 0, 34 + bottom),
            decoration: const BoxDecoration(
              color: RhythmColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x66000000),
                  offset: Offset(0, -20),
                  blurRadius: 50,
                  spreadRadius: -24,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: RhythmColors.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (pages.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 4 + _photoHeight + 6 + 16 + 6,
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: pages.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) =>
                          _PhotoPage(photo: pages[i].photo, width: photoWidth),
                    ),
                  ),
                  if (pages.length > 1) ...[
                    const SizedBox(height: 10),
                    _PageMarks(page: page, count: pages.length, still: _still),
                  ],
                ],
                if (entry != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: _still
                        ? _EntryText(entry: entry)
                        // Crossing into another log: its text fades in and the sheet eases
                        // to the new height.
                        : AnimatedSize(
                            duration: fade,
                            curve: RhythmCurves.easeOut,
                            alignment: Alignment.topCenter,
                            child: AnimatedSwitcher(
                              duration: fade,
                              layoutBuilder: (current, previous) => Stack(
                                alignment: Alignment.topLeft,
                                children: [...previous, ?current],
                              ),
                              child: _EntryText(
                                key: ValueKey(
                                  pages.isEmpty ? 0 : pages[page].entry,
                                ),
                                entry: entry,
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One page: the photo, with its time ("12:10", or "+12 min" after the log's first) under it.
class _PhotoPage extends StatelessWidget {
  const _PhotoPage({required this.photo, required this.width});

  final SheetPhoto photo;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pageGap / 2, 4, _pageGap / 2, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _photoHeight,
            width: double.infinity,
            child: PhotoTile(photo: photo.look, radius: 18, decodeWidth: width),
          ),
          const SizedBox(height: 6),
          Text(
            photo.label,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: RhythmColors.inkMuted,
              fontFeatures: RhythmType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Where in the day's photos the sheet is: a dot per photo (the current one a short accent bar),
/// or "3 / 14" when there are too many for dots.
class _PageMarks extends StatelessWidget {
  const _PageMarks({
    required this.page,
    required this.count,
    required this.still,
  });

  final int page;
  final int count;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final label = 'Photo ${page + 1} of $count';
    if (count > _maxDots) {
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: Text(
          '${page + 1} / $count',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: RhythmColors.inkMuted,
            fontFeatures: RhythmType.tabular,
          ),
        ),
      );
    }
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: RhythmCurves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == page ? RhythmColors.accent : RhythmColors.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

/// The current photo's log: name, time and note.
class _EntryText extends StatelessWidget {
  const _EntryText({super.key, required this.entry});

  final EntrySheetData entry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text(
          entry.title,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 26,
            height: 1.05,
            fontWeight: FontWeight.w800,
            color: RhythmColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          entry.meta,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: RhythmColors.inkMuted,
            fontFeatures: RhythmType.tabular,
          ),
        ),
        if (entry.note.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            entry.note,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 16,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: RhythmColors.ink,
            ),
          ),
        ],
      ],
    );
  }
}
