// A list of tasks on a My rhythm page: a commitment's get ready, or a shared routine's steps
// (ADR 0033). One plain list; shared steps in a commitment carry a small mark.

import 'package:flutter/widgets.dart';

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/press.dart';
import '../../ui/reorder_handle.dart';
import '../../view/routine_settings.dart';

/// The get-ready tasks in the order they're done; each drags by its handle to a new place.
class TaskList extends StatelessWidget {
  const TaskList({
    super.key,
    required this.ownerId,
    required this.tasks,
    this.routines,
    this.onOpen,
    this.onMove,
  });

  /// The commitment or routine they belong to.
  final String ownerId;
  final List<RoutineTask> tasks;

  /// In a commitment: where the shared steps come from, to mark them.
  final Routines? routines;

  /// Open a task's own sheet (task_sheet.dart).
  final ValueChanged<String>? onOpen;

  /// A task dragged from one place to another (positions before the move).
  final void Function(int from, int to)? onMove;

  @override
  Widget build(BuildContext context) {
    return ReorderableList(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tasks.length,
      onReorderItem: (from, to) => onMove?.call(from, to),
      proxyDecorator: liftedRow,
      itemBuilder: (context, i) {
        final t = tasks[i];
        return DecoratedBox(
          key: ValueKey('task-row:$ownerId:${t.id}'),
          decoration: BoxDecoration(
            border: i == 0
                ? null
                : const Border(top: BorderSide(color: RhythmColors.lineSoft)),
          ),
          child: _TaskRow(
            task: t,
            usual: routines == null ? null : usualName(routines!, t),
            index: i,
            count: tasks.length,
            onOpen: onOpen,
            onMove: onMove,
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
    required this.task,
    this.usual,
    required this.index,
    required this.count,
    this.onOpen,
    this.onMove,
  });

  final RoutineTask task;

  /// "Usually: Put on clothes"
  final String? usual;
  final int index;
  final int count;
  final ValueChanged<String>? onOpen;
  final void Function(int from, int to)? onMove;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final items = t.items.join(' · ');
    return Row(
      children: [
        Expanded(
          child: Press(
            onTap: onOpen == null ? null : () => onOpen!(t.id),
            label: [
              '${t.name}, about ${t.minutes} min',
              if (t.link != null) 'Shared step',
              ?usual,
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
                      if (t.link != null) const SharedMark(),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(t.name, style: _taskName),
                            if (usual case final usual?)
                              Text(usual, style: _usual),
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
          onUp: onMove == null || index == 0
              ? null
              : () => onMove!(index, index - 1),
          onDown: onMove == null || index == count - 1
              ? null
              : () => onMove!(index, index + 1),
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

const _usual = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  fontWeight: FontWeight.w500,
  color: RhythmColors.accentText,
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

/// Two short bars in the accent: this step is shared with other plans.
class SharedMark extends StatelessWidget {
  const SharedMark({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 3,
    children: [
      for (final width in [14.0, 9.0])
        Container(
          width: width,
          height: 4,
          decoration: BoxDecoration(
            color: RhythmColors.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

/// "+ Add a task", a quiet link under a list.
class AddLink extends StatelessWidget {
  const AddLink({
    super.key,
    required this.text,
    required this.label,
    this.onTap,
  });

  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: SizedBox(
      height: 44,
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Text(text, style: linkText),
      ),
    ),
  );
}

/// What was just removed, with Undo.
class UndoLine extends StatelessWidget {
  const UndoLine({super.key, required this.name, this.onUndo});

  final String name;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Removed “$name”.',
              style: mutedText,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Press(
          onTap: onUndo,
          label: 'Undo',
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Text('Undo', style: linkText),
          ),
        ),
      ],
    ),
  );
}

const mutedText = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: RhythmColors.inkMuted,
);

const linkText = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w700,
  color: RhythmColors.accentText,
);
