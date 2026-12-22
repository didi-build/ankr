// A shared routine's own page (ADR 0033, canvas "Ankr reusable routines", board 4): its name, its
// steps, and the plans that use it with when each one rings, which moves as a step changes. Draws
// what it is given; SettingsPage makes each change and saves it.

import 'package:flutter/widgets.dart';

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/name_field.dart';
import '../../ui/page_button.dart';
import '../../ui/settings_list.dart';
import '../../view/routine_settings.dart';
import 'settings_screen.dart' show NoticeLine, RhythmPage;
import 'task_list.dart';

class RoutinePage extends StatelessWidget {
  const RoutinePage({
    super.key,
    required this.routine,
    required this.routines,
    this.removed,
    this.onRename,
    this.onOpen,
    this.onMove,
    this.onAdd,
    this.onUndo,
    this.onCommitment,
    this.onRemove,
    this.onBack,
    this.notice,
  });

  final SharedRoutine routine;

  /// All the settings, for the plans that use it.
  final Routines routines;

  /// A step just removed, offered back with Undo.
  final Removal? removed;
  final ValueChanged<String>? onRename;
  final ValueChanged<String>? onOpen;
  final void Function(int from, int to)? onMove;
  final VoidCallback? onAdd;
  final VoidCallback? onUndo;

  /// Open a plan that uses it.
  final ValueChanged<String>? onCommitment;
  final VoidCallback? onRemove;
  final VoidCallback? onBack;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final x = routine;
    final users = usersOf(routines, x.id);
    return RhythmPage(
      title: x.name,
      backLabel: 'MY RHYTHM',
      backSemantics: 'Back to My rhythm',
      onBack: onBack,
      children: [
        if (notice case final notice?) NoticeLine(notice),
        SettingsSection(
          rows: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: NameField(
                key: ValueKey('name:${x.id}'),
                name: x.name,
                label: 'Routine name',
                style: _name,
                onDone: onRename,
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 10, bottom: 2),
              child: Text('STEPS', style: RhythmType.kick),
            ),
            if (x.tasks.isNotEmpty)
              TaskList(
                ownerId: x.id,
                tasks: x.tasks,
                onOpen: onOpen,
                onMove: onMove,
              ),
            if (removed case final r?) UndoLine(name: r.name, onUndo: onUndo),
            AddLink(
              text: '+ Add a step',
              label: 'Add a step to ${x.name}',
              onTap: onAdd,
            ),
          ],
        ),
        SettingsSection(
          title: 'Used by',
          footnote: users.isEmpty
              ? 'Open a plan, such as the gym, and tap “+ Add a routine”.'
              : 'A change here reaches each of them, except what you changed '
                    'just there.',
          rows: [
            for (final c in users)
              SettingsLinkRow(
                label: c.name,
                hint: daysLabel(c.days),
                value: 'rings ${ringLabel(c).at}',
                onTap: onCommitment == null ? null : () => onCommitment!(c.id),
              ),
          ],
        ),
        RemoveButton(what: x.name, onRemove: onRemove),
        if (users.isNotEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Its steps stay in each plan that uses it.',
              style: mutedText,
            ),
          ),
      ],
    );
  }
}

const _name = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 20,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
);
