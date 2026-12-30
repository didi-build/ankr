// The get-ready checklist, wired (ADR 0031): loads the checklist the phone keeps for a
// commitment alarm's run (lib/alarms/phone_ready.dart), sends each swipe and tap to it, and draws
// what it answers (ready_screen.dart), with the minutes moving on the clock. Each step is also
// taken into the outbox, so it reaches the server like a log. Back, the arrow
// and Log food shrink it into the small header over the app (ready_over_app.dart, ADR 0045), which also
// floats it over other apps while the app is away; coming back reads the checklist again, since it
// may have moved on out there.
// Once the commitment is over the phone ends an unfinished checklist, and the page closes with it
// (ADR 0038). Opened again by the "Leave in 5 min" banner over it, it reads the checklist again: "I'm
// heading out" was said there (ADR 0043).

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../app_scope.dart';
import '../../links/app_links.dart';
import '../../shell/routes.dart';
import '../../theme/rhythm.dart';
import '../../ui/drag_sheet.dart';
import '../../ui/minute_tick.dart';
import '../../view/eating.dart';
import '../any_time.dart' show mealsNow;
import 'add_step_sheet.dart';
import 'eat_sheet.dart';
import 'ready_screen.dart';
import 'retime_sheet.dart';

class ReadyPage extends StatefulWidget {
  const ReadyPage({super.key, required this.runId, required this.onClose});

  final String runId;
  final VoidCallback onClose;

  @override
  State<ReadyPage> createState() => _ReadyPageState();
}

class _ReadyPageState extends State<ReadyPage> {
  ReadyRun? _run;
  bool _loaded = false;
  bool _busy = false;
  late final AppLifecycleListener _lifecycle;

  /// Rings when a link opens a checklist, maybe this one, already open.
  Listenable? _asked;

  /// Reads the checklist again when the commitment is over.
  Timer? _over;

  /// The sheet behind the dots, with "Not today", is open.
  bool _asking = false;
  final _sheet = GlobalKey<DragSheetState>();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _back);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _asked?.removeListener(_load);
    _over?.cancel();
    super.dispose();
  }

  void _back() {
    if (_run != null) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final asked = AppScope.of(context).readyAsked;
    if (!identical(asked, _asked)) {
      _asked?.removeListener(_load);
      _asked = asked..addListener(_load);
    }
    if (!_loaded) _load();
  }

  Future<void> _load() async {
    _loaded = true;
    final services = AppScope.of(context);
    final run = await services.phoneReady.load(widget.runId);
    if (!mounted) return;
    if (run == null) {
      // The phone has no such run (a newer one rang, or it was cleared): nothing to show.
      services.running.refresh().ignore();
      widget.onClose();
      return;
    }
    _show(run);
  }

  /// Draws [run] as the phone answered it; closes if it ended with nothing to say.
  void _show(ReadyRun run) {
    _over?.cancel();
    AppScope.of(context).running.saw(run);
    if (run.unanswered) {
      widget.onClose();
      return;
    }
    setState(() => _run = run);
    final endAt = run.endAt;
    if (run.done || endAt == null) return;
    final left = endAt - AppScope.of(context).clock.now();
    // Already past means the phone still keeps it open: nothing to wait for.
    if (left > 0) _over = Timer(Duration(milliseconds: left + 50), _load);
  }

  /// "at 8:30" at the top: the time to be there changed (ADR 0046).
  Future<void> _retime() async {
    final run = _run;
    if (run == null || run.done) return;
    final services = AppScope.of(context);
    final minutes = await showRetimeSheet(
      context,
      run: run,
      now: services.clock.now(),
      zone: services.zone.value,
    );
    if (minutes == null || minutes == 0 || !mounted) return;
    await _act(ReadyAction.retime, at: minutes);
  }

  /// "Change" beside the meal: when to eat (ADR 0047).
  Future<void> _eat(Meal meal) async {
    final run = _run;
    if (run == null || run.done) return;
    final answer = await showEatSheet(
      context,
      run: run,
      meal: meal,
      now: AppScope.of(context).clock.now(),
    );
    if (answer == null || !mounted) return;
    final (:way, :times) = answer;
    final step = way == EatWay.bring
        ? packStep(times.pack)
        : meal.step(times.eat);
    await _step(
      (phone) =>
          phone.eat(widget.runId, way, name: step.name, minutes: step.minutes),
    );
  }

  /// "+ Add a step": one thought of along the way (ADR 0048).
  Future<void> _add() async {
    final run = _run;
    if (run == null || !run.canAdd) return;
    final step = await showAddStepSheet(
      context,
      run: run,
      now: AppScope.of(context).clock.now(),
    );
    if (step == null || !mounted) return;
    await _step(
      (phone) =>
          phone.add(widget.runId, name: step.name, minutes: step.minutes),
    );
  }

  Future<void> _act(ReadyAction action, {String? taskId, int? at}) =>
      _step((phone) => phone.act(widget.runId, action, taskId: taskId, at: at));

  /// One change to the checklist at a time, drawn as the phone answers it.
  Future<void> _step(Future<ReadyRun?> Function(PhoneReady phone) take) async {
    if (_busy) return;
    _busy = true;
    final services = AppScope.of(context);
    try {
      final run = await take(services.phoneReady);
      if (!mounted) return;
      if (run != null) _show(run);
      services.runInbox.pull().ignore();
    } finally {
      _busy = false;
    }
  }

  /// A small item, ticked or not: any number can be on their way at once, since each names its item
  /// and how it ends up.
  Future<void> _markItem(String taskId, int item, ReadyStatus status) async {
    final phone = AppScope.of(context).phoneReady;
    final run = await phone.act(
      widget.runId,
      ReadyAction.item(status),
      taskId: taskId,
      at: item,
    );
    if (mounted && run != null) _show(run);
  }

  /// A task dragged to another place: shown there at once, then as the phone has it.
  Future<void> _move(String taskId, int to) async {
    final phone = AppScope.of(context).phoneReady;
    setState(() => _run = _run?.moved(taskId, to));
    final run = await phone.act(
      widget.runId,
      ReadyAction.move,
      taskId: taskId,
      at: to,
    );
    if (mounted && run != null) _show(run);
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    if (run == null) return const ColoredBox(color: RhythmColors.surface);
    final asking = _asking && !run.done;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        asking ? _sheet.currentState?.close() : widget.onClose();
      },
      child: Stack(
        children: [
          Positioned.fill(child: _screen(run)),
          if (asking)
            Positioned.fill(
              child: NotTodaySheet(
                sheetKey: _sheet,
                name: run.name,
                alone: run.alone || run.aim != null,
                oneTime: run.oneTime,
                onNotToday: () {
                  setState(() => _asking = false);
                  _act(ReadyAction.notToday);
                },
                onClose: () => setState(() => _asking = false),
              ),
            ),
        ],
      ),
    );
  }

  Widget _screen(ReadyRun run) {
    final services = AppScope.of(context);
    void logFood() => services.links.put(const AppLink(AppPage.add));
    return MinuteTick(
      clock: services.clock,
      builder: (context, now) => ReadyScreen(
        run: run,
        meal: mealOn(run, mealsNow(services), now, services.zone.value),
        onEat: _eat,
        now: now,
        zone: services.zone.value,
        onStart: () => _act(ReadyAction.start),
        onDone: () =>
            run.toLog ? logFood() : _act(ReadyAction.done, taskId: run.current),
        onSkip: () => _act(ReadyAction.skip, taskId: run.current),
        onPick: (id) => _act(ReadyAction.pick, taskId: id),
        onArrival: () => _act(ReadyAction.arrival),
        onLeave: () => _act(ReadyAction.leave),
        onRetime: _retime,
        onUndo: (id) => _act(ReadyAction.undo, taskId: id),
        onItem: _markItem,
        onMove: _move,
        onAdd: _add,
        onMore: () => setState(() => _asking = true),
        onReopen: () => _act(ReadyAction.reopen),
        onLogFood: logFood,
        onClose: widget.onClose,
      ),
    );
  }
}
