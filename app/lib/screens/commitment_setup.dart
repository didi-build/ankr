// The page behind "Be somewhere on time" (ADR 0043): what it is, the day, when to be there, and the
// plan worked backwards to the alarm, which the button at the foot always says. Opened from the +
// button, Today and My rhythm, over the whole app, and it saves by itself; My rhythm hands over how
// it saves, so its own list stays in step. The rules are lib/view/commitment_setup.dart.

import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show
        InputBorder,
        InputDecoration,
        Material,
        TextField,
        TimeOfDay,
        showDatePicker,
        showTimePicker;
import 'package:uuid/uuid.dart';

import '../app_services.dart';
import '../core/local_time.dart';
import '../core/routines.dart';
import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../ui/press.dart';
import '../ui/rhythm_button.dart';
import '../ui/routine_timeline.dart' show CommitmentFlag;
import '../ui/segmented.dart';
import '../ui/settings_list.dart';
import '../ui/two_tap_delete.dart';
import '../view/commitment_setup.dart';
import '../view/format.dart';
import '../view/routine_settings.dart' show removeCommitment, stepsLabel;
import 'any_time.dart' show routinesNow;

/// Saves the routines; [before] is what Undo puts back, said as [text].
typedef SaveRoutines = void Function(
  Routines next, {
  required Routines before,
  required String text,
});

const setupFull =
    'That’s $maxCommitments already. Delete one in My rhythm first.';

/// Opens the page for a new one on [day], or to change [edit]. [backLabel] is where back leads
/// ("TODAY"). True once saved or deleted.
Future<bool> openCommitmentSetup(
  BuildContext context,
  AppServices services, {
  Commitment? edit,
  String? day,
  bool weekly = false,
  required String backLabel,
  SaveRoutines? save,
}) async {
  final routines = routinesNow(services);
  if (routines == null) return false;
  final now = _now(services);
  if (edit == null &&
      withoutPast(routines, now.day).commitments.length >= maxCommitments) {
    services.edits.tell(setupFull);
    return false;
  }
  final draft = edit != null
      ? SetupDraft.of(edit)
      : SetupDraft.fresh(
          routines,
          id: const Uuid().v4(),
          // Before the day has turned, tomorrow is what the morning brings.
          day: day ?? addDays(now.day, now.minutes < 5 * 60 ? 0 : 1),
          now: now,
          weekly: weekly,
        );
  final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final duration = still ? Duration.zero : const Duration(milliseconds: 280);
  return await Navigator.of(context, rootNavigator: true).push<bool>(
        PageRouteBuilder<bool>(
          transitionDuration: duration,
          reverseTransitionDuration: duration,
          pageBuilder: (_, _, _) => CommitmentSetupPage(
            services: services,
            draft: draft,
            backLabel: backLabel,
            save: save ?? _saver(services),
          ),
          transitionsBuilder: (_, animation, _, child) => SlideTransition(
            position: Tween(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).chain(CurveTween(curve: RhythmCurves.easeOut)).animate(animation),
            child: child,
          ),
        ),
      ) ??
      false;
}

DayAndMinute _now(AppServices services) {
  final here = localParts(services.clock.now(), services.zone.value);
  return (
    day: toDayKey(here.year, here.month, here.day),
    minutes: here.hour * 60 + here.minute,
  );
}

SaveRoutines _saver(AppServices services) =>
    (next, {required before, required text}) {
      services.outbox.saveRoutines(next).ignore();
      services.edits
          .offerUndo(text, () => services.outbox.saveRoutines(before).ignore())
          .ignore();
    };

class CommitmentSetupPage extends StatefulWidget {
  const CommitmentSetupPage({
    super.key,
    required this.services,
    required this.draft,
    required this.backLabel,
    required this.save,
  });

  final AppServices services;
  final SetupDraft draft;
  final String backLabel;
  final SaveRoutines save;

  @override
  State<CommitmentSetupPage> createState() => _CommitmentSetupPageState();
}

class _CommitmentSetupPageState extends State<CommitmentSetupPage> {
  static const _once = 'Just once';
  static const _weekly = 'Every week';

  late SetupDraft _draft = widget.draft;
  late final _name = TextEditingController(text: _draft.name);
  final _step = TextEditingController();
  bool _adding = false;

  /// The step whose minutes show.
  String? _openStep;

  DayAndMinute get _time => _now(widget.services);
  Routines get _routines => routinesNow(widget.services)!;

  @override
  void dispose() {
    _name.dispose();
    _step.dispose();
    super.dispose();
  }

  /// Shows [next]; null (a tap past a limit) changes nothing.
  void _set(SetupDraft? next) {
    if (next != null) setState(() => _draft = next);
  }

  void _back() => Navigator.of(context).pop(false);

  void _save() {
    final now = _time;
    final before = _routines;
    final next = _draft.saveIn(before, now);
    if (next == null) {
      widget.services.edits.tell(setupFull);
      return;
    }
    widget.save(next, before: before, text: _draft.saved(now.day));
    Navigator.of(context).pop(true);
  }

  void _delete() {
    final before = _routines;
    widget.save(
      removeCommitment(before, _draft.id),
      before: before,
      text: '${widget.draft.name} deleted',
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _pickDate() async {
    final today = _time.day;
    DateTime at(String day) {
      final d = parseDayKey(day);
      return DateTime(d.year, d.month, d.day);
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: at(_draft.day.compareTo(today) < 0 ? today : _draft.day),
      firstDate: at(today),
      lastDate: at(addDays(today, 730)),
    );
    if (picked == null || !mounted) return;
    _set(_draft.on(toDayKey(picked.year, picked.month, picked.day), _time));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _draft.startMinutes ~/ 60,
        minute: _draft.startMinutes % 60,
      ),
    );
    if (picked == null || !mounted) return;
    _set(_draft.at(picked.hour * 60 + picked.minute, _time));
  }

  void _addStep() {
    final name = _step.text;
    _set(_draft.addStep(const Uuid().v4(), name, _time));
    setState(() => _adding = false);
    _step.clear();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final also = AlsoThatDay(_draft, _routines, _time);
    return Material(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, insets.top + 16, 16, 20),
              children: [
                _backLink(),
                _nameField(),
                _card([_dayPicker(), _startPicker()]),
                _card([const _Kick('BEFORE THAT'), _plan()]),
                if (!also.isEmpty)
                  _card([
                    _Kick('ALSO ON ${weekdayName(_draft.day).toUpperCase()}'),
                    ..._also(also),
                  ]),
                if (!_draft.isNew)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TwoTapDelete(
                      label: 'Delete ${widget.draft.name}',
                      text: 'Delete',
                      onDelete: _delete,
                    ),
                  ),
              ],
            ),
          ),
          _foot(insets.bottom),
        ],
      ),
    );
  }

  Widget _backLink() => Align(
    alignment: Alignment.centerLeft,
    child: Press(
      onTap: _back,
      label: 'Back',
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 8),
            const RhythmIcon(
              RhythmIcons.back,
              size: 18,
              color: RhythmColors.inkMuted,
            ),
            const SizedBox(width: 4),
            Text(widget.backLabel, style: RhythmType.kick),
            const SizedBox(width: 8),
          ],
        ),
      ),
    ),
  );

  Widget _nameField() => Container(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: RhythmColors.rail, width: 2)),
    ),
    child: Semantics(
      label: 'What is it?',
      child: TextField(
        controller: _name,
        maxLength: nameLength,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        cursorColor: RhythmColors.accentText,
        onChanged: (text) => _set(_draft.named(text)),
        style: _big,
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          counterText: '',
          hintText: 'What is it?',
          hintStyle: _big.copyWith(color: RhythmColors.inkMuted),
        ),
      ),
    ),
  );

  Widget _card(List<Widget> children) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _dayPicker() {
    final now = _time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented(
          options: (_once, _weekly),
          value: _draft.weekly ? _weekly : _once,
          onChanged: (side) =>
              _set(_draft.every(week: side == _weekly, now: now)),
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 4,
          children: [
            for (var i = 0; i < 7; i++)
              if (addDays(now.day, i) case final day)
                Expanded(
                  child: _DayChip(
                    day: day,
                    weekly: _draft.weekly,
                    on: day == _draft.day,
                    onTap: () => _set(_draft.on(day, now)),
                  ),
                ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(_draft.dayLine(now.day), style: _label),
                ),
              ),
              if (!_draft.weekly)
                Press(
                  onTap: _pickDate,
                  label: 'Another date',
                  child: const SizedBox(
                    height: 44,
                    child: Center(child: Text('Another date', style: _link)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _startPicker() {
    final now = _time;
    final (:time, :period) = minuteAsClock(_draft.startMinutes);
    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.line)),
      ),
      child: Column(
        children: [
          const Text('Be there at', style: _small),
          Row(
            children: [
              StepButton(
                sign: '−',
                label: 'Earlier',
                onTap: _draft.startMinutes <= _draft.earliest(now)
                    ? null
                    : () => _set(_draft.startBy(-1, now)),
              ),
              Expanded(
                child: Press(
                  onTap: _pickTime,
                  label: 'Be there at $time $period. Pick another time',
                  child: ExcludeSemantics(
                    child: Text.rich(
                      TextSpan(
                        text: time,
                        children: [
                          TextSpan(
                            text: ' $period',
                            style: const TextStyle(
                              fontSize: 20,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: _big.copyWith(
                        fontSize: 52,
                        letterSpacing: 52 * -0.03,
                      ),
                    ),
                  ),
                ),
              ),
              StepButton(
                sign: '+',
                label: 'Later',
                onTap: _draft.startMinutes >= latestStart
                    ? null
                    : () => _set(_draft.startBy(1, now)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The plan, first thing first: the alarm and the steps, head out, there, and the start.
  Widget _plan() {
    final now = _time;
    String clock(int minutes) => minuteAsClock(minutes).time;
    final name = _draft.name.trim();
    return Stack(
      children: [
        // The rail behind the dots, from the first to the flag.
        const Positioned(
          left: _PlanRow.timeWidth + 15,
          top: 22,
          bottom: 30,
          width: 2,
          child: ColoredBox(color: RhythmColors.accentSoft),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PlanRow(
              time: clock(_draft.ringAt),
              dot: const _PlanDot(filled: true),
              child: _getReady(now),
            ),
            _PlanRow(
              time: clock(_draft.leaveAt),
              dot: const _PlanDot(),
              child: _Stepped(
                title: 'Head out',
                line: 'Trip there',
                value: _draft.tripMinutes == 0
                    ? 'none'
                    : '${_draft.tripMinutes} min',
                onLess: _draft.tripMinutes <= tripMinutesRange.$1
                    ? null
                    : () => _set(_draft.tripBy(-5, now)),
                onMore: _draft.tripMinutes >= tripMinutesRange.$2
                    ? null
                    : () => _set(_draft.tripBy(5, now)),
              ),
            ),
            _PlanRow(
              time: clock(_draft.startMinutes - _draft.bufferMinutes),
              dot: const _PlanDot(),
              child: _Stepped(
                title: 'You’re there',
                line: 'Minutes early',
                value: '${_draft.bufferMinutes} min',
                onLess: _draft.bufferMinutes <= bufferMinutesRange.$1
                    ? null
                    : () => _set(_draft.earlyBy(-5, now)),
                onMore: _draft.bufferMinutes >= bufferMinutesRange.$2
                    ? null
                    : () => _set(_draft.earlyBy(5, now)),
              ),
            ),
            _PlanRow(
              time: clock(_draft.startMinutes),
              dot: const CommitmentFlag(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Be there' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _strong,
                  ),
                  const Text('Starts', style: _small),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _getReady(DayAndMinute now) {
    final routine = _routines.shared
        .where((x) => x.id == starterId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _draft.tasks.isEmpty
              ? 'Alarm: time to go'
              : 'Alarm: start getting ready',
          style: _strong,
        ),
        if (routine != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(routine.name, style: _label),
                      Text(stepsLabel(routine), style: _small),
                    ],
                  ),
                ),
                RhythmToggle(
                  label: routine.name,
                  on: _draft.ready,
                  onToggle: () =>
                      _set(_draft.withReady(_routines, !_draft.ready, now)),
                ),
              ],
            ),
          ),
        for (final t in _draft.ownSteps) _ownStep(t, now),
        if (_adding)
          _stepField()
        else if (_draft.tasks.length < maxTasks)
          Press(
            onTap: () => setState(() => _adding = true),
            label: 'Add a step',
            child: const SizedBox(
              height: 44,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('+ Add a step', style: _link),
              ),
            ),
          ),
      ],
    );
  }

  Widget _ownStep(RoutineTask t, DayAndMinute now) {
    final open = _openStep == t.id;
    return Container(
      key: ValueKey('step:${t.id}'),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.lineSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Press(
            onTap: () => setState(() => _openStep = open ? null : t.id),
            label: '${t.name}, ${t.minutes} min. ${open ? 'Close' : 'Change'}',
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Expanded(child: Text(t.name, style: _label)),
                    const SizedBox(width: 8),
                    Text('~${t.minutes} min', style: _small),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Row(
              children: [
                StepperControl(
                  label: t.name,
                  value: '${t.minutes} min',
                  onLess: t.minutes <= 5
                      ? null
                      : () => _set(_draft.stepBy(t.id, -5, now)),
                  onMore: () => _set(_draft.stepBy(t.id, 5, now)),
                ),
                Expanded(
                  child: TwoTapDelete(
                    label: 'Delete ${inLine(t.name)}',
                    text: 'Delete',
                    onDelete: () {
                      final before = _draft;
                      _set(_draft.withoutStep(t.id));
                      widget.services.edits.offerUndo('${t.name} deleted', () {
                        if (mounted) _set(before);
                      }).ignore();
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepField() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RhythmColors.accent, width: 2),
          ),
          child: Semantics(
            label: 'New step',
            child: TextField(
              controller: _step,
              autofocus: true,
              maxLength: nameLength,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: RhythmColors.accentText,
              onSubmitted: (_) => _addStep(),
              style: _label,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                counterText: '',
                hintText: 'A shower, pack a bag…',
                hintStyle: _label.copyWith(color: RhythmColors.inkMuted),
              ),
            ),
          ),
        ),
        Press(
          onTap: _addStep,
          label: 'Add it',
          child: const SizedBox(
            height: 44,
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Text('Add it', style: _link),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _also(AlsoThatDay also) => [
    for (final (i, g) in also.commitments.indexed)
      _AlsoPart(
        first: i == 0,
        title: g.title,
        text: g.text,
        keep: g.keep,
        change: g.drop,
        changed: g.off,
        onChanged: (off) => _set(_draft.skipping(g.commitment.id, off)),
      ),
    if (also.wake case final wake?)
      _AlsoPart(
        first: also.commitments.isEmpty,
        title: wake.title,
        text: wake.text,
        keep: wake.keep,
        change: wake.change,
        changed: _draft.wakeEarlier,
        onChanged: (on) => _set(_draft.wakingEarlier(on)),
      ),
  ];

  Widget _foot(double inset) {
    final now = _time;
    final ring = _draft.ringLine(now);
    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + inset),
      decoration: const BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F042F2B),
            offset: Offset(0, -6),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    ring.when,
                    style: _label.copyWith(color: RhythmColors.accentSoftText),
                  ),
                ),
                Text(
                  ring.time,
                  style: _big.copyWith(
                    fontSize: 26,
                    color: RhythmColors.accentSoftText,
                  ),
                ),
              ],
            ),
          ),
          if (_routines.paused)
            const Text(
              'All alerts are paused, so it won’t ring until you turn them '
              'back on in My rhythm.',
              style: _small,
            ),
          const SizedBox(height: 10),
          RhythmButton(
            label: _draft.action(now.day),
            variant: RhythmButtonVariant.accent,
            size: RhythmButtonSize.xl,
            full: true,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _Kick extends StatelessWidget {
  const _Kick(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: RhythmType.kick),
  );
}

/// "Fr" over "25"; only the weekday when it is every week.
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.weekly,
    required this.on,
    required this.onTap,
  });

  final String day;
  final bool weekly;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? RhythmColors.surface : RhythmColors.ink;
    return Semantics(
      selected: on,
      child: Press(
        onTap: onTap,
        label: weekly ? weekdayName(day) : dayLabel(day),
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: on ? RhythmColors.accentText : RhythmColors.ground,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  weekdayName(day).substring(0, 2),
                  style: _small.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                if (!weekly)
                  Text(
                    '${parseDayKey(day).day}',
                    style: _strong.copyWith(color: color),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A time, its dot on the rail, and what happens then.
class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.time, required this.dot, required this.child});

  static const timeWidth = 48.0;

  final String time;
  final Widget dot;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: timeWidth,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              time,
              textAlign: TextAlign.right,
              style: _strong.copyWith(fontSize: 14),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 14,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(child: dot),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(padding: const EdgeInsets.only(top: 3), child: child),
        ),
      ],
    ),
  );
}

class _PlanDot extends StatelessWidget {
  const _PlanDot({this.filled = false});

  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? RhythmColors.accent : RhythmColors.surface,
      border: Border.all(color: RhythmColors.accent, width: 3),
    ),
  );
}

/// "Head out", "Trip there", and its minutes between − and +.
class _Stepped extends StatelessWidget {
  const _Stepped({
    required this.title,
    required this.line,
    required this.value,
    required this.onLess,
    required this.onMore,
  });

  final String title;
  final String line;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _strong),
            Text(line, style: _small),
          ],
        ),
      ),
      StepperControl(label: line, value: value, onLess: onLess, onMore: onMore),
    ],
  );
}

/// Something else that day, and the choice to change it for that day only.
class _AlsoPart extends StatelessWidget {
  const _AlsoPart({
    required this.first,
    required this.title,
    required this.text,
    required this.keep,
    required this.change,
    required this.changed,
    required this.onChanged,
  });

  final bool first;
  final String title;
  final String text;
  final String keep;
  final String change;
  final bool changed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(0, first ? 4 : 12, 0, 4),
    margin: EdgeInsets.only(top: first ? 0 : 10),
    decoration: first
        ? null
        : const BoxDecoration(
            border: Border(top: BorderSide(color: RhythmColors.line)),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: _label),
        const SizedBox(height: 2),
        Semantics(
          liveRegion: true,
          child: Text(text, style: _small.copyWith(fontSize: 14)),
        ),
        const SizedBox(height: 10),
        Segmented(
          options: (keep, change),
          value: changed ? change : keep,
          onChanged: (side) => onChanged(side == change),
        ),
      ],
    ),
  );
}

const _big = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 34,
  height: 1.15,
  fontWeight: FontWeight.w800,
  letterSpacing: 34 * -0.02,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const _label = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  height: 1.35,
  fontWeight: FontWeight.w700,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const _strong = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  height: 1.35,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const _small = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  height: 1.35,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
  fontFeatures: RhythmType.tabular,
);

const _link = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: RhythmColors.accentText,
);
