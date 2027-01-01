// The page behind "Get ready now" (ADR 0044): how long there is, to be ready or to be there, which
// routine, and its steps, each left out this once with a tap. The foot always says whether it fits,
// and Start always starts: the list opens right away. The rules are lib/view/ready_now.dart.

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:uuid/uuid.dart';

import '../app_services.dart';
import '../alarms/phone_ready.dart' show EatWay;
import '../core/routines.dart';
import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../ui/eat_choices.dart';
import '../ui/minute_tick.dart';
import '../ui/press.dart';
import '../ui/rhythm_button.dart';
import '../ui/segmented.dart';
import '../ui/settings_list.dart';
import '../ui/setup_page.dart';
import '../view/any_time.dart';
import '../view/eating.dart';
import '../view/format.dart';
import '../view/ready_now.dart';
import 'any_time.dart';

/// The routines that can be started: the ones with steps.
List<AnyTimeThing> readyNowRoutines(Routines? routines) => [
  for (final r in routines?.shared ?? const <SharedRoutine>[])
    if (r.tasks.isNotEmpty)
      AnyTimeThing.routine(r, prepMinutes: prepMinutesIn(routines!)),
];

/// Opens the page with [minutes] to go. True once the list has started.
Future<bool> openReadyNow(
  BuildContext context,
  AppServices services, {
  required int minutes,
}) async {
  final routines = readyNowRoutines(routinesNow(services));
  if (routines.isEmpty) return false;
  return pushSetupPage(
    context,
    ReadyNowPage(
      services: services,
      routines: routines,
      start: ReadyNow(
        routine: routines.first,
        minutes: minutes,
        ticks: carriedTicks(runsNow(services), before: services.clock.now()),
        meals: mealsNow(services),
      ),
    ),
  );
}

class ReadyNowPage extends StatefulWidget {
  const ReadyNowPage({
    super.key,
    required this.services,
    required this.routines,
    required this.start,
  });

  final AppServices services;
  final List<AnyTimeThing> routines;
  final ReadyNow start;

  @override
  State<ReadyNowPage> createState() => _ReadyNowPageState();
}

class _ReadyNowPageState extends State<ReadyNowPage> {
  static const _ready = 'Be ready in';
  static const _there = 'Be there in';

  late ReadyNow _plan = widget.start;
  bool _starting = false;

  String get _zone => widget.services.zone.value;

  void _set(ReadyNow next) => setState(() => _plan = next);

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    final services = widget.services;
    final runId = const Uuid().v4();
    final begun = await beginList(
      services,
      runId,
      _plan.alarm(
        runId: runId,
        day: calendarDay(services),
        now: services.clock.now(),
        zone: _zone,
      ),
    );
    _starting = false;
    if (begun && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => MinuteTick(
    clock: widget.services.clock,
    builder: (context, now) => Material(
      color: RhythmColors.ground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + 16,
                16,
                20,
              ),
              children: [
                SetupBack(
                  label: 'ADD',
                  onTap: () => Navigator.of(context).pop(false),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('Get ready now', style: setupBig),
                ),
                SetupCard([
                  Segmented(
                    options: (_ready, _there),
                    value: _plan.there ? _there : _ready,
                    onChanged: (side) => _set(
                      _plan.to(
                        side == _there ? ReadyAim.there : ReadyAim.ready,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _minutes(now),
                  const SizedBox(height: 10),
                  _quick(),
                  if (_plan.there) _trip(now),
                ]),
                if (_plan.meal(now, _zone) case final meal?) _eat(meal, now),
                SetupCard([
                  if (widget.routines.length > 1) ...[
                    _routines(),
                    const SizedBox(height: 8),
                  ] else
                    Text(_plan.routine.name, style: setupStrong),
                  ..._steps(),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _plan.leftOut.isEmpty
                          ? 'Tap a step to leave it out, just this time.'
                          : 'Left out this time only. Your routine stays the same.',
                      style: setupSmall,
                    ),
                  ),
                ]),
              ],
            ),
          ),
          _foot(now),
        ],
      ),
    ),
  );

  Widget _eat(Meal meal, int now) => SetupCard([
    const Text('When will you eat?', style: setupStrong),
    Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Text(
        '${meal.title} is around ${minuteAsClock(meal.minutes).time}.',
        style: setupSmall,
      ),
    ),
    EatChoices(
      way: _plan.wayFor(meal, now, _zone),
      times: _plan.times,
      quiet: RhythmColors.lineSoft,
      lineOf: (way) {
        final spare = _plan.spareWith(way);
        return way == EatWay.later
            ? ''
            : spare < 0
            ? '${-spare} min too long'
            : 'fits';
      },
      onWay: (way) => _set(_plan.eating(way)),
      onMinutes: (by) => _set(_plan.foodBy(_plan.wayFor(meal, now, _zone), by)),
    ),
  ]);

  Widget _minutes(int now) {
    final minutes = _plan.minutes;
    return Row(
      children: [
        StepButton(
          sign: '−',
          label: '5 min less',
          onTap: minutes <= readyNowRange.$1
              ? null
              : () => _set(_plan.inMinutes(minutes - 5)),
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Column(
              children: [
                Text.rich(
                  TextSpan(
                    text: '$minutes',
                    children: const [
                      TextSpan(
                        text: ' min',
                        style: TextStyle(fontSize: 20, letterSpacing: 0),
                      ),
                    ],
                  ),
                  style: setupBig.copyWith(
                    fontSize: 52,
                    height: 1,
                    letterSpacing: 52 * -0.03,
                  ),
                ),
                const SizedBox(height: 4),
                Text(_plan.by(now, _zone), style: setupSmall),
              ],
            ),
          ),
        ),
        StepButton(
          sign: '+',
          label: '5 min more',
          onTap: minutes >= readyNowRange.$2
              ? null
              : () => _set(_plan.inMinutes(minutes + 5)),
        ),
      ],
    );
  }

  Widget _quick() => Row(
    spacing: 6,
    children: [
      for (final m in moreQuickMinutes)
        Expanded(
          child: _Pill(
            text: '$m',
            label: '$m minutes',
            on: m == _plan.minutes,
            onTap: () => _set(_plan.inMinutes(m)),
          ),
        ),
    ],
  );

  Widget _trip(int now) {
    final trip = _plan.tripMinutes;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Trip there', style: setupLabel),
                Text(_plan.leaveLine(now, _zone), style: setupSmall),
              ],
            ),
          ),
          StepperControl(
            label: 'Trip there',
            value: '$trip min',
            onLess: trip <= readyNowTripRange.$1
                ? null
                : () => _set(_plan.tripOf(trip - 5)),
            onMore: trip >= readyNowTripRange.$2
                ? null
                : () => _set(_plan.tripOf(trip + 5)),
          ),
        ],
      ),
    );
  }

  Widget _routines() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final r in widget.routines)
        _Pill(
          text: r.name,
          label: r.name,
          on: r.id == _plan.routine.id,
          onTap: () => _set(_plan.doing(r)),
        ),
    ],
  );

  List<Widget> _steps() {
    final done = _plan.carried;
    return [
      for (final t in _plan.routine.tasks)
        _Step(
          key: ValueKey('now:${t.id}'),
          task: t,
          doneAt: switch (done[t.id]) {
            final at? => clockTime(at, _zone),
            null => null,
          },
          out: _plan.leftOut.contains(t.id),
          onTap: t.id == prepId ? null : () => _set(_plan.toggled(t.id)),
        ),
    ];
  }

  Widget _foot(int now) {
    final fit = _plan.fit(now, _zone);
    return SetupFoot(
      children: [
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fit.title, style: setupStrong.copyWith(fontSize: 18)),
              Text(fit.line, style: setupSmall.copyWith(fontSize: 14)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        RhythmButton(
          label: fit.fits ? 'Start' : 'Start anyway',
          variant: RhythmButtonVariant.accent,
          size: RhythmButtonSize.xl,
          full: true,
          onPressed: _start,
        ),
      ],
    );
  }
}

const _cross = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 22,
  height: 1,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
);

/// One of a few to pick from, filled once picked.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String text;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    child: Press(
      onTap: onTap,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? RhythmColors.accentText : RhythmColors.lineSoft,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: setupStrong.copyWith(
                color: on ? RhythmColors.surface : RhythmColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A step: to do, left out this once (struck through, "Put back"), or done earlier today.
class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.task,
    required this.doneAt,
    required this.out,
    required this.onTap,
  });

  final RoutineTask task;

  /// "8:04"; null when still to do.
  final String? doneAt;
  final bool out;

  /// Leaves it out, or puts it back; null on the step every list has.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final done = doneAt != null;
    final quiet = done || out;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 46),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RhythmColors.lineSoft)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Center(
              child: done
                  ? const RhythmIcon(
                      RhythmIcons.check,
                      size: 14,
                      color: RhythmColors.accentText,
                    )
                  : Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: out
                              ? RhythmColors.rail
                              : RhythmColors.accentText,
                          width: 2,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              task.name,
              style: setupLabel.copyWith(
                color: quiet ? RhythmColors.inkMuted : RhythmColors.ink,
                decoration: out && !done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (done)
            Text('done $doneAt', style: setupSmall)
          else if (out)
            const Text('Put back', style: setupLink)
          else ...[
            Text('~${task.minutes} min', style: setupSmall),
            const SizedBox(width: 10),
            if (onTap != null)
              const Text('×', style: _cross)
            else
              const SizedBox(width: 14),
          ],
        ],
      ),
    );
    if (done) {
      return Semantics(
        label: '${task.name}, done $doneAt',
        excludeSemantics: true,
        child: row,
      );
    }
    if (onTap == null) {
      return Semantics(
        label: '${task.name}, ${task.minutes} min',
        excludeSemantics: true,
        child: row,
      );
    }
    return Press(
      onTap: onTap,
      label: out
          ? '${task.name}, left out. Put it back'
          : '${task.name}, ${task.minutes} min. Leave it out',
      child: ExcludeSemantics(child: row),
    );
  }
}
