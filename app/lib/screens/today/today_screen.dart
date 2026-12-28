// Home: the day as a timeline, led by the one next step (screens/today/TodayScreen.tsx). Draws
// what it is given; TodayPage (today_page.dart) feeds it from the cache and the clock.

import 'package:flutter/widgets.dart';

import '../../shell/nav_bar.dart';
import '../../theme/rhythm.dart';
import '../../ui/pull_refresh.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/motion.dart';
import '../../ui/entry_pager.dart';
import '../../ui/press.dart';
import '../../ui/rhythm_button.dart';
import '../../ui/skeleton.dart';
import '../../ui/routine_timeline.dart';
import '../../ui/timeline.dart';
import '../../view/day_parts.dart';
import '../../view/routine_day.dart';
import '../../view/today.dart';
import '../../data/models.dart' show DayRun;

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.dateLabel,
    this.headline = '',
    this.countdown,
    this.sub,
    this.showBed = false,
    this.rows = const [],
    this.routine = const [],
    this.pages = const [],
    this.loading = false,
    this.onHeadline,
    this.onOpenReady,
    this.onEditWake,
    this.onEditReady,
    this.onEditCommitment,
    this.onPlanned,
    this.onChange,
    this.tomorrow = const [],
    this.onEditEntry,
    this.onOverlay,
    this.onLogFood,
    this.onGoingToBed,
    this.onSettings,
    this.onRefresh,
    this.toast,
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

  /// The wake alarm and commitments, among the food by time (ADR 0031, 0042).
  final List<RoutineRow> routine;

  /// A tap on the headline (the get-ready countdown opens its checklist).
  final VoidCallback? onHeadline;

  /// "Open checklist" on a running get-ready block.
  final void Function(String runId)? onOpenReady;

  /// Edit on "Up" and on a finished get-ready block, once opened (ADR 0040).
  final ValueChanged<WakeRow>? onEditWake;
  final ValueChanged<ReadyBlock>? onEditReady;

  /// Edit on a commitment with no get-ready block, once opened (ADR 0042).
  final ValueChanged<CommitmentRow>? onEditCommitment;

  /// A tap on something set for later today.
  final ValueChanged<DayRun>? onPlanned;

  /// A tap on something set just once, by its commitment's id (ADR 0043).
  final ValueChanged<String>? onChange;

  /// What is set just once for tomorrow, under the day.
  final List<NextOnce> tomorrow;

  /// Edit on an opened entry.
  final ValueChanged<PagerEntry>? onEditEntry;

  /// The entries the pager pages through, in order.
  final List<PagerEntry> pages;

  /// The entry pager opened (true) or started closing (false): the frame hides or brings back
  /// its nav.
  final ValueChanged<bool>? onOverlay;

  /// The day's data is still on its way: the date shows, and the headline and timeline are
  /// placeholder shapes the data replaces in place (ADR 0023).
  final bool loading;

  final VoidCallback? onLogFood;
  final VoidCallback? onGoingToBed;
  final VoidCallback? onSettings;

  /// A slim toast over the top of the page (an app update), above the date.
  final Widget? toast;

  /// Pull to refresh.
  final Future<void> Function()? onRefresh;

  @override
  State<TodayScreen> createState() => TodayScreenState();
}

class TodayScreenState extends State<TodayScreen> {
  final _cards = <String, GlobalKey>{};
  final _pager = GlobalKey<EntryPagerState>();

  /// The routine rows opened, by key: kept here, since a log can move a row to another part.
  final _opened = ValueNotifier<Set<String>>(const {});

  @override
  void dispose() {
    _opened.dispose();
    super.dispose();
  }

  /// The entry the pager opened on, while it is open.
  String? _openId;

  /// The page the pager shows now (its card hides under it).
  int? _pagerAt;
  bool _pagerClosing = false;

  GlobalKey _cardKey(String id) => _cards.putIfAbsent(id, GlobalKey.new);

  Rect? _cardRect(String id) {
    final box = _cards[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _open(String id) {
    setState(() {
      _openId = id;
      _pagerAt = null;
      _pagerClosing = false;
    });
    widget.onOverlay?.call(true);
  }

  /// Whether the pager is open (the Android back gesture closes it first).
  bool get pagerOpen => _openId != null && !_pagerClosing;

  /// Slides the pager away; settles once it is gone.
  Future<void> closePager() async => _pager.currentState?.close();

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
    final TodayScreen(
      :dateLabel,
      :headline,
      :countdown,
      :sub,
      :showBed,
      :rows,
      :routine,
      :pages,
      :loading,
      :onHeadline,
      :onLogFood,
      :onGoingToBed,
      :onSettings,
    ) = widget;
    final start = pages.indexWhere((p) => p.id == _openId);
    final shownId = start < 0 || _pagerClosing
        ? null
        : pages[(_pagerAt ?? start).clamp(0, pages.length - 1)].id;
    final top = MediaQuery.paddingOf(context).top;
    final page = ColoredBox(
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
                        child: onHeadline == null
                            ? Text(headline, style: _headline)
                            : Press(
                                onTap: onHeadline,
                                label: '$headline. Open the checklist',
                                child: Text(headline, style: _headline),
                              ),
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
            child: PullRefresh(
              onRefresh: widget.onRefresh,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                // Room to scroll the last row clear of the nav floating over the list.
                padding: EdgeInsets.fromLTRB(
                  24,
                  6,
                  24,
                  24 + navBarHeight + MediaQuery.paddingOf(context).bottom,
                ),
                child: loading
                    ? const _TimelinePlaceholder()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, part) in dayParts(
                            routine,
                            rows,
                          ).indexed)
                            switch (part) {
                              RoutinePart(:final rows) => Padding(
                                key: ValueKey(routineRowKey(rows.first)),
                                padding: const EdgeInsets.only(bottom: 10),
                                child: RoutineTimeline(
                                  rows: rows,
                                  opened: _opened,
                                  onOpenReady: widget.onOpenReady,
                                  onEditWake: widget.onEditWake,
                                  onEditReady: widget.onEditReady,
                                  onEditCommitment: widget.onEditCommitment,
                                  onPlanned: widget.onPlanned,
                                  onChange: widget.onChange,
                                ),
                              ),
                              FoodPart(:final rows) => Timeline(
                                key: ValueKey('food-$i'),
                                rows: rows,
                                onOpenEntry: _open,
                                onLogFood: onLogFood,
                                hiddenEntryId: shownId,
                                cardKey: _cardKey,
                              ),
                            },
                          for (final next in widget.tomorrow)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: TomorrowCard(
                                next: next,
                                onTap: widget.onChange == null
                                    ? null
                                    : () => widget.onChange!(next.id),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
    final screen = Stack(
      children: [
        page,
        if (widget.toast case final toast?)
          Positioned(
            top: top + 6,
            left: 16,
            right: 16,
            child: Center(child: toast),
          ),
      ],
    );
    if (start < 0) return screen;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) closePager();
      },
      child: Stack(
        children: [
          screen,
          Positioned.fill(
            child: EntryPager(
              key: _pager,
              entries: pages,
              startIndex: start,
              cardRect: _cardRect,
              onChange: (i) => setState(() => _pagerAt = i),
              onEdit: widget.onEditEntry,
              onClosing: () {
                setState(() => _pagerClosing = true);
                widget.onOverlay?.call(false);
              },
              onClose: () => setState(() {
                _openId = null;
                _pagerAt = null;
                _pagerClosing = false;
              }),
            ),
          ),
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
