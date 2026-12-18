// The app's bottom nav (components/nav-bar on the web, Rhythm, DECIDED 2026-12-14): Today, Days
// and Add as icons in one capsule. The white thumb glides to the tapped icon, stretching on the
// way (./glide.dart).

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'glide.dart';
import 'routes.dart';

/// Each tab's width: the thumb moves this far per tab.
const _tabStep = 75.0;
const _thumbWidth = 74.0;

/// The nav's height, for pages to leave room under their lists.
const navBarHeight = 84.0;

class RhythmNavBar extends StatefulWidget {
  const RhythmNavBar({super.key, required this.active, required this.onGo});

  final AppPage active;
  final ValueChanged<AppPage> onGo;

  @override
  State<RhythmNavBar> createState() => _RhythmNavBarState();
}

class _RhythmNavBarState extends State<RhythmNavBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late Edges _shown = _restingEdges(_index(widget.active));
  Edges _from = (left: 0, right: _thumbWidth);
  Edges _to = (left: 0, right: _thumbWidth);

  static int _index(AppPage page) =>
      navTabs.indexOf(page).clamp(0, navTabs.length - 1);

  static Edges _restingEdges(int index) =>
      (left: index * _tabStep, right: index * _tabStep + _thumbWidth);

  @override
  void didUpdateWidget(RhythmNavBar old) {
    super.didUpdateWidget(old);
    if (_index(old.active) == _index(widget.active)) return;
    final to = _restingEdges(_index(widget.active));
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      setState(() => _shown = to);
      return;
    }
    _from = _shown;
    _to = to;
    _ticker
      ..stop()
      ..start();
  }

  void _tick(Duration elapsed) {
    final ms = elapsed.inMicroseconds / 1000;
    setState(() => _shown = glideEdges(_from, _to, ms));
    if (ms >= glideLeadMs + glideLagMs) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  static const _tabs = [
    (page: AppPage.today, label: 'Today', icon: RhythmIcons.today),
    (page: AppPage.days, label: 'Days', icon: RhythmIcons.days),
    (page: AppPage.add, label: 'Add a log', icon: RhythmIcons.plus),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: navBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Align(
          alignment: Alignment.topCenter,
          child: Semantics(
            container: true,
            label: 'Main',
            child: Container(
              width: 236,
              height: 58,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E2DD),
                borderRadius: BorderRadius.circular(29),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: _shown.left,
                    width: _shown.right - _shown.left,
                    top: 0,
                    height: 48,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: RhythmColors.surface,
                        borderRadius: BorderRadius.all(Radius.circular(24)),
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
                    ),
                  ),
                  Row(
                    children: [
                      for (final tab in _tabs)
                        _NavTab(
                          label: tab.label,
                          icon: tab.icon,
                          active: tab.page == widget.active,
                          onTap: () => widget.onGo(tab.page),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatefulWidget {
  const _NavTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final RhythmIconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_NavTab> createState() => _NavTabState();
}

class _NavTabState extends State<_NavTab> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: SizedBox(
          width: _tabStep,
          height: 48,
          child: AnimatedScale(
            scale: _down ? RhythmPress.scale : 1,
            duration: RhythmPress.duration,
            curve: RhythmCurves.easeOut,
            child: Center(
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(
                  end: widget.active ? RhythmColors.ink : RhythmColors.inkMuted,
                ),
                duration: const Duration(milliseconds: 160),
                curve: RhythmCurves.easeOut,
                builder: (context, color, _) => RhythmIcon(
                  widget.icon,
                  color: color ?? RhythmColors.inkMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
