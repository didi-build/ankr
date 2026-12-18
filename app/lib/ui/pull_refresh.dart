// Pull to refresh (the web's src/app/rubber-band.ts, Didi 2026-12-17: every pull refreshes). The
// list's own bounce does the stretch; pulling its content down past [refreshAtPx] arms a refresh:
// a small arrow fades in above the content and turns as the pull grows, taking the accent once
// armed. Let go while armed and the list rests a little lower, with the arrow spinning above it,
// while [PullRefresh.onRefresh] runs (at
// least [refreshMinMs], so a fast answer still reads as done; at most [refreshMaxMs], so no signal
// doesn't hang it).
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
    with SingleTickerProviderStateMixin {
  double _pull = 0;
  bool _dragging = false;
  bool _armed = false;
  bool _refreshing = false;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    switch (n) {
      case ScrollStartNotification(:final dragDetails):
        _dragging = dragDetails != null;
      case ScrollUpdateNotification(:final dragDetails):
        final pull = n.metrics.minScrollExtent - n.metrics.pixels;
        setState(() => _pull = pull > 0 ? pull : 0);
        if (dragDetails != null) {
          _dragging = true;
          setState(() => _armed = _pull >= refreshAtPx);
        } else {
          // The finger let go: the spring back moves the list without one.
          _released();
        }
      case ScrollEndNotification():
        _released();
      default:
    }
    return false;
  }

  void _released() {
    if (!_dragging) return;
    _dragging = false;
    if (_armed) _start();
  }

  Future<void> _start() async {
    final run = widget.onRefresh;
    setState(() => _armed = false);
    if (run == null || _refreshing) return;
    setState(() => _refreshing = true);
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _spin.repeat();
    }
    await Future.wait([
      run()
          .timeout(const Duration(milliseconds: refreshMaxMs), onTimeout: () {})
          .then((_) {}, onError: (_) {}),
      Future<void>.delayed(const Duration(milliseconds: refreshMinMs)),
    ]);
    if (!mounted) return;
    _spin.stop();
    setState(() => _refreshing = false);
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = refreshProgress(_pull);
    final lit = _armed || _refreshing;
    final shown = _refreshing ? 1.0 : progress;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // While refreshing, the list rests a little lower, under the spinning arrow.
            AnimatedContainer(
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: RhythmCurves.easeOut,
              height: _refreshing ? refreshHoldPx : 0,
            ),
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
            top: _refreshing ? 8 : _pull - 44,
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
                          : AlwaysStoppedAnimation(progress * 0.75),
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
  }
}
