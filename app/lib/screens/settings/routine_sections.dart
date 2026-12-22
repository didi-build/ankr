// A commitment in My rhythm (ADR 0031, board "Settings"; on a page of its own since ADR 0032): its
// days, time and get ready tasks; its ring time works itself out and shows live. Draws what it is given; SettingsPage
// makes each change (lib/view/routine_settings.dart) and saves it.

import 'package:flutter/widgets.dart';

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/chip.dart';
import '../../ui/name_field.dart';
import '../../ui/press.dart';
import '../../ui/reorder_handle.dart';
import '../../ui/settings_list.dart';
import '../../view/rhythm.dart' show minuteClock;
import '../../view/routine_settings.dart';

/// What the sections ask of the page. Each callback is one tap.
class RoutineActions {
  const RoutineActions({
    required this.day,
    required this.start,
    required this.end,
    required this.rename,
    required this.buffer,
    required this.taskOpen,
    required this.taskAdd,
    required this.taskMove,
    required this.test,
    required this.undo,
  });

  final void Function(String id, int day) day;

  /// Open the time picker for a commitment's start or end.
  final ValueChanged<String> start;
  final ValueChanged<String> end;
  final void Function(String id, String name) rename;
  final void Function(String id, int delta) buffer;

  /// Open a task's own sheet (task_sheet.dart).
  final void Function(String id, String taskId) taskOpen;
  final ValueChanged<String> taskAdd;

  /// A task dragged by its handle from one place to another (positions before the move).
  final void Function(String id, int from, int to) taskMove;

  /// Rings this commitment's alarm in a few seconds, to try it out.
  final ValueChanged<String> test;

  /// Puts the last removed task back.
  final VoidCallback undo;
}

/// One commitment: name and time, days, get ready tasks, buffer and the live ring time.
class CommitmentSection extends StatelessWidget {
  const CommitmentSection({
    super.key,
    required this.commitment,
    this.removed,
    this.actions,
  });

  final Commitment commitment;

  /// A task just removed from this commitment, offered back with Undo.
  final RemovedTask? removed;
  final RoutineActions? actions;

  @override
  Widget build(BuildContext context) {
    final c = commitment;
    final a = actions;
    final ring = ringLabel(c);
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
                child: Text('to', style: _muted),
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
        if (c.tasks.isNotEmpty) _TaskList(commitment: c, actions: a),
        if (removed case final r?) _UndoLine(removed: r, actions: a),
        Press(
          onTap: a == null ? null : () => a.taskAdd(c.id),
          label: 'Add a task to ${c.name}',
          child: const SizedBox(
            height: 44,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('+ Add a task', style: _link),
            ),
          ),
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

/// The get-ready tasks in the order they're done; each drags by its handle to a new place.
class _TaskList extends StatelessWidget {
  const _TaskList({required this.commitment, this.actions});

  final Commitment commitment;
  final RoutineActions? actions;

  @override
  Widget build(BuildContext context) {
    final c = commitment;
    final a = actions;
    return ReorderableList(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: c.tasks.length,
      onReorderItem: (from, to) => a?.taskMove(c.id, from, to),
      proxyDecorator: liftedRow,
      itemBuilder: (context, i) {
        final t = c.tasks[i];
        return DecoratedBox(
          key: ValueKey('task-row:${c.id}:${t.id}'),
          decoration: BoxDecoration(
            border: i == 0
                ? null
                : const Border(top: BorderSide(color: RhythmColors.lineSoft)),
          ),
          child: _TaskRow(
            commitmentId: c.id,
            task: t,
            index: i,
            count: c.tasks.length,
            actions: a,
          ),
        );
      },
    );
  }
}

/// One task: its name with its small items under it, its rough minutes and the handle. A tap opens
/// its sheet, where all of them are changed.
class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.commitmentId,
    required this.task,
    required this.index,
    required this.count,
    this.actions,
  });

  final String commitmentId;
  final RoutineTask task;
  final int index;
  final int count;
  final RoutineActions? actions;

  @override
  Widget build(BuildContext context) {
    final a = actions;
    final t = task;
    final items = t.items.join(' · ');
    return Row(
      children: [
        Expanded(
          child: Press(
            onTap: a == null ? null : () => a.taskOpen(commitmentId, t.id),
            label: [
              '${t.name}, about ${t.minutes} min',
              if (t.items.isNotEmpty) 'Don’t forget ${t.items.join(', ')}',
              'Change',
            ].join('. '),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(t.name, style: _taskName),
                            if (items.isNotEmpty) Text(items, style: _items),
                          ],
                        ),
                      ),
                      Text('~${t.minutes} min', style: _minutes),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ReorderHandle(
          index: index,
          what: t.name,
          onUp: a == null || index == 0
              ? null
              : () => a.taskMove(commitmentId, index, index - 1),
          onDown: a == null || index == count - 1
              ? null
              : () => a.taskMove(commitmentId, index, index + 1),
        ),
      ],
    );
  }
}

const _taskName = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 16,
  fontWeight: FontWeight.w600,
  color: RhythmColors.ink,
);

const _items = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
);

const _minutes = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

class _UndoLine extends StatelessWidget {
  const _UndoLine({required this.removed, this.actions});

  final RemovedTask removed;
  final RoutineActions? actions;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Removed “${removed.task.name}”.',
              style: _muted,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Press(
          onTap: actions?.undo,
          label: 'Undo',
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Text('Undo', style: _link),
          ),
        ),
      ],
    ),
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

const _muted = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: RhythmColors.inkMuted,
);

const _link = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w700,
  color: RhythmColors.accentText,
);

const _onSoft = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: RhythmColors.accentSoftText,
);
