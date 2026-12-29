// My rhythm (ADR 0032, the day timeline locked 2026-12-21): pushed from Today's sliders button;
// back returns to Today. A day strip picks one of the coming seven days; the card under it is that day as a timeline
// (wake up, get ready, commitments, first meal, food nudges, going to bed, nudges stop), and a tap
// on a stop opens its page (stop_pages.dart), where it picks how it reaches you. One switch pauses
// every alert. Draws what it is given; SettingsPage (settings_page.dart) feeds it and saves.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_alarms.dart' show PhonePermission;
import '../../core/routines.dart' show Routines;
import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/person_button.dart';
import '../../ui/press.dart';
import '../../ui/pull_refresh.dart';
import '../../ui/settings_list.dart';
import '../../view/format.dart' show dayLabel, weekdayName;
import '../../view/rhythm.dart' show grantText;
import '../../view/rhythm_day.dart';
import '../../view/routine_settings.dart' show stepsLabel, usedByLabel;
import 'task_list.dart' show AddLink, SharedMark;

/// The lede under the title (moved from the old "Your day" section).
const rhythmLede = 'A guide, not a rulebook. Plans move with you.';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.day,
    this.strip,
    this.stops,
    this.others = const [],
    this.later = const [],
    this.paused = false,
    this.canCopy = false,
    this.canAdd = false,
    this.saveNotice,
    this.onBack,
    this.onOpenAccount,
    this.onRefresh,
    this.onDay,
    this.onStop,
    this.onHold,
    this.onCopy,
    this.onAdd,
    this.onPause,
    this.routines,
    this.onNewRoutine,
    this.missing = const [],
    this.onGrant,
  });

  /// The day shown.
  final String day;

  /// The seven days; null until the routines are known.
  final List<DayChipView>? strip;

  /// The shown day's stops; null until known.
  final List<DayStopView>? stops;

  /// Commitments not on the shown day, listed under it so they can be opened.
  final List<OtherCommitment> others;

  /// What is set just once past the strip (ADR 0043).
  final List<LaterOn> later;
  final bool paused;

  /// "Copy to other days": the shown day's wake time differs from another day's.
  final bool canCopy;

  /// "+ Add to this day": below the limit of commitments.
  final bool canAdd;

  /// Why the last change didn't save, in plain words.
  final String? saveNotice;
  final VoidCallback? onBack;
  final VoidCallback? onOpenAccount;
  final Future<void> Function()? onRefresh;
  final ValueChanged<String>? onDay;
  final ValueChanged<StopPage>? onStop;

  /// Press and hold on a stop whose next one can be changed (ADR 0049, 0050).
  final ValueChanged<StopPage>? onHold;
  final VoidCallback? onCopy;
  final VoidCallback? onAdd;
  final VoidCallback? onPause;

  /// For the Routines card (ADR 0033); null until known.
  final Routines? routines;

  /// "+ New routine"; null at the limit.
  final VoidCallback? onNewRoutine;

  /// What Android doesn't allow yet that a ringing stop needs (after an update resets it), each
  /// with its own Grant button, above the day.
  final List<PhonePermission> missing;
  final ValueChanged<PhonePermission>? onGrant;

  @override
  Widget build(BuildContext context) {
    final strip = this.strip;
    final stops = this.stops;
    return RhythmPage(
      title: 'My rhythm',
      backLabel: 'TODAY',
      backSemantics: 'Back to Today',
      onBack: onBack,
      trailing: PersonButton(onTap: onOpenAccount),
      onRefresh: onRefresh,
      children: [
        if (saveNotice case final notice?) NoticeLine(notice),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text(rhythmLede, style: _lede),
        ),
        if (missing.isNotEmpty)
          SettingsSection(
            title: 'Android needs',
            footnote: 'Updates can turn these off. Without them, alarms can’t reach you.',
            rows: [
              for (final p in missing)
                SettingsGrantLine(
                  text: grantText(p),
                  onAction: onGrant == null ? null : () => onGrant!(p),
                ),
            ],
          ),
        if (strip != null) DayStrip(days: strip, selected: day, onDay: onDay),
        if (strip != null)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Dot = a usual commitment · ring = just once\n'
              'Hold wake up or a commitment to skip or move it once',
              style: _small,
            ),
          ),
        if (stops != null)
          _DayCard(
            day: day,
            stops: stops,
            others: others,
            canCopy: canCopy,
            canAdd: canAdd,
            onStop: onStop,
            onHold: onHold,
            onCopy: onCopy,
            onAdd: onAdd,
          ),
        if (later.isNotEmpty) _LaterCard(later: later, onStop: onStop),
        if (routines case final r?)
          SettingsSection(
            title: 'Routines',
            footnote: r.shared.isEmpty
                ? 'Steps you do before more than one thing, such as getting '
                      'ready. Set them up once, use them in any plan.'
                : 'Building blocks for your day. Set the steps up once, then '
                      'add them to any plan, such as the gym.',
            rows: [
              for (final x in r.shared)
                SettingsLinkRow(
                  label: x.name,
                  hint: '${stepsLabel(x)}. ${usedByLabel(r, x.id)}',
                  mark: const SharedMark(),
                  onTap: onStop == null
                      ? null
                      : () => onStop!(RoutineStop(x.id)),
                ),
              if (onNewRoutine != null)
                AddLink(
                  text: '+ New routine',
                  label: 'New routine',
                  onTap: onNewRoutine,
                ),
            ],
          ),
        if (stops != null)
          SettingsSection(
            rows: [
              SettingsSwitchRow(
                label: 'Pause all alerts',
                hint: 'For a break. Your plan stays as it is.',
                on: paused,
                onToggle: onPause,
              ),
            ],
          ),
      ],
    );
  }
}

/// A My rhythm page: back link, title (and something on its right), then a scrolling column.
class RhythmPage extends StatelessWidget {
  const RhythmPage({
    super.key,
    required this.title,
    required this.backLabel,
    required this.backSemantics,
    required this.children,
    this.onBack,
    this.trailing,
    this.onRefresh,
  });

  final String title;

  /// "TODAY", "MY RHYTHM"
  final String backLabel;
  final String backSemantics;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Future<void> Function()? onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final list = SingleChildScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(16, 4, 16, 20 + insets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: children,
      ),
    );
    return ColoredBox(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(24, insets.top + 44, 72, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: const Offset(-8, 0),
                      child: Press(
                        onTap: onBack,
                        label: backSemantics,
                        child: SizedBox(
                          height: 44,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const RhythmIcon(
                                  RhythmIcons.back,
                                  size: 18,
                                  color: RhythmColors.inkMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(backLabel, style: _back),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: RhythmType.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (trailing case final trailing?)
                Positioned(top: insets.top + 44, right: 20, child: trailing),
            ],
          ),
          Expanded(
            child: onRefresh == null
                ? list
                : PullRefresh(onRefresh: onRefresh, child: list),
          ),
        ],
      ),
    );
  }
}

/// Why the last change didn't save, read out when it appears.
class NoticeLine extends StatelessWidget {
  const NoticeLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 14,
          height: 1.45,
          fontWeight: FontWeight.w600,
          color: RhythmColors.ink,
        ),
      ),
    ),
  );
}

/// Seven day buttons from today on: the weekday, the wake time, a dot when a usual commitment is on
/// the day and a ring when something just once is. The shown day is filled with the accent.
class DayStrip extends StatelessWidget {
  const DayStrip({
    super.key,
    required this.days,
    required this.selected,
    this.onDay,
  });

  final List<DayChipView> days;

  /// Its day key.
  final String selected;
  final ValueChanged<String>? onDay;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 4,
    children: [
      for (final day in days)
        Expanded(
          child: _DayButton(day: day, strip: this),
        ),
    ],
  );
}

class _DayButton extends StatelessWidget {
  const _DayButton({required this.day, required this.strip});

  final DayChipView day;
  final DayStrip strip;

  @override
  Widget build(BuildContext context) {
    final on = day.day == strip.selected;
    final mark = on ? RhythmColors.surface : RhythmColors.accent;
    final ink = on ? RhythmColors.surface : RhythmColors.ink;
    final muted = on ? RhythmColors.surface : RhythmColors.inkMuted;
    final wake = day.wake == 'off' ? 'no wake alarm' : 'wake at ${day.wake}';
    return Semantics(
      selected: on,
      child: Press(
        onTap: strip.onDay == null ? null : () => strip.onDay!(day.day),
        label:
            '${weekdayName(day.day)}, $wake'
            '${day.commitment ? ', a commitment' : ''}'
            '${day.once ? ', something just once' : ''}',
        child: Container(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 7),
          decoration: BoxDecoration(
            color: on ? RhythmColors.accentText : RhythmColors.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            spacing: 3,
            children: [
              Text(
                day.letters,
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              Text(
                day.wake,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: RhythmType.tabular,
                  color: muted,
                ),
              ),
              SizedBox(
                height: 7,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    if (day.commitment)
                      Container(
                        width: 7,
                        decoration: BoxDecoration(
                          color: mark,
                          shape: BoxShape.circle,
                        ),
                      ),
                    if (day.once)
                      Container(
                        width: 7,
                        decoration: BoxDecoration(
                          border: Border.all(color: mark, width: 2),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The shown day as a timeline, with "Copy to other days" and "+ Add to this day".
class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.stops,
    required this.others,
    required this.canCopy,
    required this.canAdd,
    this.onStop,
    this.onHold,
    this.onCopy,
    this.onAdd,
  });

  final String day;
  final List<DayStopView> stops;
  final List<OtherCommitment> others;
  final bool canCopy;
  final bool canAdd;
  final ValueChanged<StopPage>? onStop;
  final ValueChanged<StopPage>? onHold;
  final VoidCallback? onCopy;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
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
          children: [
            Expanded(
              child: Text(dayLabel(day).toUpperCase(), style: RhythmType.kick),
            ),
            if (canCopy)
              Press(
                onTap: onCopy,
                label: 'Copy ${weekdayName(day)}’s wake time to other days',
                child: const SizedBox(
                  height: 32,
                  child: Center(
                    child: Text('Copy to other days', style: _action),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Stack(
          children: [
            // The rail behind the dots, from the first dot to the last.
            Positioned(
              left: _timeWidth + 12 + 5,
              top: 30,
              bottom: 30,
              child: Container(width: 2, color: RhythmColors.accentSoft),
            ),
            Column(
              children: [
                for (final stop in stops)
                  _StopRow(
                    stop: stop,
                    onTap: stop.opens == null || onStop == null
                        ? null
                        : () => onStop!(stop.opens!),
                    onHold: stop.next == null || onHold == null
                        ? null
                        : () => onHold!(stop.opens!),
                  ),
              ],
            ),
          ],
        ),
        if (others.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: RhythmColors.line)),
            ),
            child: Text(
              'NOT ON ${weekdayName(day).toUpperCase()}S',
              style: RhythmType.kick,
            ),
          ),
          for (final o in others)
            Press(
              onTap: onStop == null
                  ? null
                  : () => onStop!(CommitmentStop(o.id)),
              label: '${o.name}, ${o.days}. Open',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        o.name,
                        style: const TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: RhythmColors.ink,
                        ),
                      ),
                    ),
                    Text(o.days, style: _small),
                    const SizedBox(width: 6),
                    const RhythmIcon(
                      RhythmIcons.chevronRight,
                      size: 16,
                      color: RhythmColors.inkMuted,
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (canAdd)
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: RhythmColors.line)),
            ),
            child: Press(
              onTap: onAdd,
              label: 'Add a commitment to ${weekdayName(day)}',
              child: const SizedBox(
                height: 48,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('+ Add to this day', style: _action),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// "LATER ON": what is set just once for a day past the strip.
class _LaterCard extends StatelessWidget {
  const _LaterCard({required this.later, this.onStop});

  final List<LaterOn> later;
  final ValueChanged<StopPage>? onStop;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('LATER ON', style: RhythmType.kick),
        for (final x in later)
          _StopRow(
            stop: (
              time: x.date,
              name: x.name,
              detail: x.when,
              strong: true,
              routine: false,
              opens: CommitmentStop(x.id),
              once: true,
              off: false,
              next: null,
            ),
            onTap: onStop == null ? null : () => onStop!(CommitmentStop(x.id)),
          ),
      ],
    ),
  );
}

class _OnceTag extends StatelessWidget {
  const _OnceTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: RhythmColors.accentSoft,
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Text(
      'Just once',
      style: TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: RhythmColors.accentSoftText,
      ),
    ),
  );
}

const double _timeWidth = 70;

class _StopRow extends StatelessWidget {
  const _StopRow({required this.stop, this.onTap, this.onHold});

  final DayStopView stop;
  final VoidCallback? onTap;
  final VoidCallback? onHold;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: _timeWidth,
            child: Text(
              stop.time,
              textAlign: TextAlign.right,
              maxLines: 1,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: RhythmType.tabular,
                color: RhythmColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: stop.strong ? RhythmColors.accent : RhythmColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: RhythmColors.accent, width: 2.5),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Flexible(
                      child: Text(
                        stop.name,
                        style: TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: stop.off
                              ? RhythmColors.inkMuted
                              : RhythmColors.ink,
                          decoration: stop.off
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    if (stop.routine) const SharedMark(),
                  ],
                ),
                const SizedBox(height: 2),
                Text(stop.detail, style: _small),
              ],
            ),
          ),
          if (stop.once) ...[const _OnceTag(), const SizedBox(width: 6)],
          if (onTap != null)
            const RhythmIcon(
              RhythmIcons.chevronRight,
              size: 16,
              color: RhythmColors.inkMuted,
            ),
        ],
      ),
    );
    return onTap == null
        ? Semantics(
            label: '${stop.time}, ${stop.name}, ${stop.detail}',
            excludeSemantics: true,
            child: row,
          )
        : Press(
            onTap: onTap,
            onHold: onHold,
            label: '${stop.time}, ${stop.name}, ${stop.detail}. Open',
            child: row,
          );
  }
}

const _lede = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  height: 1.45,
  color: RhythmColors.inkMuted,
);

const _small = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 12.5,
  height: 1.4,
  color: RhythmColors.inkMuted,
);

const _back = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  fontWeight: FontWeight.w700,
  letterSpacing: 13 * 0.06,
  color: RhythmColors.inkMuted,
);

const _action = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w700,
  color: RhythmColors.accentText,
);
