// The sheet behind every Edit (ADR 0040), always built the same: what it is, what can change, one
// button, and Delete at the foot. A log has its note and Save; a commitment or a wake-up has nothing
// to change yet, so it says what Delete leaves alone. Each is a route of its own, so Android's back closes the sheet and
// not the page under it. They answer what was chosen, once the sheet is away.

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../theme/rhythm.dart';
import '../view/format.dart' show inLine;
import 'drag_sheet.dart';
import 'rhythm_button.dart';
import 'two_tap_delete.dart';

/// What was chosen on a log's sheet.
sealed class LogEdit {
  const LogEdit();
}

final class SaveNote extends LogEdit {
  const SaveNote(this.note);

  final String note;
}

final class DeleteLog extends LogEdit {
  const DeleteLog();
}

/// The longest note the server takes (NOTE_MAX_LENGTH in src/worker/validate.ts).
const noteMaxLength = 1000;

/// Edits a log: [name] "Lunch", [when] "Today · 12:10". Null when closed without a choice.
Future<LogEdit?> showLogSheet(
  BuildContext context, {
  required String name,
  required String when,
  required String note,
}) => showEditSheet<LogEdit>(
  context,
  (choose) => _LogSheet(name: name, when: when, note: note, choose: choose),
);

/// Edits what happened with an alarm on one day: [title] "Up at 7:52", [when] "Today · arrived
/// 8:28", and [name] "Wake-up" for Delete. True to delete it.
Future<bool> showRunSheet(
  BuildContext context, {
  required String title,
  required String when,
  required String name,
}) async =>
    await showEditSheet<bool>(
      context,
      (choose) => EditSheet<bool>(
        title: title,
        sub: when,
        choose: choose,
        builder: (close) => [
          const Text(
            'Deleting only changes this day. Your plan and alarms stay set.',
            style: TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: RhythmColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          RhythmButton(
            label: 'Done',
            variant: RhythmButtonVariant.accent,
            size: RhythmButtonSize.xl,
            full: true,
            onPressed: () => close(false),
          ),
          const SizedBox(height: 6),
          TwoTapDelete(
            label: 'Delete ${inLine(name)}',
            onDelete: () => close(true),
          ),
        ],
      ),
    ) ??
    false;

/// Opens a sheet over the whole app. The sheet moves and dims the page itself.
Future<T?> showEditSheet<T>(
  BuildContext context,
  Widget Function(ValueChanged<T?> choose) sheet,
) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push(
    PageRouteBuilder<T>(
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => sheet(navigator.pop),
    ),
  );
}

/// The shared frame: a title, a line under it, and what [builder] puts there. Choosing slides the
/// sheet away first.
class EditSheet<T> extends StatefulWidget {
  const EditSheet({
    super.key,
    required this.title,
    this.sub,
    required this.choose,
    required this.builder,
  });

  final String title;
  final String? sub;
  final ValueChanged<T?> choose;
  final List<Widget> Function(ValueChanged<T> close) builder;

  @override
  State<EditSheet<T>> createState() => _EditSheetState<T>();
}

class _EditSheetState<T> extends State<EditSheet<T>> {
  final _sheet = GlobalKey<DragSheetState>();
  T? _choice;

  void _close([T? choice]) {
    _choice ??= choice;
    _sheet.currentState?.close();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: DragSheet(
      key: _sheet,
      label: widget.title,
      color: RhythmColors.surface,
      fits: true,
      onClose: () => widget.choose(_choice),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              fontFamily: RhythmType.family,
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: 28 * -0.01,
              color: RhythmColors.ink,
              fontFeatures: RhythmType.tabular,
            ),
          ),
          if (widget.sub case final sub?)
            Text(
              sub,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 14,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: RhythmColors.inkMuted,
                fontFeatures: RhythmType.tabular,
              ),
            ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.builder(_close),
          ),
        ),
      ],
    ),
  );
}

class _LogSheet extends StatefulWidget {
  const _LogSheet({
    required this.name,
    required this.when,
    required this.note,
    required this.choose,
  });

  final String name;
  final String when;
  final String note;
  final ValueChanged<LogEdit?> choose;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditSheet<LogEdit>(
    title: widget.name,
    sub: widget.when,
    choose: widget.choose,
    builder: (close) => [
      const ExcludeSemantics(
        child: Text(
          'Note',
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: RhythmColors.ink,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: RhythmColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: RhythmColors.accent, width: 2),
        ),
        child: Semantics(
          label: 'Note',
          child: Material(
            type: MaterialType.transparency,
            child: TextField(
              controller: _note,
              minLines: 3,
              maxLines: 6,
              maxLength: noteMaxLength,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: RhythmColors.accentText,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 16,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: RhythmColors.ink,
              ),
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                counterText: '',
                hintText: 'What was it? Optional',
                hintStyle: TextStyle(color: RhythmColors.inkMuted),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      RhythmButton(
        label: 'Save',
        variant: RhythmButtonVariant.accent,
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: () => close(SaveNote(_note.text)),
      ),
      const SizedBox(height: 6),
      TwoTapDelete(
        label: 'Delete ${inLine(widget.name)}',
        onDelete: () => close(const DeleteLog()),
      ),
    ],
  );
}
