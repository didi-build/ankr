// Pages inside a scrolling list: a sideways swipe follows the finger to the next one, and the box
// is always as tall as the page showing (between two pages, in between), so what's below moves
// with it. Dots under it say where in the row you are.

import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';

class InlinePager extends StatefulWidget {
  const InlinePager({
    super.key,
    required this.ids,
    required this.page,
    required this.onPage,
    required this.pageBuilder,
    this.onMeasured,
  });

  /// One per page, in order; a page keeps its height by its id when others come or go.
  final List<String> ids;

  /// The page to show.
  final int page;

  /// A swipe reached another page.
  final ValueChanged<int> onPage;
  final IndexedWidgetBuilder pageBuilder;

  /// The first page has its height, a frame after this is first built.
  final VoidCallback? onMeasured;

  @override
  State<InlinePager> createState() => _InlinePagerState();
}

class _InlinePagerState extends State<InlinePager> {
  late final _pages = PageController(initialPage: widget.page);

  /// The page last shown or asked for, to tell a tap elsewhere from this pager's own swipe.
  late int _current = widget.page;
  final _heights = <String, double>{};

  @override
  void didUpdateWidget(InlinePager old) {
    super.didUpdateWidget(old);
    if (widget.page == _current) return;
    _current = widget.page;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // Logs came or went around the open one: stay on it without sliding.
    final moved = old.ids.length != widget.ids.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pages.hasClients) return;
      if (still || moved) {
        _pages.jumpToPage(_current);
      } else {
        _pages.animateToPage(
          _current,
          duration: const Duration(milliseconds: 260),
          curve: RhythmCurves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _measured(String id, double height) {
    if (!mounted || _heights[id] == height) return;
    final first = _heights.isEmpty;
    setState(() => _heights[id] = height);
    if (first) widget.onMeasured?.call();
  }

  void _reached(int page) {
    if (page == _current) return;
    _current = page;
    widget.onPage(page);
  }

  /// The box's height at the current scroll; a page not measured yet counts as its neighbour.
  double _height() {
    final at = _pages.hasClients && _pages.position.hasContentDimensions
        ? _pages.page ?? _current.toDouble()
        : _current.toDouble();
    double? of(int i) =>
        i >= 0 && i < widget.ids.length ? _heights[widget.ids[i]] : null;
    final from = of(at.floor());
    final to = of(at.ceil());
    return lerpDouble(from ?? to ?? 0, to ?? from ?? 0, at - at.floor())!;
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.ids.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: RhythmColors.ground,
              child: AnimatedBuilder(
                animation: _pages,
                builder: (context, child) =>
                    SizedBox(height: _height(), child: child),
                child: PageView.builder(
                  controller: _pages,
                  itemCount: count,
                  onPageChanged: _reached,
                  itemBuilder: (context, i) => OverflowBox(
                    key: ValueKey(widget.ids[i]),
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: _Measured(
                      onHeight: (h) => _measured(widget.ids[i], h),
                      child: widget.pageBuilder(context, i),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (count > 1) ...[
            const SizedBox(height: 10),
            _Dots(page: widget.page, count: count),
          ],
        ],
      ),
    );
  }
}

/// A dot per page, the current one a short accent bar.
class _Dots extends StatelessWidget {
  const _Dots({required this.page, required this.count});

  final int page;
  final int count;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      container: true,
      label: '${page + 1} of $count',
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

/// Reports its child's height after each layout that changes it.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured renderObject) =>
      renderObject.onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
