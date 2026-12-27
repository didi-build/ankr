// The get-ready checklist as the phone's alarm code keeps it (CommitmentRun.java, ADR 0031). The
// phone owns it, so the app's screen and the floating card over other apps (ReadyFloat.java) read
// and change the same checklist, and it survives the app closing. The app draws a snapshot and
// sends each step; the phone answers with the checklist after it.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/routines.dart' show ReadyAim;

/// A small thing that goes with a task ("Grab a protein bar"): ticked or skipped on its own.
@immutable
class ReadyItem {
  const ReadyItem(this.name, [this.status = ReadyStatus.open]);

  final String name;
  final ReadyStatus status;

  bool get open => status == ReadyStatus.open;
}

/// One get-ready task on the checklist.
@immutable
class ReadyTask {
  const ReadyTask({
    required this.id,
    required this.name,
    required this.minutes,
    required this.status,
    this.items = const [],
    this.earlierAt,
  });

  final String id;
  final String name;

  /// Its rough minutes ("~5 min").
  final int minutes;
  final ReadyStatus status;

  /// Its small items; the phone keeps the task open until none of them is (ADR 0035).
  final List<ReadyItem> items;

  /// When it was done, if that was earlier today and not on this list (UTC ms; ADR 0042). Undoing
  /// it does it again: the earlier time stays on the day.
  final int? earlierAt;

  bool get open => status == ReadyStatus.open;
}

enum ReadyStatus {
  open,
  done,
  skipped;

  static ReadyStatus _read(Object? value) => switch (value) {
    'done' => done,
    'skipped' => skipped,
    _ => open,
  };
}

/// The current item when it is "I'm ready" rather than a task: only against a time to be ready by.
const arrival = 'arrival';

/// The current item when it is "Head out" (ADR 0043), the last thing on a list with a trip.
const leave = 'leave';

/// One commitment's checklist, as the phone has it now.
@immutable
class ReadyRun {
  const ReadyRun({
    required this.id,
    required this.name,
    required this.startAt,
    required this.tasks,
    required this.current,
    required this.done,
    this.arrivedAt,
    this.noGym = false,
    this.endAt,
    this.countdown = true,
    this.alone = false,
    this.leaveAt,
    this.leftAt,
    this.oneTime = false,
    this.aim,
  });

  final String id;

  /// The commitment's name ("Gym").
  final String name;

  /// When it starts (UTC ms).
  final int startAt;

  /// In their order now: a tapped task moves up.
  final List<ReadyTask> tasks;

  /// The current task's id, [leave], [arrival], or null once done.
  final String? current;

  /// Headed out, ready, no gym today, or [unanswered].
  final bool done;

  /// "I'm ready", or a routine on its own done.
  final int? arrivedAt;
  final bool noGym;

  /// When the commitment is over (UTC ms) and an unfinished checklist ends by itself.
  final int? endAt;

  /// Whether there is a set start to count down to. Without one nothing is early, late or at risk
  /// (ADR 0042).
  final bool countdown;

  /// A routine on its own: no arrival, it is over after its last step.
  final bool alone;

  /// When to head out (UTC ms); null without a trip (ADR 0043).
  final int? leaveAt;

  /// When it was over (ADR 0046): "Head out" swiped, or without a trip the last step ended.
  final int? leftAt;

  /// Set for one day only: "Movie", not "the gym".
  final bool oneTime;

  /// A routine started against a time (ADR 0044): [startAt] is when to be ready, or to be there.
  final ReadyAim? aim;

  /// What the minutes count down to: leaving, or the start without a trip.
  int get target => leaveAt ?? startAt;

  List<ReadyTask> get openTasks => [
    for (final t in tasks)
      if (t.open) t,
  ];

  /// Over with neither "Head out" nor "Not today": the commitment's time passed, and the phone
  /// closed the checklist (ADR 0038).
  bool get unanswered => done && !noGym && arrivedAt == null && leftAt == null;

  int get doneCount => tasks.where((t) => t.status == ReadyStatus.done).length;

  /// What [doneCount] is out of. Against a time, a step left out isn't one to do.
  int get total => aim == null
      ? tasks.length
      : tasks.where((t) => t.status != ReadyStatus.skipped).length;

  /// With open task [taskId] dragged to place [to] (counted without it), as CommitmentRun.move does
  /// it: above the current one it becomes current, just before it; the current one dragged down
  /// gives way to the first open task. Shown until the phone answers.
  ReadyRun moved(String taskId, int to) {
    final task = tasks.where((t) => t.id == taskId && t.open).firstOrNull;
    if (done || task == null) return this;
    final next = [
      for (final t in tasks)
        if (t.id != taskId) t,
    ];
    final currentAt = next.indexWhere((t) => t.id == current);
    var at = to.clamp(0, next.length);
    var now = current;
    if (currentAt >= 0 && at <= currentAt) {
      at = currentAt;
      now = taskId;
    }
    next.insert(at, task);
    if (current == taskId) now = next.firstWhere((t) => t.open).id;
    return _with(tasks: next, current: now);
  }

  /// With its time [minutes] later, or earlier below 0, as CommitmentRun.retime does it: leaving and
  /// the end move along.
  ReadyRun retimed(int minutes) => _with(shift: minutes * 60000);

  ReadyRun _with({List<ReadyTask>? tasks, String? current, int shift = 0}) =>
      ReadyRun(
        id: id,
        name: name,
        startAt: startAt + shift,
        tasks: tasks ?? this.tasks,
        current: current ?? this.current,
        done: done,
        arrivedAt: arrivedAt,
        noGym: noGym,
        endAt: endAt == null ? null : endAt! + shift,
        countdown: countdown,
        alone: alone,
        leaveAt: leaveAt == null ? null : leaveAt! + shift,
        leftAt: leftAt,
        oneTime: oneTime,
        aim: aim,
      );

  /// The snapshot CommitmentRun.snapshot() writes, or null if it can't be read.
  static ReadyRun? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final startAt = value['startAt'];
    final tasks = value['tasks'];
    if (id is! String || name is! String || startAt is! int || tasks is! List) {
      return null;
    }
    final arrived = value['arrivedAt'];
    final endAt = value['endAt'];
    final leaveAt = value['leaveAt'];
    final leftAt = value['leftAt'];
    return ReadyRun(
      id: id,
      name: name,
      startAt: startAt,
      current: value['current'] is String ? value['current'] as String : null,
      done: value['phase'] == 'DONE',
      arrivedAt: arrived is int && arrived > 0 ? arrived : null,
      noGym: value['noGym'] == true,
      endAt: endAt is int && endAt > 0 ? endAt : null,
      countdown: value['countdown'] != false,
      alone: value['alone'] == true,
      leaveAt: leaveAt is int && leaveAt > 0 ? leaveAt : null,
      leftAt: leftAt is int && leftAt > 0 ? leftAt : null,
      oneTime: value['oneTime'] == true,
      aim: ReadyAim.read(value['aim']),
      tasks: [
        for (final t in tasks)
          if (t is Map &&
              t['id'] is String &&
              t['name'] is String &&
              t['minutes'] is int)
            ReadyTask(
              id: t['id'] as String,
              name: t['name'] as String,
              minutes: t['minutes'] as int,
              items: _items(t['items'], t['itemStatus']),
              status: ReadyStatus._read(t['status']),
              earlierAt: switch (t['earlierAt']) {
                final int at when at > 0 && t['status'] == 'done' => at,
                _ => null,
              },
            ),
      ],
    );
  }

  /// The items' names, and their states in the same order.
  static List<ReadyItem> _items(Object? names, Object? statuses) {
    if (names is! List) return const [];
    final states = statuses is List ? statuses : const <Object?>[];
    return [
      for (final (i, name) in names.indexed)
        if (name is String)
          ReadyItem(
            name,
            ReadyStatus._read(i < states.length ? states[i] : null),
          ),
    ];
  }
}

/// A step on the checklist.
enum ReadyAction {
  /// Swipe right on the current item: done, or time to go.
  done,

  /// Swipe left: skipped.
  skip,

  /// Tap a task: it becomes current.
  pick,

  /// Tap "I'm ready" early: it becomes current.
  arrival,

  /// Tap "Head out" early: it becomes current.
  leave,

  /// "I'm heading out" on the banner: the list is over, whatever is still open.
  headOut,

  /// The time moves by some minutes, for this list only (ADR 0046).
  retime,

  /// Swipe a done task left, then Not done: it is open again, and current, its items as they were.
  undo,

  /// A small item is ticked, skipped, or open again.
  itemDone,
  itemSkip,
  itemOpen,

  /// A task is dragged to another place, in this checklist only.
  move,

  /// "Not today", at any point: the checklist is over, what was done stays done (ADR 0038).
  notToday,

  /// Undo on "No gym today" or "On your way": it carries on where it was.
  reopen;

  /// The step that leaves a small item [status].
  static ReadyAction item(ReadyStatus status) => switch (status) {
    ReadyStatus.done => itemDone,
    ReadyStatus.skipped => itemSkip,
    ReadyStatus.open => itemOpen,
  };
}

/// The phone's checklist (a fake in tests).
abstract interface class PhoneReady {
  /// Run [runId]'s checklist, or null when the phone has no such run.
  Future<ReadyRun?> load(String runId);

  /// The checklist that runs now, started and not over, or null (ADR 0045).
  Future<ReadyRun?> running();

  /// Takes one step; answers the checklist after it, or null. [at] is the small item's place in
  /// [taskId], where [taskId] is dragged to, or the minutes [ReadyAction.retime] moves it by. For [ReadyAction.done] and [ReadyAction.skip],
  /// [taskId] is the item it was meant for: nothing happens if another is current by now.
  Future<ReadyRun?> act(
    String runId,
    ReadyAction action, {
    String? taskId,
    int? at,
  });

  /// Starts a list now, with no alarm: [alarm] is AnyTimeThing.alarm's. False when the phone can't.
  Future<bool> begin(Map<String, Object?> alarm);

  /// The app went to the background with the checklist open: it floats over other apps.
  Future<void> float(String runId);

  /// The app is back in front: the floating checklist goes away.
  Future<void> unfloat();
}

/// AlarmsChannel.kt's readyRun and readyAct.
class DevicePhoneReady implements PhoneReady {
  const DevicePhoneReady();

  static const _channel = MethodChannel('build.didi.ankr/alarms');

  @override
  Future<ReadyRun?> load(String runId) => _call('readyRun', {'run': runId});

  @override
  Future<ReadyRun?> running() => _call('readyNow', const {});

  @override
  Future<ReadyRun?> act(
    String runId,
    ReadyAction action, {
    String? taskId,
    int? at,
  }) => _call('readyAct', {
    'run': runId,
    'action': action.name,
    'task': taskId,
    'at': at,
  });

  @override
  Future<bool> begin(Map<String, Object?> alarm) async =>
      await _call('readyBegin', {'alarm': jsonEncode(alarm)}) != null;

  @override
  Future<void> float(String runId) => _send('readyFloat', {'run': runId});

  @override
  Future<void> unfloat() => _send('readyHide', const {});

  Future<void> _send(String method, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Not on a phone (tests, desktop): nothing floats.
    } on PlatformException {
      // The phone refused: the checklist is still in the app.
    }
  }

  Future<ReadyRun?> _call(String method, Map<String, Object?> args) async {
    try {
      final json = await _channel.invokeMethod<String>(method, args);
      return json == null ? null : ReadyRun.fromJson(jsonDecode(json));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
