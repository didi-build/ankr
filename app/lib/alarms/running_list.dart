// The get-ready list that is running now, wherever the person is in the app (ADR 0045): the small
// header over every screen draws it, and leaving the app floats it over other apps. The phone owns
// the list (phone_ready.dart); this keeps its last answer, from here or from the full list, and
// lets go of it once it is over.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/local_time.dart' show minuteMs;
import '../core/types.dart';
import 'phone_ready.dart';

class RunningList extends ChangeNotifier {
  RunningList({
    required this._phone,
    required this._clock,
    required this._onStep,
  });

  final PhoneReady _phone;
  final Clock _clock;

  /// A step was taken here: the phone keeps it for the outbox.
  final VoidCallback _onStep;

  ReadyRun? _run;
  Timer? _over;
  bool _busy = false;
  bool _picking = false;

  /// The list while it runs, or null.
  ReadyRun? get run => _run;

  /// The phone's latest answer: [run], or null when it has none.
  void saw(ReadyRun? run) {
    _over?.cancel();
    _run = run == null || run.done ? null : run;
    final endAt = _run?.endAt;
    if (endAt != null) {
      final left = endAt - _clock.now();
      // Already past means the phone still keeps it open: nothing to wait for.
      if (left > 0) {
        _over = Timer(Duration(milliseconds: left + 50), refresh);
      }
    }
    notifyListeners();
  }

  /// Asks the phone which list runs now, if any.
  Future<void> refresh() async => saw(await _phone.running());

  /// Swipes the current task done or skipped, unless another is current by now. Answers the list after
  /// it, or null when nothing was sent.
  Future<ReadyRun?> swipe(ReadyAction action) async {
    final run = _run;
    if (run == null || _busy) return null;
    _busy = true;
    try {
      final after = await _phone.act(run.id, action, taskId: run.current);
      if (after == null) {
        await refresh();
        return null;
      }
      saw(after);
      _onStep();
      return after;
    } finally {
      _busy = false;
    }
  }

  /// Food was logged, eaten at [at]: the eating step counts it (ADR 0047).
  Future<void> ate(int at) async {
    final ago = (_clock.now() - at) ~/ minuteMs;
    final after = await _phone.ate(ago < 0 ? 0 : ago);
    if (after == null) return;
    saw(after);
    _onStep();
  }

  /// The app left the screen: the list floats over what comes next.
  void appHidden() {
    if (_run case final run? when !_picking) _phone.float(run.id).ignore();
  }

  /// The app is back: the floating list goes, and may have moved on out there.
  void appShown() {
    _phone.unfloat().ignore();
    refresh().ignore();
  }

  /// Runs [pick], which opens the phone's photo picker or camera app: the list doesn't float over it.
  Future<T> whilePicking<T>(Future<T> Function() pick) async {
    _picking = true;
    try {
      return await pick();
    } finally {
      _picking = false;
    }
  }

  /// Nothing shows the list any more: stops waiting for its end.
  void unwatched() => _over?.cancel();
}
