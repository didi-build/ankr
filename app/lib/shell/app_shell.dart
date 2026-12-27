// The signed-in app's frame (src/app/App.tsx, stage.ts, swipe.ts and app.css on the web, from the
// Rhythm prototype): the pages, the shared bottom nav, the page transitions and the Today / Days
// swipe.
//
// - A page change keeps the old page on screen for its exit while the new one enters: tabs slide
//   toward their side of the nav, Settings pushes in and pops back.
// - Today and Days stay alive once shown, hidden while out of view, so coming back shows them as
//   they were (data, scroll). Add and Settings live only while in view.
// - A page that has done its job (Add, once a log is saved) says so with `finished`: asked for
//   again, it starts over, even while it is still in view or on its way out.
// - A sideways drag on Today or Days moves the page with the finger, the neighbour beside it; on
//   release both snap onto the new page (past a third of the width, or a flick) or back.
// - The nav stays put; its thumb glides. It hides while a page shows an overlay.
//
// Not ported: the web's blur on swipes and tab changes. A full-page blur costs a frame budget on
// a phone, so pages fade instead (ADR 0029: "blur kept only where it's cheap").

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../links/app_links.dart';
import '../theme/rhythm.dart';
import 'nav_bar.dart';
import 'routes.dart';

/// Builds a page's screen. Called again whenever the shell rebuilds; pages keep their own state.
typedef ShellPageBuilder = Widget Function(BuildContext context, AppPage page);

/// What a page can ask of the shell. `ShellScope.of(context)`.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.page,
    required this.go,
    required this.setOverlay,
    required this.setBack,
    required this.finished,
    required super.child,
  });

  /// The page this subtree draws.
  final AppPage page;

  /// Moves to [AppPage], with its transition.
  final ValueChanged<AppPage> go;

  /// A page covering itself (a sheet, the entry pager) hides the nav. Only the page in view can.
  final ValueChanged<bool> setOverlay;

  /// A page with a step of its own to go back to (Add's viewfinder over its review) takes
  /// Android's back while it holds one; null hands back to the shell. Only the page in view can.
  final ValueChanged<VoidCallback?> setBack;

  /// The page has done its job: the next [go] to it starts it over instead of showing this one.
  final VoidCallback finished;

  static ShellScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()!;

  @override
  bool updateShouldNotify(ShellScope old) => old.page != page;
}

/// How long a page change takes: the longest exit (push, 360 ms) plus a frame.
const pageChangeMs = 380;

/// How long the swipe's snap takes after release.
const snapMs = 280;

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initial = AppPage.today,
    required this.pageBuilder,
    this.links,
    this.onLink,
  });

  final AppPage initial;
  final ShellPageBuilder pageBuilder;

  /// Pages a nudge asks for (lib/links/app_links.dart): one waiting when the shell starts is its
  /// first page; one that comes later moves to it.
  final AppLinkInbox? links;

  /// Told of each link the shell takes, before it moves (Going to bed closes the day).
  final ValueChanged<AppLink>? onLink;

  @override
  State<AppShell> createState() => AppShellState();
}

enum _Role { current, leaving, peek, parked }

class AppShellState extends State<AppShell> with TickerProviderStateMixin {
  late final AppPage _first = _takeLink()?.page ?? widget.initial;
  late AppPage _current = _first;
  late AppPage _lastTab = navTabs.contains(_first) ? _first : AppPage.today;
  late final Set<AppPage> _kept = {if (keptPages.contains(_first)) _first};
  AppPage? _leaving;
  PageTransition? _transition;
  bool _overlay = false;

  late final AnimationController _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: pageChangeMs),
  );

  // The swipe.
  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: snapMs),
  );
  double _dx = 0;
  AppPage? _peek;
  AppPage? _landing;
  double _width = 1;

  /// Each page's state lives under its key: a new key starts the page over.
  final _keys = {for (final page in AppPage.values) page: _newKey(page)};

  static GlobalKey _newKey(AppPage page) => GlobalKey(debugLabel: page.name);

  /// The page that has done its job and starts over when next asked for.
  AppPage? _finished;

  AppPage get current => _current;

  @override
  void initState() {
    super.initState();
    _first;
    widget.links?.addListener(_linkCame);
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.links != widget.links) {
      oldWidget.links?.removeListener(_linkCame);
      widget.links?.addListener(_linkCame);
    }
  }

  AppLink? _takeLink() {
    final link = widget.links?.take();
    if (link != null) widget.onLink?.call(link);
    return link;
  }

  void _linkCame() {
    final link = _takeLink();
    if (link != null) go(link.page);
  }

  /// Moves to [page] with its transition.
  void go(AppPage page) {
    if (_snap.isAnimating) return;
    final startOver = page == _finished;
    if (startOver) {
      _finished = null;
      _keys[page] = _newKey(page);
    }
    if (page == _current) {
      if (startOver) setState(() {});
      return;
    }
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    setState(() {
      _leaving = _current;
      _transition = transitionFor(_current, page);
      _arrive(page);
    });
    _change
      ..duration = Duration(milliseconds: reduced ? 160 : pageChangeMs)
      ..forward(from: 0).whenCompleteOrCancel(() {
        if (mounted) setState(() => _leaving = null);
      });
  }

  void _arrive(AppPage page) {
    _current = page;
    _overlay = false;
    _pageBack = null;
    if (keptPages.contains(page)) _kept.add(page);
    if (navTabs.contains(page)) _lastTab = page;
  }

  /// The page in view's own back step, while it has one.
  VoidCallback? _pageBack;

  void _setBack(VoidCallback? back) {
    if (back != _pageBack) setState(() => _pageBack = back);
  }

  void _setOverlay(bool open) {
    if (open != _overlay) setState(() => _overlay = open);
  }

  // --- Swipe ------------------------------------------------------------------------------------

  void _dragUpdate(DragUpdateDetails d) {
    final dx = _dx + d.delta.dx;
    final target = dx == 0 ? null : swipeTarget(_current, towardLeft: dx < 0);
    setState(() {
      // No page that way: the page stays put.
      _dx = target == null ? 0 : dx.clamp(-_width, _width);
      _peek = target;
      if (target != null) _kept.add(target);
    });
  }

  void _dragEnd(DragEndDetails d) {
    final peek = _peek;
    final speed = d.velocity.pixelsPerSecond.dx / 1000;
    final commit = peek != null && swipeCommits(_dx, _width, speed);
    final from = _dx;
    final to = commit ? (_dx < 0 ? -_width : _width) : 0.0;
    setState(() => _landing = commit ? peek : null);
    final curve = CurvedAnimation(parent: _snap, curve: RhythmCurves.easeOut);
    void follow() => setState(() => _dx = from + (to - from) * curve.value);
    _snap.addListener(follow);
    _snap.forward(from: 0).whenCompleteOrCancel(() {
      _snap.removeListener(follow);
      curve.dispose();
      if (!mounted) return;
      setState(() {
        if (commit) _arrive(peek);
        _dx = 0;
        _peek = null;
        _landing = null;
      });
    });
  }

  @override
  void dispose() {
    widget.links?.removeListener(_linkCame);
    _change.dispose();
    _snap.dispose();
    super.dispose();
  }

  // --- Drawing ----------------------------------------------------------------------------------

  /// One page in the stack. The widgets around a page are the same in every role (only their
  /// values change), and the whole wrapper is keyed by page (in `build`), so a page changing roles or places
  /// never moves its subtree under new parents: that keeps its state and its semantics intact.
  Widget _page(AppPage page, _Role role) {
    final away = role != _Role.current;
    final parked = role == _Role.parked;
    final key = _keys[page];
    Widget child = ShellScope(
      page: page,
      // A page that was started over has no say any more (its timer may still be due).
      go: (to) {
        if (_keys[page] == key) go(to);
      },
      setOverlay: away ? (_) {} : _setOverlay,
      setBack: away ? (_) {} : _setBack,
      finished: () => _finished = page,
      child: Builder(builder: (context) => widget.pageBuilder(context, page)),
    );
    child = KeyedSubtree(key: key, child: child);
    child = ExcludeSemantics(
      excluding: away,
      child: IgnorePointer(ignoring: away, child: child),
    );
    child = AnimatedBuilder(
      animation: _change,
      child: child,
      builder: (context, child) {
        final (x, opacity, shadow) = parked
            ? (0.0, 1.0, false)
            : _placement(role);
        return Transform.translate(
          offset: Offset(x, 0),
          child: DecoratedBox(
            decoration: BoxDecoration(boxShadow: shadow ? _edgeShadow : null),
            child: Opacity(opacity: opacity, child: child),
          ),
        );
      },
    );
    return Visibility(visible: !parked, maintainState: true, child: child);
  }

  /// The shadow on the left edge of a page sliding over another.
  static const _edgeShadow = [
    BoxShadow(
      color: Color(0x40000000),
      offset: Offset(-12, 0),
      blurRadius: 32,
      spreadRadius: -16,
    ),
  ];

  double get _progress => (_dx.abs() / _width).clamp(0, 1);

  /// Where a page in [role] sits now: its x offset, opacity and whether it casts the edge shadow.
  (double, double, bool) _placement(_Role role) {
    return switch (role) {
      _Role.current when _peek != null || _dx != 0 => (
        _dx,
        1 - _progress * 0.4,
        false,
      ),
      _Role.peek => (
        _dx + (_dx < 0 ? 1 : -1) * _width,
        0.6 + _progress * 0.4,
        false,
      ),
      _Role.current ||
      _Role.leaving => _changing(entering: role == _Role.current),
      _Role.parked => (0.0, 1.0, false),
    };
  }

  /// A page entering or leaving during a page change, as app.css's `in-*` and `out-*`.
  (double, double, bool) _changing({required bool entering}) {
    final transition = _transition;
    if (_leaving == null || transition == null) return (0, 1, false);
    final ms = _change.value * _change.duration!.inMilliseconds;
    double phase(int duration, Curve curve) =>
        curve.transform((ms / duration).clamp(0, 1));
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      final t = phase(160, Curves.linear);
      return (0, entering ? t : 1 - t, false);
    }
    final w = _width;
    return switch ((transition, entering)) {
      (PageTransition.tabRight, true) => _fadeSlide(
        phase(300, RhythmCurves.easeOut),
        28,
        true,
      ),
      (PageTransition.tabLeft, true) => _fadeSlide(
        phase(300, RhythmCurves.easeOut),
        -28,
        true,
      ),
      (PageTransition.tabRight, false) => _fadeSlide(
        phase(200, RhythmCurves.easeOut),
        -20,
        false,
      ),
      (PageTransition.tabLeft, false) => _fadeSlide(
        phase(200, RhythmCurves.easeOut),
        20,
        false,
      ),
      (PageTransition.push, true) => (
        (1 - phase(360, RhythmCurves.easeSheet)) * w,
        1.0,
        true,
      ),
      (PageTransition.push, false) => _under(
        phase(360, RhythmCurves.easeSheet),
        w,
      ),
      (PageTransition.pop, true) => _under(
        1 - phase(300, RhythmCurves.easeSheet),
        w,
      ),
      (PageTransition.pop, false) => (
        phase(300, RhythmCurves.easeSheet) * w,
        1.0,
        true,
      ),
    };
  }

  /// A tab arriving (fading in from [shift] px) or leaving (fading out toward [shift] px).
  static (double, double, bool) _fadeSlide(
    double t,
    double shift,
    bool entering,
  ) => entering ? ((1 - t) * shift, t, false) : (t * shift, 1 - t, false);

  /// The page under Settings: 28% to the left and half faded at [t] = 1.
  static (double, double, bool) _under(double t, double width) =>
      (-0.28 * width * t, 1 - 0.5 * t, false);

  @override
  Widget build(BuildContext context) {
    final roles = <AppPage, _Role>{
      for (final page in _kept) page: _Role.parked,
      ?_leaving: _Role.leaving,
      ?_peek: _Role.peek,
      _current: _Role.current,
    };
    // Painting order: parked, then the page under, then the page on top. Pages keep their state
    // when they change places, through their GlobalKeys.
    int depth(MapEntry<AppPage, _Role> e) => switch (e.value) {
      _Role.parked => 0,
      _Role.peek => 1,
      _Role.leaving => _transition == PageTransition.pop ? 3 : 1,
      _Role.current => 2,
    };
    final order = roles.entries.toList()
      ..sort((a, b) => depth(a).compareTo(depth(b)));
    final back = backFrom(_current, lastTab: _lastTab);
    final navShown = showsNav(_current, overlay: _overlay);

    return PopScope(
      canPop: back == null && _pageBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_pageBack case final pageBack?) {
          pageBack();
        } else if (back != null) {
          go(back);
        }
      },
      child: ColoredBox(
        color: RhythmColors.ground,
        child: LayoutBuilder(
          builder: (context, box) {
            _width = math.max(1, box.maxWidth);
            final swipeable =
                !_overlay &&
                _leaving == null &&
                (swipeTarget(_current, towardLeft: true) ??
                        swipeTarget(_current, towardLeft: false)) !=
                    null;
            return Stack(
              fit: StackFit.expand,
              children: [
                for (final MapEntry(key: page, value: role) in order)
                  GestureDetector(
                    key: ValueKey(page),
                    onHorizontalDragUpdate:
                        role == _Role.current && swipeable && !_snap.isAnimating
                        ? _dragUpdate
                        : null,
                    onHorizontalDragEnd:
                        role == _Role.current && swipeable && !_snap.isAnimating
                        ? _dragEnd
                        : null,
                    child: _page(page, role),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: !navShown,
                    child: AnimatedSlide(
                      offset: navShown ? Offset.zero : const Offset(0, 1.1),
                      duration: const Duration(milliseconds: 260),
                      curve: RhythmCurves.easeOut,
                      child: AnimatedOpacity(
                        opacity: navShown ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        curve: RhythmCurves.easeOut,
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.paddingOf(context).bottom,
                          ),
                          child: RhythmNavBar(
                            active:
                                _landing ??
                                (navTabs.contains(_current)
                                    ? _current
                                    : _lastTab),
                            onGo: go,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
