// A commitment in My rhythm (ADR 0031, board "Settings"; on a page of its own since ADR 0032): its
// days, time and get ready tasks; its ring time works itself out and shows live. Draws what it is given; SettingsPage
// makes each change (lib/view/routine_settings.dart) and saves it.

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/chip.dart';
import '../../ui/press.dart';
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
    required this.taskStep,
    required this.taskRename,
    required this.taskRemove,
    required this.taskAdd,
    required this.taskMove,
    this.itemAdd,
    this.itemRename,
    this.itemRemove,
    required this.test,
    required this.undo,
  });

  final void Function(String id, int day) day;

  /// Open the time picker for a commitment's start or end.
  final ValueChanged<String> start;
  final ValueChanged<String> end;
  final void Function(String id, String name) rename;
  final void Function(String id, int delta) buffer;
  final void Function(String id, String taskId, int delta) taskStep;
  final void Function(String id, String taskId, String name) taskRename;
  final void Function(String id, String taskId) taskRemove;
  final ValueChanged<String> taskAdd;

  /// A task dragged by its handle from one place to another (positions before the move).
  final void Function(String id, int from, int to) taskMove;

  /// A task's small items ("Grab a protein bar"): added, renamed, taken off by position.
  final void Function(String id, String taskId, String item)? itemAdd;
  final void Function(String id, String taskId, int index, String item)?
  itemRename;
  final void Function(String id, String taskId, int index)? itemRemove;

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
                child: _NameField(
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
      proxyDecorator: (child, index, animation) => DecoratedBox(
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              offset: Offset(0, 4),
              blurRadius: 12,
            ),
          ],
        ),
        child: child,
      ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _main(a, t),
        for (var i = 0; i < t.items.length; i++)
          _ItemRow(
            key: ValueKey('item:$commitmentId:${t.id}:$i:${t.items[i]}'),
            item: t.items[i],
            onRename: a?.itemRename == null
                ? null
                : (name) => a!.itemRename!(commitmentId, t.id, i, name),
            onRemove: a?.itemRemove == null
                ? null
                : () => a!.itemRemove!(commitmentId, t.id, i),
          ),
        if (t.items.length < maxTaskItems)
          _AddItem(
            key: ValueKey('add-item:$commitmentId:${t.id}'),
            task: t.name,
            onAdd: a?.itemAdd == null
                ? null
                : (item) => a!.itemAdd!(commitmentId, t.id, item),
          ),
      ],
    );
  }

  Widget _main(RoutineActions? a, RoutineTask t) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-8, 0),
            child: Press(
              onTap: a == null ? null : () => a.taskRemove(commitmentId, t.id),
              label: 'Remove ${t.name}',
              child: const SizedBox(
                width: 36,
                height: 44,
                child: Center(
                  child: Text(
                    '×',
                    style: TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      color: RhythmColors.inkMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _NameField(
              key: ValueKey('task:$commitmentId:${t.id}'),
              name: t.name,
              label: 'Task name',
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: RhythmColors.ink,
              ),
              onDone: a == null
                  ? null
                  : (name) => a.taskRename(commitmentId, t.id, name),
            ),
          ),
          _MiniStepper(
            value: '~${t.minutes} min',
            what: t.name,
            atLeast: t.minutes <= 1,
            atMost: t.minutes >= 120,
            onLess: a == null ? null : () => a.taskStep(commitmentId, t.id, -1),
            onMore: a == null ? null : () => a.taskStep(commitmentId, t.id, 1),
          ),
          _Handle(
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
      ),
    );
  }
}

/// A small item under its task: "·", its name to edit, and × to take it off.
class _ItemRow extends StatelessWidget {
  const _ItemRow({super.key, required this.item, this.onRename, this.onRemove});

  final String item;
  final ValueChanged<String>? onRename;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      children: [
        const SizedBox(
          width: 30,
          child: Text('·', textAlign: TextAlign.right, style: _muted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _NameField(
            name: item,
            label: 'Reminder',
            style: _item,
            onDone: onRename,
          ),
        ),
        Press(
          onTap: onRemove,
          label: 'Remove $item',
          child: const SizedBox(
            width: 36,
            height: 36,
            child: Center(child: Text('×', style: _muted)),
          ),
        ),
      ],
    ),
  );
}

/// "+ Add a reminder" under a task; a tap turns it into an empty field, and what's typed is
/// added when done (nothing if left empty).
class _AddItem extends StatefulWidget {
  const _AddItem({super.key, required this.task, this.onAdd});

  final String task;
  final ValueChanged<String>? onAdd;

  @override
  State<_AddItem> createState() => _AddItemState();
}

class _AddItemState extends State<_AddItem> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _done();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _done() {
    final item = _text.text.trim();
    _text.clear();
    setState(() => _typing = false);
    if (item.isNotEmpty) widget.onAdd?.call(item);
  }

  @override
  Widget build(BuildContext context) {
    if (!_typing) {
      return Press(
        onTap: widget.onAdd == null
            ? null
            : () {
                setState(() => _typing = true);
                _focus.requestFocus();
              },
        label: 'Add a reminder to ${widget.task}',
        child: const SizedBox(
          height: 28,
          child: Padding(
            padding: EdgeInsets.only(left: 36),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text('+ Reminder', style: _small),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          const SizedBox(
            width: 30,
            child: Text('·', textAlign: TextAlign.right, style: _muted),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              label: 'New reminder for ${widget.task}',
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  maxLength: nameLength,
                  style: _item,
                  cursorColor: RhythmColors.accentText,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _focus.unfocus(),
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    counterText: '',
                    hintText: 'Grab a protein bar',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _item = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  color: RhythmColors.ink,
);

const _small = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 12.5,
  fontWeight: FontWeight.w600,
  color: RhythmColors.inkMuted,
);

/// Three lines to drag a task by; with TalkBack, "Move up" and "Move down".
class _Handle extends StatelessWidget {
  const _Handle({
    required this.index,
    required this.what,
    this.onUp,
    this.onDown,
  });

  final int index;
  final String what;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Reorder $what',
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Move up'): ?onUp,
        const CustomSemanticsAction(label: 'Move down'): ?onDown,
      },
      child: ReorderableDragStartListener(
        index: index,
        child: const SizedBox(
          width: 36,
          height: 44,
          child: Center(
            child: SizedBox(
              width: 16,
              height: 12,
              child: CustomPaint(painter: _HandlePainter()),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = RhythmColors.inkMuted
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final y in [1.0, size.height / 2, size.height - 1]) {
      canvas.drawLine(Offset(1, y), Offset(size.width - 1, y), pen);
    }
  }

  @override
  bool shouldRepaint(_HandlePainter oldDelegate) => false;
}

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

/// The − value + of a task row, smaller than a settings stepper so the name has room.
class _MiniStepper extends StatelessWidget {
  const _MiniStepper({
    required this.value,
    required this.what,
    this.atLeast = false,
    this.atMost = false,
    this.onLess,
    this.onMore,
  });

  final String value;
  final String what;
  final bool atLeast;
  final bool atMost;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  Widget _button(String sign, String label, VoidCallback? onTap) => Semantics(
    enabled: onTap != null,
    child: Press(
      onTap: onTap,
      label: label,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: RhythmColors.ground,
          shape: BoxShape.circle,
        ),
        child: Text(
          sign,
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: onTap == null ? RhythmColors.rail : RhythmColors.ink,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _button('−', 'Less: $what', atLeast ? null : onLess),
      SizedBox(
        width: 64,
        child: Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: RhythmColors.ink,
            fontFeatures: RhythmType.tabular,
          ),
        ),
      ),
      _button('+', 'More: $what', atMost ? null : onMore),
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

/// A name edited in place: it saves when the keyboard's Done is pressed or focus leaves. An empty
/// name goes back to what it was.
class _NameField extends StatefulWidget {
  const _NameField({
    super.key,
    required this.name,
    required this.label,
    required this.style,
    this.onDone,
  });

  final String name;
  final String label;
  final TextStyle style;
  final ValueChanged<String>? onDone;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _text = TextEditingController(text: widget.name);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _done();
    });
  }

  @override
  void didUpdateWidget(_NameField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.name != _text.text) _text.text = widget.name;
  }

  void _done() {
    final name = _text.text.trim();
    if (name.isEmpty || name == widget.name) {
      _text.text = widget.name;
      return;
    }
    widget.onDone?.call(name);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        enabled: widget.onDone != null,
        maxLength: nameLength,
        style: widget.style,
        cursorColor: RhythmColors.accentText,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _focus.unfocus(),
        decoration: const InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    ),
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
