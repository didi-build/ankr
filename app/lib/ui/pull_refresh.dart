// Pull to refresh (the web's src/app/rubber-band.ts, Didi 2026-12-17: every pull refreshes). The
// list's own bounce does the stretch; pulling its content down past [refreshAtPx] arms a refresh:
// a small arrow fades in above the content and turns as the pull grows, taking the accent once
// armed. Let go while armed and the list stays where the finger left it, then eases up to rest a
// little lower than usual, with the same arrow carrying on its turn into a spin above it, while
// [PullRefresh.onRefresh] runs (at least [refreshMinMs], so a fast answer still reads as done; at
// most [refreshMaxMs], so no signal doesn't hang it). Then the list eases back up and the arrow
// fades with it. Nothing jumps: the list's own spring back is stopped at the moment of release
// and a gap of the same height above it takes over (Didi, 2026-12-18: the release "jerks back").
//
// The child must be a vertical scroll view with BouncingScrollPhysics: only then can it be pulled
// past its top.

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';

/// How far the content must move down (not the finger) to arm a refresh.
const refreshAtPx = 72.0;

/// Where the content rests while a refresh runs.
const refreshHoldPx = 52.0;

/// How long the content takes to ease to the rest height, and back up at the end.
const refreshSettleMs = 320;
const refreshMinMs = 600;
const refreshMaxMs = 10000;

/// How far toward a refresh a pull that moved the content [offset] px is, from 0 to 1.
double refreshProgress(double offset) =>
    offset <= 0 ? 0 : (offset / refreshAtPx).clamp(0.0, 1.0);

const _arrow = RhythmIconData(
  'Refresh',
  2.2,
  '<path d="M20 12a8 8 0 1 1-2.34-5.66" /><path d="M20 4v4.5h-4.5" />',
);

class PullRefresh extends StatefulWidget {
  const PullRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function()? onRefresh;
  final Widget child;

  @override
  State<PullRefresh> createState() => _PullRefreshState();
}

class _PullRefreshState extends State<PullRefresh>
    with TickerProviderStateMixin {
  /// How far the list itself is pulled past its top (its own bounce).
  double _pull = 0;
  bool _dragging = false;
  bool _armed = false;
  bool _refreshing = false;

  /// The gap above the list once a refresh has taken over from the bounce, in px.
  late final AnimationController _hold = AnimationController.unbounded(
    vsync: this,
  );

  /// The arrow's turn while refreshing; carries on from where the pull left it.
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final pull = n.metrics.minScrollExtent - n.metrics.pixels;
    switch (n) {
      case ScrollStartNotification(:final dragDetails):
        _dragging = dragDetails != null;
      case ScrollUpdateNotification(:final dragDetails):
        setState(() => _pull = pull > 0 ? pull : 0);
        if (dragDetails != null) {
          _dragging = true;
          setState(() => _armed = _pull >= refreshAtPx);
        } else {
          // The finger let go: the spring back moves the list without one.
          _released(n);
        }
      case ScrollEndNotification():
        setState(() => _pull = pull > 0 ? pull : 0);
        _released(n);
      default:
    }
    return false;
  }

  void _released(ScrollNotification n) {
    if (!_dragging) return;
    _dragging = false;
    if (!_armed) return;
    setState(() => _armed = false);
    if (widget.onRefresh == null || _refreshing) return;
    // Hand the list's overscroll to the gap above it, so the content doesn't move this frame.
    final from = _pull;
    final position = n.context == null
        ? null
        : Scrollable.maybeOf(n.context!)?.position;
    position?.jumpTo(position.minScrollExtent);
    _pull = 0;
    _hold.value = from;
    _start(turnedBy: refreshProgress(from) * 0.75);
  }

  Future<void> _start({required double turnedBy}) async {
    final run = widget.onRefresh!;
    setState(() => _refreshing = true);
    final still = _still;
    _settle(refreshHoldPx, still);
    if (!still) {
      _spin.value = turnedBy % 1;
      _spin.repeat();
    }
    await Future.wait([
      run()
          .timeout(const Duration(milliseconds: refreshMaxMs), onTimeout: () {})
          .then((_) {}, onError: (_) {}),
      Future<void>.delayed(const Duration(milliseconds: refreshMinMs)),
    ]);
    if (!mounted) return;
    await _settle(0, _still);
    if (!mounted) return;
    _spin.stop();
    setState(() => _refreshing = false);
  }

  /// Eases the gap above the list to [to] px (at once when animations are off).
  Future<void> _settle(double to, bool still) async {
    if (still) {
      _hold.value = to;
      return;
    }
    await _hold
        .animateTo(
          to,
          duration: const Duration(milliseconds: refreshSettleMs),
          curve: RhythmCurves.easeOut,
        )
        .orCancel
        .catchError((_) {});
  }

  @override
  void dispose() {
    _hold.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _hold,
    builder: (context, _) {
      // One measure for the arrow either way: how far the content sits below its usual top.
      final offset = _refreshing ? _hold.value : _pull;
      final shown = _refreshing
          ? (_hold.value / refreshHoldPx).clamp(0.0, 1.0)
          : refreshProgress(_pull);
      final lit = _armed || _refreshing;
      return Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: _refreshing ? _hold.value : 0),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: widget.child,
                ),
              ),
            ],
          ),
          if (shown > 0)
            Positioned(
              top: offset - 44,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: shown,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: RhythmColors.surface,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x14000000),
                            offset: Offset(0, 1),
                            blurRadius: 2,
                          ),
                          BoxShadow(
                            color: Color(0x40000000),
                            offset: Offset(0, 6),
                            blurRadius: 14,
                            spreadRadius: -6,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: RotationTransition(
                        turns: _refreshing
                            ? _spin
                            : AlwaysStoppedAnimation(
                                refreshProgress(_pull) * 0.75,
                              ),
                        child: RhythmIcon(
                          _arrow,
                          size: 22,
                          color: lit
                              ? RhythmColors.accentText
                              : RhythmColors.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
