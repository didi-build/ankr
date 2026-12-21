// The pages a stop on My rhythm's day opens (ADR 0032, locked 2026-12-21): Wake up, a commitment,
// and Food nudges. Each has its own "How it reaches you": Alarm, Notification or Quiet, its sound
// and vibration. Draws what it is given; SettingsPage makes each change and saves it.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_alarms.dart' show PhonePermission;
import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/press.dart';
import '../../ui/settings_list.dart';
import '../../view/rhythm.dart';
import '../../view/rhythm_day.dart';
import '../../view/routine_settings.dart' show RemovedTask;
import 'routine_sections.dart';
import 'settings_screen.dart' show NoticeLine, RhythmPage;

/// Alarm | Notification | Quiet, with a line on what the picked one does.
class StyleChoice extends StatelessWidget {
  const StyleChoice({super.key, required this.value, this.onPick});

  final AlertStyle value;
  final ValueChanged<AlertStyle>? onPick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: RhythmColors.lineSoft,
            borderRadius: BorderRadius.circular(13),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final third = box.maxWidth / AlertStyle.values.length;
              return Stack(
                children: [
                  // The white pill slides to the pick (enter/exit ease, 220 ms).
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: RhythmCurves.easeMove,
                    left: third * value.index,
                    top: 0,
                    bottom: 0,
                    width: third,
                    child: Container(
                      decoration: BoxDecoration(
                        color: RhythmColors.surface,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14000000),
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final s in AlertStyle.values)
                        Expanded(
                          child: Semantics(
                            selected: s == value,
                            child: Press(
                              onTap: onPick == null ? null : () => onPick!(s),
                              label: styleWord(s),
                              child: Center(
                                child: Text(
                                  styleWord(s),
                                  style: TextStyle(
                                    fontFamily: RhythmType.family,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: s == value
                                        ? RhythmColors.ink
                                        : RhythmColors.inkMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Text(styleHint(value), style: _hint),
        ),
      ],
    ),
  );
}

/// The "How it reaches you" section: the style, then [rows] (sound, vibrate…) for a style that
/// makes a sound.
class ReachSection extends StatelessWidget {
  const ReachSection({
    super.key,
    required this.style,
    this.onStyle,
    this.rows = const [],
    this.footnote,
  });

  final AlertStyle style;
  final ValueChanged<AlertStyle>? onStyle;
  final List<Widget> rows;
  final String? footnote;

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: 'How it reaches you',
    footnote: footnote,
    rows: [
      StyleChoice(value: style, onPick: onStyle),
      if (style != AlertStyle.quiet) ...rows,
    ],
  );
}

// --- Wake up ----------------------------------------------------------------------------------

/// What the Wake up page asks of SettingsPage.
class WakeActions {
  const WakeActions({
    required this.on,
    required this.timeHere,
    required this.usualTime,
    required this.day,
    required this.style,
    required this.vibrate,
  });

  final ValueChanged<bool> on;

  /// Opens the time picker for the shown weekday.
  final VoidCallback timeHere;

  /// Opens the time picker for the usual time.
  final VoidCallback usualTime;

  /// A day chip, 0 = Monday.
  final ValueChanged<int> day;
  final ValueChanged<AlertStyle> style;
  final ValueChanged<bool> vibrate;
}

class WakePage extends StatelessWidget {
  const WakePage({
    super.key,
    required this.wake,
    required this.weekday,
    this.actions,
    this.sound,
    this.onSound,
    this.onBack,
    this.notice,
  });

  final WakeAlarm wake;

  /// The weekday the page was opened from (1 = Monday).
  final int weekday;
  final WakeActions? actions;

  /// The phone's sound name for the wake alarm (null off a phone: no row).
  final String? sound;
  final VoidCallback? onSound;
  final VoidCallback? onBack;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final a = actions;
    final day = weekdayFullName(weekday);
    final here = wakeMinutesOn(wake, weekday);
    final own = wake.byDay[weekday - 1] != null;
    final wakesHere = appliesOn(wake.days, weekday);
    return RhythmPage(
      title: 'Wake up',
      backLabel: 'MY RHYTHM',
      backSemantics: 'Back to My rhythm',
      onBack: onBack,
      children: [
        if (notice case final notice?) NoticeLine(notice),
        SettingsSection(
          title: 'When',
          footnote: wake.on
              ? 'Each day can have a time of its own. Pick a day on My rhythm to see it.'
              : null,
          rows: [
            SettingsSwitchRow(
              label: 'Wake alarm',
              on: wake.on,
              onToggle: a == null ? null : () => a.on(!wake.on),
            ),
            if (wake.on) ...[
              if (wakesHere)
                SettingsPickRow(
                  label: own ? 'On ${day}s' : '$day (usual time)',
                  value: minuteClock(here),
                  onTap: a?.timeHere,
                ),
              SettingsPickRow(
                label: 'Usual time',
                value: minuteClock(wake.minutes),
                onTap: a?.usualTime,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: DayChips(
                  days: wake.days,
                  what: 'Wake alarm',
                  onToggle: a?.day,
                ),
              ),
            ],
          ],
        ),
        if (wake.on)
          ReachSection(
            style: wake.style,
            onStyle: a?.style,
            rows: [
              if (sound case final sound?)
                SettingsPickRow(label: 'Sound', value: sound, onTap: onSound),
              SettingsSwitchRow(
                label: 'Vibrate',
                on: wake.vibrate,
                onToggle: a == null ? null : () => a.vibrate(!wake.vibrate),
              ),
            ],
            footnote: switch (wake.style) {
              AlertStyle.alarm => 'Slide the sun up to stop it, down to snooze. Each snooze is shorter (9, 7, 5, 3 min), then there is none. Five minutes later it asks if you’re still up.',
              AlertStyle.notification => 'Tap the card to open the sun and answer it. Snoozes and “Still up?” work as with an alarm.',
              AlertStyle.quiet => 'Today still shows your wake time.',
            },
          ),
      ],
    );
  }
}

// --- A commitment -----------------------------------------------------------------------------

class CommitmentPage extends StatefulWidget {
  const CommitmentPage({
    super.key,
    required this.commitment,
    this.removed,
    this.actions,
    this.sound,
    this.onSound,
    this.onStyle,
    this.onVibrate,
    this.onRemove,
    this.onBack,
    this.notice,
  });

  final Commitment commitment;
  final RemovedTask? removed;
  final RoutineActions? actions;

  /// The phone's sound name for commitment alarms (null off a phone: no row).
  final String? sound;
  final VoidCallback? onSound;
  final ValueChanged<AlertStyle>? onStyle;
  final ValueChanged<bool>? onVibrate;
  final VoidCallback? onRemove;
  final VoidCallback? onBack;
  final String? notice;

  @override
  State<CommitmentPage> createState() => _CommitmentPageState();
}

class _CommitmentPageState extends State<CommitmentPage> {
  /// Remove takes two taps: the first asks.
  bool _asking = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.commitment;
    final a = widget.actions;
    return RhythmPage(
      title: c.name,
      backLabel: 'MY RHYTHM',
      backSemantics: 'Back to My rhythm',
      onBack: widget.onBack,
      children: [
        if (widget.notice case final notice?) NoticeLine(notice),
        CommitmentSection(
          key: ValueKey('commitment:${c.id}'),
          commitment: c,
          removed: widget.removed,
          actions: a,
        ),
        ReachSection(
          style: c.style,
          onStyle: widget.onStyle,
          rows: [
            if (widget.sound case final sound?)
              SettingsPickRow(
                label: 'Sound',
                value: sound,
                onTap: widget.onSound,
              ),
            SettingsSwitchRow(
              label: 'Vibrate',
              on: c.vibrate,
              onToggle: widget.onVibrate == null
                  ? null
                  : () => widget.onVibrate!(!c.vibrate),
            ),
          ],
          footnote: c.style == AlertStyle.quiet
              ? 'Today still shows it, with its get ready steps.'
              : 'One sound for every commitment.',
        ),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: _PageButton(
                text: 'Test alarm',
                label: 'Test the ${c.name} alarm',
                onTap: a == null ? null : () => a.test(c.id),
              ),
            ),
            Expanded(
              child: _PageButton(
                text: _asking ? 'Tap again to remove' : 'Remove ${c.name}',
                label: _asking
                    ? 'Tap again to remove ${c.name}'
                    : 'Remove ${c.name}',
                muted: true,
                onTap: widget.onRemove == null
                    ? null
                    : () {
                        if (_asking) {
                          widget.onRemove!();
                        } else {
                          setState(() => _asking = true);
                        }
                      },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.text,
    required this.label,
    this.onTap,
    this.muted = false,
  });

  final String text;
  final String label;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: Container(
      height: 50,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: muted ? RhythmColors.inkMuted : RhythmColors.ink,
        ),
      ),
    ),
  );
}

// --- Food nudges ------------------------------------------------------------------------------

class FoodPage extends StatelessWidget {
  const FoodPage({
    super.key,
    required this.rhythm,
    required this.style,
    this.sound,
    this.onSound,
    this.onToggle,
    this.onStep,
    this.onStyle,
    this.onGrant,
    this.onBack,
    this.notice,
  });

  final RhythmView rhythm;
  final AlertStyle style;

  /// The phone's sound name for food alarms (null off a phone: no row).
  final String? sound;
  final VoidCallback? onSound;
  final ValueChanged<RhythmSwitch>? onToggle;

  /// A stepper moved by one step, -1 or 1.
  final void Function(bool nudgeAfter, int delta)? onStep;
  final ValueChanged<AlertStyle>? onStyle;
  final ValueChanged<PhonePermission>? onGrant;
  final VoidCallback? onBack;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final r = rhythm;
    VoidCallback? toggle(RhythmSwitch which) =>
        onToggle == null ? null : () => onToggle!(which);
    VoidCallback? step(bool nudgeAfter, int delta) =>
        onStep == null ? null : () => onStep!(nudgeAfter, delta);
    final List<PhonePermission> missing = switch (style) {
      AlertStyle.alarm => r.alarmsMissing,
      AlertStyle.notification => r.notificationsMissing,
      AlertStyle.quiet => const [],
    };
    return RhythmPage(
      title: 'Food nudges',
      backLabel: 'MY RHYTHM',
      backSemantics: 'Back to My rhythm',
      onBack: onBack,
      children: [
        if (notice case final notice?) NoticeLine(notice),
        SettingsSection(
          title: 'When',
          footnote: r.nudges
              ? 'Counted from your last log. The soft reminder follows if you haven’t eaten yet.'
              : 'Off: no reminders. Your rhythm still shows on Today.',
          rows: [
            SettingsSwitchRow(
              label: 'Food nudges',
              on: r.nudges,
              onToggle: toggle(RhythmSwitch.nudges),
            ),
            if (r.nudges) ...[
              SettingsStepperRow(
                label: 'Nudge me after',
                value: r.nudgeAfter.value,
                atLeast: r.nudgeAfter.atLeast,
                atMost: r.nudgeAfter.atMost,
                onLess: step(true, -1),
                onMore: step(true, 1),
              ),
              SettingsStepperRow(
                label: 'Soft reminder at',
                value: r.softReminder.value,
                atLeast: r.softReminder.atLeast,
                atMost: r.softReminder.atMost,
                onLess: step(false, -1),
                onMore: step(false, 1),
              ),
              SettingsValueRow(label: 'Snooze for', value: r.snoozeFor),
              SettingsValueRow(label: 'Stop at', value: r.stopNudgesAt),
            ],
          ],
        ),
        if (r.nudges)
          ReachSection(
            style: style,
            onStyle: onStyle,
            rows: [
              for (final p in missing)
                SettingsGrantLine(
                  text: grantText(p),
                  onAction: onGrant == null ? null : () => onGrant!(p),
                ),
              if (style == AlertStyle.alarm) ...[
                if (sound case final sound?)
                  SettingsPickRow(label: 'Sound', value: sound, onTap: onSound),
                SettingsSwitchRow(
                  label: 'Vibrate',
                  on: r.alarmVibrate,
                  onToggle: toggle(RhythmSwitch.alarmVibrate),
                ),
                SettingsSwitchRow(
                  label: 'Start quiet, then louder',
                  hint: 'Volume rises over about 20 seconds.',
                  on: r.louder,
                  onToggle: toggle(RhythmSwitch.louder),
                ),
              ] else ...[
                SettingsSwitchRow(
                  label: 'Vibrate',
                  on: r.notificationVibrate,
                  onToggle: toggle(RhythmSwitch.notificationVibrate),
                ),
                SettingsSwitchRow(
                  label: 'Keep it pinned',
                  hint: 'Stays at the top of your notifications until you log or snooze.',
                  on: r.pinned,
                  onToggle: toggle(RhythmSwitch.pinned),
                ),
              ],
            ],
            footnote: style == AlertStyle.alarm
                ? 'Locked phone: the full anchor screen. In use: a large banner over the app. Once you answer, a pinned note says when it comes back.'
                : null,
          ),
      ],
    );
  }
}

const _hint = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  height: 1.4,
  color: RhythmColors.inkMuted,
);
