// A commitment in My rhythm (ADR 0031, board "Settings"; on a page of its own since ADR 0032): its
// days, time and get ready tasks; its ring time works itself out and shows live. Draws what it is given; SettingsPage
// makes each change (lib/view/routine_settings.dart) and saves it.

import 'package:flutter/widgets.dart';

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/chip.dart';
import '../../ui/name_field.dart';
import '../../ui/press.dart';
import '../../ui/settings_list.dart';
import '../../view/rhythm.dart' show minuteClock;
import '../../view/routine_settings.dart';
import 'task_list.dart';

/// What the sections ask of the page. Each callback is one tap.
class RoutineActions {
  const RoutineActions({
    required this.day,
    required this.start,
    required this.end,
    required this.rename,
    required this.buffer,
    required this.trip,
    required this.taskOpen,
    required this.taskAdd,
    required this.taskMove,
    required this.routineAdd,
    required this.test,
  });

  final void Function(String id, int day) day;

  /// Open the time picker for a commitment's start or end.
  final ValueChanged<String> start;
  final ValueChanged<String> end;
  final void Function(String id, String name) rename;
  final void Function(String id, int delta) buffer;
  final void Function(String id, int delta) trip;

  /// Open a task's own sheet (task_sheet.dart).
  final void Function(String id, String taskId) taskOpen;
  final ValueChanged<String> taskAdd;

  /// A task dragged by its handle from one place to another (positions before the move).
  final void Function(String id, int from, int to) taskMove;

  /// Open the sheet that adds a shared routine.
  final ValueChanged<String> routineAdd;

  /// Rings this commitment's alarm in a few seconds, to try it out.
  final ValueChanged<String> test;
}

/// One commitment: name and time, days, get ready tasks, buffer and the live ring time.
class CommitmentSection extends StatelessWidget {
  const CommitmentSection({
    super.key,
    required this.commitment,
    required this.routines,
    this.actions,
  });

  final Commitment commitment;

  /// All the settings, for the shared routines behind its tasks.
  final Routines routines;
  final RoutineActions? actions;

  @override
  Widget build(BuildContext context) {
    final c = commitment;
    final a = actions;
    final ring = ringLabel(c);
    final from = [
      for (final x in routines.shared)
        if (usesRoutine(c, x.id)) x.name,
    ].join(', ');
    return SettingsSection(
      rows: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: NameField(
                  key: ValueKey('name:${c.id}'),
                  name: c.name,
                  label: 'Commitment name',
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: RhythmColors.ink,
                  ),
                  onDone: a == null ? null : (name) => a.rename(c.id, name),
                ),
              ),
              _TimeChip(
                text: minuteClock(c.startMinutes),
                label: 'Starts at ${minuteClock(c.startMinutes)}',
                onTap: a == null ? null : () => a.start(c.id),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('to', style: mutedText),
              ),
              _TimeChip(
                text: minuteClock(c.endMinutes),
                label: 'Ends at ${minuteClock(c.endMinutes)}',
                onTap: a == null ? null : () => a.end(c.id),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: DayChips(
            days: c.days,
            what: c.name,
            onToggle: a == null ? null : (day) => a.day(c.id, day),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text('GET READY', style: RhythmType.kick),
        ),
        if (c.tasks.isNotEmpty)
          TaskList(
            ownerId: c.id,
            tasks: c.tasks,
            routines: routines,
            onOpen: a == null ? null : (taskId) => a.taskOpen(c.id, taskId),
            onMove: a == null ? null : (from, to) => a.taskMove(c.id, from, to),
          ),
        Wrap(
          spacing: 24,
          children: [
            AddLink(
              text: '+ Add a task',
              label: 'Add a task to ${c.name}',
              onTap: a == null ? null : () => a.taskAdd(c.id),
            ),
            AddLink(
              text: '+ Add a routine',
              label: 'Add a routine to ${c.name}',
              onTap: a == null ? null : () => a.routineAdd(c.id),
            ),
          ],
        ),
        if (from.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              spacing: 8,
              children: [
                const SharedMark(),
                Expanded(child: Text('From $from', style: mutedText)),
              ],
            ),
          ),
        SettingsStepperRow(
          label: 'Trip there',
          value: c.tripMinutes == 0 ? 'none' : '${c.tripMinutes} min',
          atLeast: c.tripMinutes <= 0,
          atMost: c.tripMinutes >= tripMinutesRange.$2,
          onLess: a == null ? null : () => a.trip(c.id, -5),
          onMore: a == null ? null : () => a.trip(c.id, 5),
        ),
        SettingsStepperRow(
          label: 'Buffer',
          value: '${c.bufferMinutes} min',
          atLeast: c.bufferMinutes <= 0,
          atMost: c.bufferMinutes >= 60,
          onLess: a == null ? null : () => a.buffer(c.id, -1),
          onMore: a == null ? null : () => a.buffer(c.id, 1),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 10),
          child: Semantics(
            container: true,
            label: 'Alarm rings at ${ring.at}, ${ring.why}',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: RhythmColors.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Alarm rings at', style: _onSoft),
                    Text(
                      ring.at,
                      style: const TextStyle(
                        fontFamily: RhythmType.family,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        color: RhythmColors.accentSoftText,
                        fontFeatures: RhythmType.tabular,
                      ),
                    ),
                    Text(ring.why, style: _onSoft),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Seven chips, Monday first; a picked day is filled with the accent.
class DayChips extends StatelessWidget {
  const DayChips({
    super.key,
    required this.days,
    required this.what,
    this.onToggle,
  });

  final int days;

  /// Whose days, for TalkBack ("Gym on Monday").
  final String what;
  final ValueChanged<int>? onToggle;

  static const _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Semantics(
            toggled: days & (1 << i) != 0,
            child: Press(
              onTap: onToggle == null ? null : () => onToggle!(i),
              label: '$what on ${_names[i]}',
              child: Container(
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: days & (1 << i) != 0
                      ? RhythmColors.accentText
                      : RhythmColors.ground,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  dayLetters[i],
                  style: TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: days & (1 << i) != 0
                        ? RhythmColors.surface
                        : RhythmColors.inkMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.text, required this.label, this.onTap});

  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: RhythmChip(text, size: ChipSize.value),
  );
}

const _onSoft = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: RhythmColors.accentSoftText,
);
