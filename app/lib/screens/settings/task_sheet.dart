// A get ready task's own sheet (ADR 0033, canvas "Ankr reusable routines", board 8): its name, about
// how long it takes, and the small things not to forget with it. Draws what it is given;
// SettingsPage makes each change (lib/view/routine_settings.dart) and saves it.

import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/name_field.dart';
import '../../ui/reorder_handle.dart';
import '../../ui/settings_list.dart';
import '../../ui/two_tap_delete.dart';
import '../../view/format.dart' show inLine;
import 'task_list.dart' show AddLink;

/// What the sheet asks of the page. Items go by their place in the list.
class TaskActions {
  const TaskActions({
    required this.rename,
    required this.step,
    required this.remove,
    required this.itemAdd,
    required this.itemRename,
    required this.itemRemove,
    required this.itemMove,
  });

  final ValueChanged<String> rename;
  final ValueChanged<int> step;
  final VoidCallback remove;
  final ValueChanged<String> itemAdd;
  final void Function(int index, String item) itemRename;
  final ValueChanged<int> itemRemove;
  final void Function(int from, int to) itemMove;
}

class TaskSheet extends StatelessWidget {
  const TaskSheet({
    super.key,
    this.sheetKey,
    required this.task,
    required this.actions,
    this.isNew = false,
    this.about,
    this.onUsual,
    this.onRoutine,
    this.leaveOutOf,
    this.fixed = false,
    this.onClosing,
    this.onClose,
  });

  /// Reaches the sheet, to close it from Android's back.
  final GlobalKey<DragSheetState>? sheetKey;
  final RoutineTask task;
  final TaskActions actions;

  /// Just added: the name is ready to type over.
  final bool isNew;

  /// What changing it touches, when it's shared ("Changes here are just for Gym.").
  final String? about;

  /// Goes back to the shared step's own words; null when it follows them.
  final VoidCallback? onUsual;

  /// Opens the routine it came from, to change it everywhere.
  final VoidCallback? onRoutine;

  /// The commitment a shared step would be left out of; null when removing it deletes it.
  final String? leaveOutOf;

  /// Always on the list, under this name (ADR 0054).
  final bool fixed;
  final VoidCallback? onClosing;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final a = actions;
    return DragSheet(
      key: sheetKey,
      label: t.name,
      color: RhythmColors.surface,
      fits: true,
      onClosing: onClosing,
      onClose: onClose,
      header: fixed
          ? Text(t.name, style: _title)
          : NameField(
              name: t.name,
              label: 'Task name',
              style: _title,
              autofocus: isNew,
              onDone: a.rename,
            ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (about case final about?) Text(about, style: _hint),
              if (onUsual != null || onRoutine != null)
                Wrap(
                  spacing: 24,
                  children: [
                    if (onRoutine != null)
                      AddLink(
                        text: 'Change it everywhere',
                        label: 'Change it everywhere',
                        onTap: onRoutine,
                      ),
                    if (onUsual != null)
                      AddLink(
                        text: 'Use the usual one',
                        label: 'Use the usual one',
                        onTap: onUsual,
                      ),
                  ],
                ),
              SettingsStepperRow(
                label: 'Takes about',
                value: '${t.minutes} min',
                atLeast: t.minutes <= taskMinutesRange.$1,
                atMost: t.minutes >= taskMinutesRange.$2,
                onLess: () => a.step(-1),
                onMore: () => a.step(1),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 16, bottom: 8),
                child: Text('DON’T FORGET', style: RhythmType.kick),
              ),
              if (t.items.isNotEmpty)
                ReorderableList(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: t.items.length,
                  onReorderItem: a.itemMove,
                  proxyDecorator: liftedRow,
                  itemBuilder: (context, i) => _ItemRow(
                    key: ValueKey('item:$i:${t.items[i]}'),
                    item: t.items[i],
                    index: i,
                    count: t.items.length,
                    actions: a,
                  ),
                ),
              if (t.items.length < maxTaskItems) _AddItem(onAdd: a.itemAdd),
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Too small for a time of their own. They don’t change when '
                  'the alarm rings.',
                  style: _hint,
                ),
              ),
              const SizedBox(height: 8),
              if (fixed)
                const SizedBox.shrink()
              else if (leaveOutOf case final plan?)
                TwoTapDelete(
                  label: 'Leave out of ${inLine(plan)}',
                  again: 'Tap again to leave out',
                  onDelete: a.remove,
                )
              else
                TwoTapDelete(label: 'Delete this task', onDelete: a.remove),
            ],
          ),
        ),
      ],
    );
  }
}

/// A small thing: its handle and its name, which opens to edit it, with Delete beside it while open.
class _ItemRow extends StatefulWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.index,
    required this.count,
    required this.actions,
  });

  final String item;
  final int index;
  final int count;
  final TaskActions actions;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  bool _editing = false;

  void _delete() {
    final _ItemRow(:actions, :index) = widget;
    // A name still being typed is saved as its field loses focus, and the item goes after that.
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => actions.itemRemove(index))
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final _ItemRow(:item, :index, :count, :actions) = widget;
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.lineSoft)),
      ),
      child: Row(
        children: [
          NoSheetDrag(
            child: ReorderHandle(
              index: index,
              what: item,
              onUp: index == 0
                  ? null
                  : () => actions.itemMove(index, index - 1),
              onDown: index == count - 1
                  ? null
                  : () => actions.itemMove(index, index + 1),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (editing) => setState(() => _editing = editing),
              child: NameField(
                name: item,
                label: 'Don’t forget',
                style: _item,
                onDone: (name) => actions.itemRename(index, name),
              ),
            ),
          ),
          if (_editing) ...[
            const SizedBox(width: 12),
            TwoTapDelete(
              label: 'Delete $item',
              text: 'Delete',
              again: 'Tap again',
              onDelete: _delete,
            ),
          ],
        ],
      ),
    );
  }
}

/// The empty line at the end of the list: what's typed is added with the keyboard's Done, which
/// keeps the keyboard up for the next one, or when focus leaves.
class _AddItem extends StatefulWidget {
  const _AddItem({required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<_AddItem> createState() => _AddItemState();
}

class _AddItemState extends State<_AddItem> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _add();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final item = _text.text.trim();
    _text.clear();
    if (item.isNotEmpty) widget.onAdd(item);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 10),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: RhythmColors.lineSoft)),
    ),
    child: Semantics(
      label: 'Add something not to forget',
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: RhythmColors.ground,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: _text,
            focusNode: _focus,
            maxLength: nameLength,
            style: _item,
            cursorColor: RhythmColors.accentText,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            // Keeps focus: the default would drop it after Done.
            onEditingComplete: _add,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              counterText: '',
              hintText: 'Add something small',
              hintStyle: _item.copyWith(color: RhythmColors.inkMuted),
            ),
          ),
        ),
      ),
    ),
  );
}

const _title = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 28,
  height: 1.15,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.28,
  color: RhythmColors.ink,
);

const _item = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 17,
  fontWeight: FontWeight.w600,
  color: RhythmColors.ink,
);

const _hint = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  height: 1.4,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
);
