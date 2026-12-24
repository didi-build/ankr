// Going to the gym, getting ready or anything else, at any time (ADR 0042): one sheet with the
// three ways it can go. Now, later today (a time, and when its alarm rings) or already (only a time).
// Something already set for later can be moved or taken off here too, in two taps like any Delete
// (ADR 0040). It answers what was chosen, once it is away.

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay, showTimePicker;

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/any_time.dart';
import '../view/format.dart';
import '../view/time_steps.dart';
import 'edit_sheets.dart';
import 'press.dart';
import 'rhythm_button.dart';
import 'two_tap_delete.dart';

sealed class AnyTimeChoice {
  const AnyTimeChoice();
}

final class StartNow extends AnyTimeChoice {
  const StartNow();
}

/// Later today, at [minutes] after midnight.
final class SetFor extends AnyTimeChoice {
  const SetFor(this.minutes);

  final int minutes;
}

/// Already done, at [minutes] after midnight.
final class DoneAt extends AnyTimeChoice {
  const DoneAt(this.minutes);

  final int minutes;
}

final class TakeOff extends AnyTimeChoice {
  const TakeOff();
}

/// [ticks] are the steps done today, [nowMinutes] the time of day, and [setFor] the time it is set
/// for already.
Future<AnyTimeChoice?> showAnyTimeSheet(
  BuildContext context, {
  required AnyTimeThing thing,
  required Map<String, int> ticks,
  required int nowMinutes,
  int? setFor,
}) => showEditSheet<AnyTimeChoice>(
  context,
  (choose) => _AnyTimeSheet(
    thing: thing,
    carried: thing.startingWith(ticks),
    ticked: thing.tasks.where((t) => ticks.containsKey(t.id)).length,
    nowMinutes: nowMinutes,
    setFor: setFor,
    choose: choose,
  ),
);

enum _Step { ways, later, past }

class _AnyTimeSheet extends StatefulWidget {
  const _AnyTimeSheet({
    required this.thing,
    required this.carried,
    required this.ticked,
    required this.nowMinutes,
    required this.setFor,
    required this.choose,
  });

  final AnyTimeThing thing;

  /// The steps a list would start with done.
  final Map<String, int> carried;

  /// The steps done today; all of a routine's start it afresh.
  final int ticked;
  final int nowMinutes;
  final int? setFor;
  final ValueChanged<AnyTimeChoice?> choose;

  @override
  State<_AnyTimeSheet> createState() => _AnyTimeSheetState();
}

class _AnyTimeSheetState extends State<_AnyTimeSheet> {
  _Step _step = _Step.ways;
  int _pick = 0;

  AnyTimeThing get _thing => widget.thing;
  bool get _isCommitment => _thing.of == OnceOf.commitment;
  bool get _isRoutine => _thing.of == OnceOf.routine;

  TimeSteps get _times => _step == _Step.past
      ? TimeSteps.past(now: widget.nowMinutes)
      : TimeSteps.later(
          now: widget.nowMinutes,
          lead: _isRoutine
              ? 0
              : _thing.minutesLeft(widget.carried) + _thing.bufferMinutes,
        );

  void _to(_Step step) => setState(() {
    _step = step;
    _pick = _times.start(step == _Step.later ? widget.setFor : null);
  });

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _pick ~/ 60, minute: _pick % 60),
    );
    if (picked == null || !mounted) return;
    setState(() => _pick = _times.fit(picked.hour * 60 + picked.minute));
  }

  String get _sub => switch (_step) {
    _Step.ways when widget.setFor != null =>
      'Today at ${minuteAsClock(widget.setFor!).time}',
    _Step.ways => 'Today',
    _Step.later => 'Today · what time?',
    _Step.past when _isCommitment => 'Today · when did you get there?',
    _Step.past when _isRoutine => 'Today · when did you finish?',
    _Step.past => 'Today · when did you start?',
  };

  @override
  Widget build(BuildContext context) => EditSheet<AnyTimeChoice>(
    title: _thing.name,
    sub: _sub,
    choose: widget.choose,
    builder: (close) => switch (_step) {
      _Step.ways => _ways(close),
      _Step.later => _time(
        line: _ringLine,
        action: 'Set for today',
        onDone: () => close(SetFor(_pick)),
      ),
      _Step.past => _time(
        line: _pastLine,
        quiet: true,
        action: _isCommitment ? 'Log ${inLine(_thing.name)}' : 'Log it',
        onDone: () => close(DoneAt(_pick)),
      ),
    },
  );

  List<Widget> _ways(ValueChanged<AnyTimeChoice> close) {
    final total = _thing.tasks.length;
    final setFor = widget.setFor;
    return [
      _Way(
        title: _isCommitment ? 'Go now' : 'Start now',
        line: _thing.of == OnceOf.other
            ? 'Log it from ${minuteAsClock(widget.nowMinutes).time}'
            : _isRoutine && widget.ticked == total && total > 0
            ? 'All $total done, so it starts fresh'
            : widget.ticked > 0
            ? '${widget.ticked} of $total steps already done'
            : 'Opens your list',
        onTap: () => close(const StartNow()),
      ),
      if (TimeSteps.later(now: widget.nowMinutes, lead: 0).any &&
          (setFor != null || _laterFits))
        _Way(
          title: setFor == null ? 'Later today' : 'Change the time',
          line: setFor == null
              ? 'Pick a time and get an alarm'
              : 'Set for ${minuteAsClock(setFor).time}',
          onTap: () => _to(_Step.later),
        ),
      _Way(
        title: _isCommitment ? 'I already went' : 'I already did it',
        line: 'Log it with the time',
        onTap: () => _to(_Step.past),
      ),
      if (setFor != null)
        TwoTapDelete(
          label: 'Take off today',
          again: 'Tap again to take off',
          onDelete: () => close(const TakeOff()),
        )
      else if (_isCommitment)
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
          child: Text(
            'Your usual ${inLine(_thing.name)} times stay as they are.',
            textAlign: TextAlign.center,
            style: _quiet,
          ),
        ),
    ];
  }

  bool get _laterFits => TimeSteps.later(
    now: widget.nowMinutes,
    lead: _isRoutine
        ? 0
        : _thing.minutesLeft(widget.carried) + _thing.bufferMinutes,
  ).any;

  String get _ringLine {
    final left = _thing.minutesLeft(widget.carried);
    final lead = _isRoutine ? 0 : left + _thing.bufferMinutes;
    final at = 'Alarm rings at ${minuteAsClock(_pick - lead).time}';
    return _isCommitment && left > 0 ? '$at, with $left min of steps left' : at;
  }

  String get _pastLine => switch (_thing.of) {
    OnceOf.commitment => 'No steps to fill in.',
    OnceOf.routine when widget.carried.isNotEmpty =>
      'The steps you haven’t ticked go in at this time.',
    OnceOf.routine => 'All its steps go in at this time.',
    OnceOf.other => 'It goes on your day at this time.',
  };

  List<Widget> _time({
    required String line,
    required String action,
    required VoidCallback onDone,
    bool quiet = false,
  }) {
    final (:time, :period) = minuteAsClock(_pick);
    return [
      const SizedBox(height: 6),
      Row(
        children: [
          _Stepper(
            icon: '−',
            label: 'Earlier',
            onTap: () => setState(() => _pick = _times.earlier(_pick)),
          ),
          Expanded(
            child: Press(
              onTap: _pickTime,
              label: '$time $period. Pick another time',
              child: ExcludeSemantics(
                child: Text.rich(
                  TextSpan(
                    text: time,
                    children: [
                      TextSpan(
                        text: ' $period',
                        style: const TextStyle(fontSize: 20, letterSpacing: 0),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 52,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 52 * -0.03,
                    color: RhythmColors.ink,
                    fontFeatures: RhythmType.tabular,
                  ),
                ),
              ),
            ),
          ),
          _Stepper(
            icon: '+',
            label: 'Later',
            onTap: () => setState(() => _pick = _times.later(_pick)),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        child: Text(
          line,
          textAlign: TextAlign.center,
          style: quiet
              ? _quiet
              : _quiet.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: RhythmColors.accentText,
                ),
        ),
      ),
      const SizedBox(height: 16),
      RhythmButton(
        label: action,
        variant: RhythmButtonVariant.accent,
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: onDone,
      ),
      const SizedBox(height: 8),
    ];
  }
}

const _quiet = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 14,
  height: 1.4,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
  fontFeatures: RhythmType.tabular,
);

/// One of the ways: a big quiet row.
class _Way extends StatelessWidget {
  const _Way({required this.title, required this.line, required this.onTap});

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ChoiceRow(
      title: title,
      line: line,
      color: RhythmColors.ground,
      onTap: onTap,
    ),
  );
}

/// A tall row to tap: a title, a line under it, and a chevron.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    required this.line,
    required this.onTap,
    this.color = RhythmColors.surface,
    this.leading,
  });

  final String title;
  final String line;
  final VoidCallback onTap;
  final Color color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: '$title. $line',
    child: ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              SizedBox(width: 20, child: Center(child: leading)),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 18,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                      color: RhythmColors.ink,
                    ),
                  ),
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _quiet,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const RhythmIcon(
              RhythmIcons.chevronRight,
              size: 18,
              color: RhythmColors.inkMuted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    child: SizedBox.square(
      dimension: 56,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: RhythmColors.ground,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: ExcludeSemantics(
            child: Text(
              icon,
              style: const TextStyle(
                fontFamily: RhythmType.family,
                fontSize: 26,
                height: 1,
                fontWeight: FontWeight.w600,
                color: RhythmColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
