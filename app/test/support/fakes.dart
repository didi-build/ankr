// Fakes for the sign-in seam: the phone's account sheet and the Worker's /api/auth/app routes.

import 'dart:convert';

import 'package:ankr/core/routines.dart';
import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/alarms/speed_meter.dart';
import 'package:ankr/auth/auth_client.dart';
import 'package:ankr/auth/credentials.dart';
import 'package:ankr/update/phone_updates.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The account sheet, answering from fields; a [CredentialProblem] makes the call fail with it.
class FakeCredentials implements Credentials {
  Object google = 'google-id-token';
  Object passkey = '{"id":"cred"}';
  Object created = '{"id":"new"}';
  final calls = <String>[];

  String _answer(String call, Object value) {
    calls.add(call);
    if (value is CredentialProblem) throw CredentialException(value);
    return value as String;
  }

  @override
  Future<String> googleIdToken({
    required String clientId,
    required String nonce,
  }) async => _answer('google $clientId $nonce', google);

  @override
  Future<String> getPasskey(String requestJson, {bool silent = false}) async =>
      _answer(silent ? 'getPasskey silent' : 'getPasskey', passkey);

  @override
  Future<String> createPasskey(String requestJson) async =>
      _answer('createPasskey', created);
}

/// The Worker: each route answers `routes['METHOD path']` or else `routes[path]` (a JSON body, bytes,
/// or a `(status, body)` record), with `headers[path]` if any.
class FakeServer {
  final routes = <String, Object>{
    '/api/auth/app/google/options': {
      'clientId': 'web-client',
      'nonce': 'n1',
      'flow': 'f-g',
    },
    '/api/auth/app/google': {'token': 'tok-google', 'hasPasskey': false},
    '/api/auth/app/passkey/login/options': {
      'options': {'challenge': 'c'},
      'flow': 'f-l',
    },
    '/api/auth/app/passkey/login/verify': {'token': 'tok-passkey'},
    '/api/auth/app/passkey/register/options': {
      'options': {'challenge': 'r'},
      'flow': 'f-r',
    },
    '/api/auth/app/passkey/register/verify': {'registered': true},
    '/api/auth/sign-out': {'signedIn': false},
  };
  final headers = <String, Map<String, String>>{};
  final requests = <http.Request>[];
  bool offline = false;

  late final client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('no network');
    final route =
        routes['${request.method} ${request.url.path}'] ??
        routes[request.url.path];
    if (route == null) return http.Response('{"error":"not_found"}', 404);
    final (status, body) = route is (int, Object) ? route : (200, route);
    final extra = headers[request.url.path] ?? const <String, String>{};
    if (body is List<int>) {
      return http.Response.bytes(body, status, headers: extra);
    }
    return http.Response(jsonEncode(body), status, headers: extra);
  });

  AuthClient get auth => AuthClient(client, Uri.parse('https://ankr.test'));

  Map<String, dynamic> bodyOf(String path) =>
      jsonDecode(requests.lastWhere((r) => r.url.path == path).body)
          as Map<String, dynamic>;
}

/// The phone's alarms, as My rhythm and the Account sheet ask them (AlarmsChannel.kt).
class FakePhoneAlarms implements PhoneAlarms {
  FakePhoneAlarms({this.allowed, this.appVersion});

  /// What Android allows; null plays "not on a phone".
  PhonePerms? allowed;
  String? appVersion;
  final asked = <PhonePermission>[];
  int testNudges = 0;
  final testCommitments = <Map<String, Object?>>[];
  int devLogs = 0;

  @override
  Future<PhonePerms?> perms() async => allowed;

  @override
  Future<void> ask(PhonePermission permission) async => asked.add(permission);

  @override
  Future<void> testNudge() async => testNudges++;

  @override
  Future<void> testCommitment(Map<String, Object?> alarm) async =>
      testCommitments.add(alarm);

  @override
  Future<void> openDevLog() async => devLogs++;

  @override
  Future<String?> version() async => appVersion;

  int opens = 0;
  final reported = <FrameStats>[];

  @override
  Future<void> opened() async => opens++;

  @override
  Future<void> frames(FrameStats stats) async => reported.add(stats);

  /// Each kind's sound name; null plays "not on a phone".
  Map<AlarmSoundKind, String>? soundNames;
  final picked = <AlarmSoundKind>[];

  @override
  Future<Map<AlarmSoundKind, String>?> sounds() async => soundNames;

  @override
  Future<void> pickSound(AlarmSoundKind kind) async => picked.add(kind);
}

/// The phone's get-ready checklist (CommitmentRun.java), played in Dart: the same steps, in
/// memory. [steps] records what the app sent.
class FakePhoneReady implements PhoneReady {
  FakePhoneReady(this.run);

  ReadyRun? run;
  final steps = <String>[];

  /// The lists started by hand, as the phone gets them (ADR 0042).
  final begun = <Map<String, Object?>>[];

  @override
  Future<bool> begin(Map<String, Object?> alarm) async {
    begun.add(alarm);
    final once = alarm['once']! as Map;
    run = ReadyRun(
      id: alarm['runId']! as String,
      name: alarm['name']! as String,
      startAt: alarm['startAt']! as int,
      tasks: [
        for (final t in (alarm['tasks']! as List).cast<Map<String, Object?>>())
          ReadyTask(
            id: t['id']! as String,
            name: t['name']! as String,
            minutes: t['minutes']! as int,
            status: t['doneAt'] != null
                ? ReadyStatus.done
                : t['leftOut'] == true
                ? ReadyStatus.skipped
                : ReadyStatus.open,
            earlierAt: t['doneAt'] as int?,
          ),
      ],
      current:
          (alarm['tasks']! as List)
              .cast<Map<String, Object?>>()
              .where((t) => t['doneAt'] == null && t['leftOut'] != true)
              .map((t) => t['id']! as String)
              .firstOrNull ??
          (alarm['leaveAt'] == null ? arrival : leave),
      done: false,
      countdown: once['timed'] == true,
      alone: once['of'] == 'routine' && once['aim'] == null,
      leaveAt: alarm['leaveAt'] as int?,
      aim: ReadyAim.read(once['aim']),
    );
    return true;
  }

  /// The run floating over other apps, or null.
  String? floating;

  @override
  Future<void> float(String runId) async => floating = runId;

  @override
  Future<void> unfloat() async => floating = null;

  @override
  Future<ReadyRun?> load(String runId) async => run?.id == runId ? run : null;

  @override
  Future<ReadyRun?> running() async => (run?.done ?? true) ? null : run;

  @override
  Future<ReadyRun?> eat(
    String runId,
    EatWay way, {
    required String name,
    required int minutes,
  }) async {
    final r = run!;
    steps.add('eat ${way.name} $name $minutes');
    final step = ReadyTask(
      id: way == EatWay.before ? eatStepId : packStepId,
      name: name,
      minutes: minutes,
      status: ReadyStatus.open,
    );
    final rest = r.tasks.where((t) => !isFoodStep(t.id)).toList();
    final open = rest.indexWhere((t) => t.open);
    final tasks = switch (way) {
      EatWay.before => [
        ...rest.take(open < 0 ? rest.length : open),
        step,
        ...rest.skip(open < 0 ? rest.length : open),
      ],
      EatWay.bring => [...rest, step],
      EatWay.later => rest,
    };
    return run = _withTasks(r, tasks);
  }

  @override
  Future<ReadyRun?> ate(int minutesAgo) async {
    final r = run;
    if (r == null || !r.tasks.any((t) => t.toLog)) return null;
    steps.add('ate $minutesAgo');
    return run = _withTasks(r, [
      for (final t in r.tasks)
        t.toLog
            ? ReadyTask(
                id: t.id,
                name: t.name,
                minutes: t.minutes,
                status: ReadyStatus.open,
                loggedAt: r.startAt - 60 * 60000,
              )
            : t,
    ]);
  }

  @override
  Future<ReadyRun?> add(
    String runId, {
    required String name,
    required int minutes,
  }) async {
    final r = run!;
    steps.add('add $name $minutes');
    final step = ReadyTask(
      id: 'added-${steps.length}',
      name: name,
      minutes: minutes,
      status: ReadyStatus.open,
    );
    final out = r.tasks.indexWhere((t) => t.id == 'out' && t.open);
    return run = _withTasks(
      r,
      [...r.tasks]..insert(out < 0 ? r.tasks.length : out, step),
    );
  }

  static ReadyRun _withTasks(ReadyRun r, List<ReadyTask> tasks) => ReadyRun(
    id: r.id,
    name: r.name,
    startAt: r.startAt,
    startedAt: r.startedAt,
    tasks: tasks,
    current:
        tasks.where((t) => t.open).firstOrNull?.id ?? _lastOn(r.leaveAt, r.aim),
    done: r.done,
    endAt: r.endAt,
    countdown: r.countdown,
    alone: r.alone,
    leaveAt: r.leaveAt,
    oneTime: r.oneTime,
    aim: r.aim,
    waiting: r.waiting,
  );

  @override
  Future<ReadyRun?> act(
    String runId,
    ReadyAction action, {
    String? taskId,
    int? at,
  }) async {
    final r = run;
    if (r == null || r.id != runId) return null;
    final swipe = action == ReadyAction.done || action == ReadyAction.skip;
    steps.add([action.name, if (!swipe) ?taskId, ?at].join(' '));
    if (swipe && taskId != null && taskId != r.current) return r;
    final tasks = [...r.tasks];
    var current = r.current;
    var done = r.done;
    int? arrivedAt = r.arrivedAt;
    var noGym = r.noGym;
    var leftAt = r.leftAt;
    var waiting = r.waiting;
    ReadyTask with_(ReadyTask t, ReadyStatus s, [List<ReadyItem>? items]) =>
        ReadyTask(
          id: t.id,
          name: t.name,
          minutes: t.minutes,
          status: s,
          items: items ?? t.items,
        );
    String? next() =>
        tasks.where((t) => t.open).firstOrNull?.id ?? _lastOn(r.leaveAt, r.aim);
    void left(int at) {
      leftAt = at;
      done = true;
      current = null;
    }

    switch (action) {
      case ReadyAction.start:
        waiting = false;
      case ReadyAction.done || ReadyAction.skip:
        if (current == arrival) {
          if (action == ReadyAction.skip) return r;
          done = true;
          arrivedAt = r.startAt - 16 * 60000;
          current = null;
        } else if (current == leave) {
          if (action == ReadyAction.skip) return r;
          left(r.leaveAt! - 2 * 60000);
        } else {
          final i = tasks.indexWhere((t) => t.id == current);
          if (action == ReadyAction.done && tasks[i].items.any((x) => x.open)) {
            return r;
          }
          tasks[i] = with_(
            tasks[i],
            action == ReadyAction.done ? ReadyStatus.done : ReadyStatus.skipped,
          );
          if (action == ReadyAction.done) waiting = false;
          current = next();
          if (current == null) left(r.startAt - 12 * 60000);
        }
      case ReadyAction.pick:
        final i = tasks.indexWhere((t) => t.id == taskId);
        final picked = with_(tasks.removeAt(i), ReadyStatus.open);
        final before = tasks.indexWhere((t) => t.id == current);
        tasks.insert(before < 0 ? tasks.length : before, picked);
        current = picked.id;
      case ReadyAction.arrival:
        current = arrival;
      case ReadyAction.undo:
        final i = tasks.indexWhere((t) => t.id == taskId);
        tasks[i] = with_(tasks[i], ReadyStatus.open);
        current = taskId;
      case ReadyAction.notToday:
        done = true;
        noGym = true;
        current = null;
      case ReadyAction.reopen:
        done = false;
        noGym = false;
        if (leftAt != null && r.leaveAt == null) {
          tasks.last = with_(tasks.last, ReadyStatus.open);
        }
        leftAt = null;
        current = next();
      case ReadyAction.leave:
        current = leave;
      case ReadyAction.headOut:
        left(r.leaveAt! - 2 * 60000);
      case ReadyAction.retime:
        return run = r.retimed(at!);
      case ReadyAction.move:
        return run = r.moved(taskId!, at!);
      case ReadyAction.itemDone || ReadyAction.itemSkip || ReadyAction.itemOpen:
        final i = tasks.indexWhere((t) => t.id == taskId);
        tasks[i] = with_(tasks[i], tasks[i].status, [
          for (final (n, x) in tasks[i].items.indexed)
            n != at
                ? x
                : ReadyItem(x.name, switch (action) {
                    ReadyAction.itemDone => ReadyStatus.done,
                    ReadyAction.itemSkip => ReadyStatus.skipped,
                    _ => ReadyStatus.open,
                  }),
        ]);
    }
    return run = ReadyRun(
      id: r.id,
      name: r.name,
      startAt: r.startAt,
      tasks: tasks,
      current: current,
      done: done,
      startedAt: r.startedAt,
      arrivedAt: arrivedAt,
      noGym: noGym,
      endAt: r.endAt,
      countdown: r.countdown,
      alone: r.alone,
      leaveAt: r.leaveAt,
      leftAt: leftAt,
      oneTime: r.oneTime,
      aim: r.aim,
      waiting: waiting,
    );
  }
}

/// What comes after the tasks (CommitmentRun.current): nothing without a trip.
String? _lastOn(int? leaveAt, ReadyAim? aim) => leaveAt != null
    ? leave
    : aim == ReadyAim.ready
    ? arrival
    : null;

/// A gym checklist as the phone hands it over: [statuses] and small [items] per task, the
/// current one the first open.
ReadyRun gymRun({
  required int startAt,
  Map<String, ReadyStatus> statuses = const {},
  Map<String, List<ReadyItem>> items = const {},
  String? current,
  int? endAt,
  int? leaveAt,
  int? leftAt,
  bool oneTime = false,
  ReadyAim? aim,
  bool waiting = false,
}) {
  const plan = [
    ('teeth', 'Brush my teeth', 3),
    ('clothes', 'Put on gym clothes', 5),
    ('water', 'Fill my water bottle', 2),
    ('bag', 'Pack my gym bag', 5),
    ('out', 'Head out to the gym', 10),
  ];
  final tasks = [
    for (final (id, name, minutes) in plan)
      ReadyTask(
        id: id,
        name: name,
        minutes: minutes,
        status: statuses[id] ?? ReadyStatus.open,
        items: items[id] ?? const [],
      ),
  ];
  return ReadyRun(
    id: 'r1',
    name: oneTime ? 'Movie' : 'Gym',
    startAt: startAt,
    endAt: endAt,
    leaveAt: leaveAt,
    leftAt: leftAt,
    oneTime: oneTime,
    aim: aim,
    waiting: waiting,
    tasks: tasks,
    current:
        current ??
        (leftAt != null
            ? null
            : tasks.where((t) => t.open).firstOrNull?.id ??
                  _lastOn(leaveAt, aim)),
    done: leftAt != null,
  );
}

/// The starter settings without the starter routine: the gym's five tasks are all its own.
Routines get ownTasksOnly =>
    syncShared(defaultRoutines.copyWith(shared: const []));

/// Where the updater reads GitHub's releases, for [FakeServer.routes].
const releasesPath = '/repos/didi-build/ankr/releases';

/// One of GitHub's releases as CI publishes them: the test app's APK, then Ankr's.
Map<String, Object> release(int build, {int bytes = 1000}) => {
  'tag_name': 'flutter-next-$build',
  'name': 'Ankr 0.30.$build',
  'assets': [
    for (final name in ['ankr-next.apk', 'ankr.apk'])
      {
        'name': name,
        'size': bytes,
        'browser_download_url':
            'https://github.com/didi-build/ankr/releases/download/flutter-next-$build/$name',
      },
  ],
};

/// The phone's side of app updates (UpdatesChannel.kt).
class FakePhoneUpdates implements PhoneUpdates {
  FakePhoneUpdates({this.build});

  /// The installed build; null plays a build that doesn't update itself.
  int? build;

  /// The APKs Android's installer was opened with.
  final opened = <String>[];

  @override
  Future<InstalledApp?> installed() async => switch (build) {
    null => null,
    final build => (build: build, folder: '/updates'),
  };

  @override
  Future<void> install(String path) async => opened.add(path);
}
