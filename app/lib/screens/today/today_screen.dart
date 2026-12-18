// Home: the day as a timeline, led by the one next step (screens/today/TodayScreen.tsx). Draws
// what it is given; TodayPage (today_page.dart) feeds it from the cache and the clock.

import 'package:flutter/widgets.dart';

import '../../shell/nav_bar.dart';
import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/motion.dart';
import '../../ui/press.dart';
import '../../ui/rhythm_button.dart';
import '../../ui/skeleton.dart';
import '../../ui/timeline.dart';
import '../../view/today.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({
    super.key,
    required this.dateLabel,
    this.headline = '',
    this.countdown,
    this.sub,
    this.showBed = false,
    this.rows = const [],
    this.loading = false,
    this.onOpenEntry,
    this.onLogFood,
    this.onGoingToBed,
    this.onSettings,
  });

  /// "Monday, Dec 14"
  final String dateLabel;

  /// The one next step: "Next: snack", "Snack time", "Day closed".
  final String headline;

  /// Time until the next window, with when its nudge rings.
  final TodayCountdown? countdown;

  /// A quiet line under the headline instead of a countdown.
  final String? sub;

  /// Offers Going to bed (from 9 PM).
  final bool showBed;
  final List<TimelineRow> rows;

  /// The day's data is still on its way: the date shows, and the headline and timeline are
  /// placeholder shapes the data replaces in place (ADR 0023).
  final bool loading;

  final void Function(String id)? onOpenEntry;
  final VoidCallback? onLogFood;
  final VoidCallback? onGoingToBed;
  final VoidCallback? onSettings;

  static const _headline = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 40,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 40 * -0.02,
    color: RhythmColors.ink,
  );

  static const _muted = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 16,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: RhythmColors.inkMuted,
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(24, top + 54, 24, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dateLabel.toUpperCase(), style: RhythmType.kick),
                    const SizedBox(height: 8),
                    if (loading)
                      const _HeadPlaceholder()
                    else
                      RhythmEnter.rise(
                        key: ValueKey(headline),
                        child: Text(headline, style: _headline),
                      ),
                    if (countdown case final countdown?) ...[
                      const SizedBox(height: 8),
                      _Countdown(countdown: countdown),
                    ],
                    if (sub case final sub?) ...[
                      const SizedBox(height: 8),
                      Text(sub, style: _muted),
                    ],
                    if (showBed) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          RhythmButton(
                            label: 'Going to bed',
                            onPressed: onGoingToBed,
                          ),
                          RhythmButton(
                            label: 'Log a snack',
                            variant: RhythmButtonVariant.outline,
                            onPressed: onLogFood,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: top + 44,
                right: 16,
                child: Press(
                  onTap: onSettings,
                  label: 'My rhythm settings',
                  child: const SizedBox.square(
                    dimension: 44,
                    child: Center(
                      child: RhythmIcon(
                        RhythmIcons.sliders,
                        size: 22,
                        color: RhythmColors.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
              child: loading
                  ? const _TimelinePlaceholder()
                  : Timeline(
                      rows: rows,
                      onOpenEntry: onOpenEntry,
                      onLogFood: onLogFood,
                    ),
            ),
          ),
          const SizedBox(height: navBarHeight),
        ],
      ),
    );
  }
}

/// "in 48 min · next nudge at 3:10", the time popping in.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.countdown});

  final TodayCountdown countdown;

  static const _style = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 17,
    fontWeight: FontWeight.w500,
    color: RhythmColors.inkMuted,
    fontFeatures: RhythmType.tabular,
  );

  @override
  Widget build(BuildContext context) {
    final value = Text(
      countdown.value,
      style: _style.copyWith(
        fontWeight: FontWeight.w800,
        color: RhythmColors.accentText,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        const Text('in ', style: _style),
        _Pop(key: ValueKey(countdown.value), child: value),
        Flexible(
          child: Text(
            ' · next nudge at ${countdown.around}',
            style: _style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// `.r-pop`: rises from 45% of its height below with a little overshoot, 520 ms.
class _Pop extends StatelessWidget {
  const _Pop({super.key, required this.child});

  final Widget child;

  static const _curve = Cubic(0.34, 1.36, 0.64, 1);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: FractionalTranslation(
          translation: Offset(0, 0.45 * (1 - _curve.transform(t))),
          child: child,
        ),
      ),
    );
  }
}

/// The headline and its line, as shapes.
class _HeadPlaceholder extends StatelessWidget {
  const _HeadPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(0, 4, 0, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(widthFactor: 0.62, height: 34, radius: 10),
          SizedBox(height: 12),
          Skeleton(widthFactor: 0.84, height: 14),
        ],
      ),
    );
  }
}

/// Two entries and the gap between them, as shapes on the timeline's rail.
class _TimelinePlaceholder extends StatelessWidget {
  const _TimelinePlaceholder();

  Widget _row({
    required double height,
    Widget? time,
    Widget? dot,
    Widget? body,
  }) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          SizedBox(width: 40, child: time),
          const SizedBox(width: 10),
          SizedBox(width: 14, height: height, child: dot),
          const SizedBox(width: 10),
          Expanded(child: body ?? const SizedBox()),
        ],
      ),
    );
  }

  Widget _entry() => _row(
    height: 76,
    time: const Align(
      alignment: Alignment.centerLeft,
      child: Skeleton(width: 34, height: 12),
    ),
    dot: const Center(
      child: SizedBox.square(
        dimension: 10,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: RhythmColors.rail,
            shape: BoxShape.circle,
          ),
        ),
      ),
    ),
    body: Container(
      height: 70,
      padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
      decoration: const BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(14)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: const Row(
        children: [
          Skeleton(width: 52, height: 52, radius: 10),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(widthFactor: 0.48, height: 13),
                SizedBox(height: 8),
                Skeleton(widthFactor: 0.72, height: 11),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _entry(),
        _row(
          height: 56,
          dot: const Center(
            child: SizedBox(
              width: 2,
              height: double.infinity,
              child: ColoredBox(color: RhythmColors.rail),
            ),
          ),
        ),
        _entry(),
      ],
    );
  }
}
