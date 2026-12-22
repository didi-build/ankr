// The get-ready checklist, wired (ADR 0031): loads the checklist the phone keeps for a
// commitment alarm's run (lib/alarms/phone_ready.dart), sends each swipe and tap to it, and draws
// what it answers (ready_screen.dart), with the minutes moving on the clock. Each step is also
// taken into the outbox, so it reaches the server like a log. Back closes it; the run stays on
// the phone. Leaving the app with it open floats it over other apps (ReadyFloat.java); coming
// back takes that away and reads the checklist again, since it may have moved on out there.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../app_scope.dart';
import '../../theme/rhythm.dart';
import '../../ui/minute_tick.dart';
import 'ready_screen.dart';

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
  PhoneReady? _phone;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _float, onShow: _back);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _phone?.unfloat().ignore();
    super.dispose();
  }

  void _float() {
    final run = _run;
    if (run == null || run.done) return;
    _phone?.float(widget.runId).ignore();
  }

  void _back() {
    _phone?.unfloat().ignore();
    if (_run != null) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) _load();
  }

  Future<void> _load() async {
    _loaded = true;
    final phone = _phone = AppScope.of(context).phoneReady;
    final run = await phone.load(widget.runId);
    if (!mounted) return;
    if (run == null) {
      // The phone has no such run (a newer one rang, or it was cleared): nothing to show.
      widget.onClose();
      return;
    }
    setState(() => _run = run);
  }

  Future<void> _act(ReadyAction action, {String? taskId}) async {
    if (_busy) return;
    _busy = true;
    final services = AppScope.of(context);
    try {
      final run = await services.phoneReady.act(
        widget.runId,
        action,
        taskId: taskId,
      );
      if (!mounted) return;
      if (run != null) setState(() => _run = run);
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
    if (mounted && run != null) setState(() => _run = run);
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
    if (mounted && run != null) setState(() => _run = run);
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    if (run == null) return const ColoredBox(color: RhythmColors.surface);
    final services = AppScope.of(context);
    return MinuteTick(
      clock: services.clock,
      builder: (context, now) => ReadyScreen(
        run: run,
        now: now,
        zone: services.zone.value,
        onDone: () => _act(ReadyAction.done),
        onSkip: () => _act(ReadyAction.skip),
        onPick: (id) => _act(ReadyAction.pick, taskId: id),
        onArrival: () => _act(ReadyAction.arrival),
        onUndo: (id) => _act(ReadyAction.undo, taskId: id),
        onItem: _markItem,
        onMove: _move,
        onClose: widget.onClose,
      ),
    );
  }
}
