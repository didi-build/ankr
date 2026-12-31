// "+ Add a routine" on a commitment's page (ADR 0033): turn a shared routine on or off for this
// plan, or make a new one out of tasks it already has. Draws what it is given; SettingsPage makes
// each change and saves it.

import 'package:flutter/widgets.dart';

import '../../core/routines.dart';
import '../../theme/rhythm.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/name_field.dart';
import '../../ui/press.dart';
import '../../view/routine_settings.dart';
import 'task_list.dart';

class RoutineSheet extends StatefulWidget {
  const RoutineSheet({
    super.key,
    this.sheetKey,
    required this.commitment,
    required this.shared,
    required this.onToggle,
    required this.onMake,
    this.onClosing,
    this.onClose,
  });

  /// Reaches the sheet, to close it from Android's back.
  final GlobalKey<DragSheetState>? sheetKey;
  final Commitment commitment;
  final List<SharedRoutine> shared;

  /// Use a routine here, or stop using it.
  final ValueChanged<String> onToggle;

  /// Make a routine out of the picked tasks (their ids).
  final void Function(Set<String> taskIds, String name) onMake;
  final VoidCallback? onClosing;
  final VoidCallback? onClose;

  @override
  State<RoutineSheet> createState() => _RoutineSheetState();
}

class _RoutineSheetState extends State<RoutineSheet> {
  /// A name to start from: "Getting ready", unless there is one.
  String get _firstName => widget.shared.any((x) => x.name == 'Getting ready')
      ? 'New routine'
      : 'Getting ready';

  final _picked = <String>{};
  late String _name = _firstName;

  void _make() {
    // A name still being typed is taken as its field loses focus, which happens after this tap.
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onMake({..._picked}, _name);
      setState(() {
        _picked.clear();
        _name = _firstName;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.commitment;
    final own = [
      for (final t in withoutPrep(c.tasks))
        if (t.link == null) t,
    ];
    final canMake = own.isNotEmpty && widget.shared.length < maxShared;
    return DragSheet(
      key: widget.sheetKey,
      label: 'Add a routine',
      color: RhythmColors.surface,
      fits: true,
      onClosing: widget.onClosing,
      onClose: widget.onClose,
      header: const Text('Add a routine', style: _title),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final x in widget.shared)
                _PickRow(
                  name: x.name,
                  detail: stepsLabel(x),
                  on: usesRoutine(c, x.id),
                  onTap: () => widget.onToggle(x.id),
                ),
              if (canMake) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 18, bottom: 4),
                  child: Text(
                    'MAKE ONE FROM THIS LIST',
                    style: RhythmType.kick,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Pick the tasks other plans need too. They stay here, and '
                    'you can add them anywhere in one tap.',
                    style: _hint,
                  ),
                ),
                for (final t in own)
                  _PickRow(
                    name: t.name,
                    detail: '~${t.minutes} min',
                    on: _picked.contains(t.id),
                    onTap: () => setState(
                      () => _picked.contains(t.id)
                          ? _picked.remove(t.id)
                          : _picked.add(t.id),
                    ),
                  ),
                if (_picked.isNotEmpty) ...[
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: RhythmColors.ground,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: NameField(
                      name: _name,
                      label: 'Routine name',
                      style: _rowName,
                      onDone: (name) => setState(() => _name = name),
                    ),
                  ),
                  Press(
                    onTap: _make,
                    label: 'Make this routine',
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: RhythmColors.accentText,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text('Make this routine', style: _button),
                    ),
                  ),
                ],
              ],
              if (widget.shared.isEmpty && !canMake)
                const Text(
                  'No routines yet. Make one under Routines in My rhythm.',
                  style: _hint,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A row to tap on or off, with a round mark that fills.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.name,
    required this.detail,
    required this.on,
    required this.onTap,
  });

  final String name;
  final String detail;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: Press(
      onTap: onTap,
      label: '$name, $detail',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: RhythmColors.lineSoft)),
          ),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? RhythmColors.accentText : null,
                  border: Border.all(
                    color: on ? RhythmColors.accentText : RhythmColors.rail,
                    width: 2,
                  ),
                ),
              ),
              Expanded(child: Text(name, style: _rowName)),
              Text(detail, style: mutedText),
            ],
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

const _rowName = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 16,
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

const _button = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 16,
  fontWeight: FontWeight.w800,
  color: RhythmColors.surface,
);
