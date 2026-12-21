// My rhythm (screens/settings/SettingsScreen.tsx): pushed from Today's sliders button; back
// returns to Today. Draws what it is given; SettingsPage (settings_page.dart) feeds it and saves.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_alarms.dart';
import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/pull_refresh.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/person_button.dart';
import '../../ui/press.dart';
import '../../ui/settings_list.dart';
import '../../view/rhythm.dart';
import '../../view/routine_settings.dart' show RemovedTask;
import 'routine_sections.dart';

/// Your day: the ideal day template, read-only for now.
typedef YourDay = ({
  String firstMeal,
  String gentleAim,
  String bedOfferAfter,
  String newDayAt,
});

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.rhythm,
    required this.day,
    this.notificationSound = 'Soft chime',
    this.alarmSound = 'Ship’s bell',
    this.saveNotice,
    this.onBack,
    this.onOpenAccount,
    this.onToggle,
    this.onStep,
    this.onRefresh,
    this.onGrant,
    this.routines,
    this.removedTask,
    this.routineActions,
    this.sounds,
    this.onPickSound,
  });

  final RhythmView rhythm;
  final YourDay day;
  final String notificationSound;
  final String alarmSound;

  /// Why the last change didn't save, in plain words.
  final String? saveNotice;
  final VoidCallback? onBack;
  final VoidCallback? onOpenAccount;
  final ValueChanged<RhythmSwitch>? onToggle;

  /// A stepper moved by one step, -1 or 1.
  final void Function(bool nudgeAfter, int delta)? onStep;

  /// Pull to refresh.
  final Future<void> Function()? onRefresh;

  /// Grant permission on one missing permission's line: opens that permission's page only.
  final ValueChanged<PhonePermission>? onGrant;

  /// The wake alarm and commitments (ADR 0031); their sections wait until they are known.
  final Routines? routines;

  /// A task just removed, offered back with Undo in its commitment.
  final RemovedTask? removedTask;

  /// Each alarm's sound name, from the phone (null off a phone: the sounds can't change).
  final Map<AlarmSoundKind, String>? sounds;

  /// Opens the phone's sound list for one kind of alarm.
  final ValueChanged<AlarmSoundKind>? onPickSound;
  final RoutineActions? routineActions;

  VoidCallback? _pick(AlarmSoundKind kind) {
    final pick = onPickSound;
    return pick == null ? null : () => pick(kind);
  }

  @override
  Widget build(BuildContext context) {
    final r = rhythm;
    final insets = MediaQuery.paddingOf(context);
    VoidCallback? toggle(RhythmSwitch which) =>
        onToggle == null ? null : () => onToggle!(which);
    VoidCallback? step(bool nudgeAfter, int delta) =>
        onStep == null ? null : () => onStep!(nudgeAfter, delta);

    return ColoredBox(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(24, insets.top + 44, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: const Offset(-8, 0),
                      child: Press(
                        onTap: onBack,
                        label: 'Back to Today',
                        child: const SizedBox(
                          height: 44,
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                RhythmIcon(
                                  RhythmIcons.back,
                                  size: 18,
                                  color: RhythmColors.inkMuted,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'TODAY',
                                  style: TextStyle(
                                    fontFamily: RhythmType.family,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 13 * 0.06,
                                    color: RhythmColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text('My rhythm', style: RhythmType.headline),
                  ],
                ),
              ),
              Positioned(
                top: insets.top + 44,
                right: 20,
                child: PersonButton(onTap: onOpenAccount),
              ),
            ],
          ),
          Expanded(
            child: PullRefresh(
              onRefresh: onRefresh,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(16, 4, 16, 20 + insets.bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    if (saveNotice case final notice?)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            notice,
                            style: const TextStyle(
                              fontFamily: RhythmType.family,
                              fontSize: 14,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: RhythmColors.ink,
                            ),
                          ),
                        ),
                      ),
                    if (routines case final routines?) ...[
                      WakeUpSection(
                        wake: routines.wake,
                        actions: routineActions,
                        sound: sounds?[AlarmSoundKind.wake],
                        onSound: _pick(AlarmSoundKind.wake),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                        child: Text('COMMITMENTS', style: RhythmType.kick),
                      ),
                      if (sounds?[AlarmSoundKind.commitment] case final sound?)
                        SettingsSection(
                          footnote: 'One sound for every commitment’s alarm.',
                          rows: [
                            SettingsPickRow(
                              label: 'Alarm sound',
                              value: sound,
                              onTap: _pick(AlarmSoundKind.commitment),
                            ),
                          ],
                        ),
                      for (final c in routines.commitments)
                        CommitmentSection(
                          key: ValueKey('commitment:${c.id}'),
                          commitment: c,
                          removed: removedTask?.commitmentId == c.id
                              ? removedTask
                              : null,
                          actions: routineActions,
                        ),
                      if (routines.commitments.length < maxCommitments)
                        AddCommitmentButton(
                          onTap: routineActions?.addCommitment,
                        ),
                      const SizedBox(height: 10),
                    ],
                    SettingsSection(
                      footnote: r.nudgesNote,
                      rows: [
                        SettingsSwitchRow(
                          label: 'Nudges',
                          title: true,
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
                          SettingsValueRow(
                            label: 'Stop nudges at',
                            value: r.stopNudgesAt,
                          ),
                          SettingsValueRow(
                            label: 'Snooze for',
                            value: r.snoozeFor,
                          ),
                        ],
                      ],
                    ),
                    SettingsSection(
                      footnote: r.notificationsNote,
                      rows: [
                        SettingsSwitchRow(
                          label: 'Notifications',
                          hint: 'In your notification bar and as a pop-up.',
                          title: true,
                          on: r.notifications,
                          onToggle: toggle(RhythmSwitch.notifications),
                        ),
                        for (final p in r.notificationsMissing)
                          SettingsGrantLine(
                            text: grantText(p),
                            onAction: onGrant == null
                                ? null
                                : () => onGrant!(p),
                          ),
                        if (r.notifications) ...[
                          SettingsSwitchRow(
                            label: 'In the notification bar',
                            hint: 'Waits in your list when you pull down from the top.',
                            on: r.bar,
                            onToggle: toggle(RhythmSwitch.bar),
                          ),
                          // With alarms on, the alarm rings and a pinned note follows an
                          // answer; no pop-up and nothing to choose (Didi, 2026-12-21).
                          if (r.bar && !r.alarms)
                            SettingsSwitchRow(
                              label: 'Keep it pinned',
                              hint: 'Stays at the top of your notifications and lock screen, like music that’s playing, until you log or snooze.',
                              nested: true,
                              on: r.pinned,
                              onToggle: toggle(RhythmSwitch.pinned),
                            ),
                          if (!r.alarms)
                            SettingsSwitchRow(
                              label: 'Pop-up',
                              hint: r.popupHint,
                              on: r.popup,
                              onToggle: toggle(RhythmSwitch.popup),
                            ),
                          SettingsTextRow(
                            label: 'Sound',
                            value: notificationSound,
                          ),
                          SettingsSwitchRow(
                            label: 'Vibrate',
                            on: r.notificationVibrate,
                            onToggle: toggle(RhythmSwitch.notificationVibrate),
                          ),
                        ],
                      ],
                    ),
                    SettingsSection(
                      footnote: r.alarmsNote,
                      rows: [
                        SettingsSwitchRow(
                          label: 'Alarms',
                          hint: 'Rings until you answer.',
                          title: true,
                          on: r.alarms,
                          onToggle: toggle(RhythmSwitch.alarms),
                        ),
                        for (final p in r.alarmsMissing)
                          SettingsGrantLine(
                            text: grantText(p),
                            onAction: onGrant == null
                                ? null
                                : () => onGrant!(p),
                          ),
                        if (r.alarms) ...[
                          if (sounds?[AlarmSoundKind.food] case final sound?)
                            SettingsPickRow(
                              label: 'Sound',
                              value: sound,
                              onTap: _pick(AlarmSoundKind.food),
                            )
                          else
                            SettingsTextRow(label: 'Sound', value: alarmSound),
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
                        ],
                      ],
                    ),
                    SettingsSection(
                      title: 'Your day',
                      lede: 'A guide, not a rulebook. Plans move with you.',
                      footnote:
                          'Your day starts with your first log and ends at bed. A log before ${day.newDayAt.replaceFirst(':00 ', ' ')} stays with the day before.',
                      rows: [
                        SettingsValueRow(
                          label: 'First meal',
                          value: day.firstMeal,
                        ),
                        SettingsValueRow(
                          label: 'Gentle aim',
                          value: day.gentleAim,
                        ),
                        SettingsValueRow(
                          label: 'Offer “Going to bed” after',
                          value: day.bedOfferAfter,
                        ),
                        SettingsValueRow(
                          label: 'New day starts at',
                          value: day.newDayAt,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
