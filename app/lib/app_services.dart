// The app's long-lived parts, made once at open and handed to the screens: sign-in, the API client,
// the data cache with its copy on the phone, the photos kept on the phone, and the outbox of logs
// not yet sent. Signing out, or a 401 from any request, forgets the token, every kept answer and
// every kept photo; the outbox keeps its logs and
// sends them after the next sign-in, so nothing saved is lost. Deleting the account forgets the
// outbox too.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import 'add/camera.dart';
import 'alarms/alarm_planner.dart';
import 'alarms/phone_alarms.dart';
import 'alarms/phone_ready.dart';
import 'alarms/phone_runs.dart';
import 'alarms/running_list.dart';
import 'alarms/routine_planner.dart';
import 'alarms/speed_meter.dart';
import 'links/app_links.dart';
import 'add/photo_picker.dart';
import 'add/photo_prep.dart';
import 'auth/auth_client.dart';
import 'auth/credentials.dart';
import 'auth/sign_in.dart';
import 'auth/token_store.dart';
import 'core/local_time.dart';
import 'core/types.dart';
import 'data/api.dart';
import 'data/data_cache.dart';
import 'data/database.dart';
import 'data/log_edits.dart';
import 'data/outbox.dart';
import 'data/photo_store.dart';
import 'data/today_planner.dart';
import 'device.dart';
import 'home_widget/widget_planner.dart';
import 'startup_log.dart';
import 'update/apk_downloads.dart';
import 'update/app_updater.dart';
import 'update/phone_updates.dart';

class AppServices {
  AppServices({
    required http.Client client,
    required Uri baseUrl,
    required Credentials credentials,
    required TokenStore tokens,
    AnswerStore? answers,
    OutboxStore? outboxStore,
    PhotoFiles? photoFiles,
    String zone = 'UTC',
    this.zoneSource,
    this.clock = const SystemClock(),
    this.newCamera = DeviceCamera.new,
    this.picker = const DevicePhotoPicker(),
    this.prepare = preparePhoto,
    this.saveDownload = phoneSaveDownload,
    this.openUrl = phoneOpenUrl,
    NudgeSink nudgeSink = phoneNudgeSink,
    PhoneSink widgetSink = phoneWidgetSink,
    PhoneSink routineSink = phoneRoutineSink,
    this.takeLink = phoneTakeLink,
    this.listenLinks = listenForPhoneLinks,
    this.phoneAlarms = const DevicePhoneAlarms(),
    PhoneRuns phoneRuns = const DevicePhoneRuns(),
    this.phoneReady = const DevicePhoneReady(),
    PhoneUpdates phoneUpdates = const DevicePhoneUpdates(),
    FetchApk? fetchApk,
  }) : zone = ValueNotifier(zone),
       signIn = SignInFlow(
         client: AuthClient(client, baseUrl),
         credentials: credentials,
         tokens: tokens,
       ),
       cache = DataCache(store: answers, clock: clock),
       updater = AppUpdater(
         client: client,
         phone: phoneUpdates,
         clock: clock,
         fetchApk: fetchApk,
       ) {
    initTimeZones();
    api = AnkrApi(
      client: client,
      baseUrl: baseUrl,
      token: () async => signIn.token,
      onSignedOut: () {
        if (signIn.step == SignInStep.signedIn) signIn.sessionEnded();
        cache.clear();
        photos.clear();
      },
    );
    photos = PhotoStore(fetch: api.getBytes, files: photoFiles);
    outbox = Outbox(
      store: outboxStore ?? MemoryOutboxStore(),
      transport: api,
      clock: clock,
      onSent: cache.invalidateAll,
    );
    edits = LogEdits(outbox: outbox, photos: photos);
    signIn.addListener(_signInChanged);
    alarms = AlarmPlanner(
      cache: cache,
      api: api,
      outbox: outbox,
      zone: this.zone,
      signIn: signIn,
      clock: clock,
      sink: nudgeSink,
    );
    homeWidget = WidgetPlanner(
      cache: cache,
      api: api,
      outbox: outbox,
      zone: this.zone,
      signIn: signIn,
      clock: clock,
      sink: widgetSink,
    );
    routineAlarms = RoutinePlanner(
      cache: cache,
      api: api,
      outbox: outbox,
      zone: this.zone,
      signIn: signIn,
      clock: clock,
      sink: routineSink,
    );
    runInbox = PhoneRunInbox(phone: phoneRuns, outbox: outbox);
    running = RunningList(
      phone: phoneReady,
      clock: clock,
      onStep: () => runInbox.pull().ignore(),
    );
  }

  SignInStep? _lastStep;

  /// Signing in (again) sends what waited in the outbox, with the mornings the phone kept.
  void _signInChanged() {
    final step = signIn.step;
    if (step == SignInStep.signedIn && _lastStep != SignInStep.signedIn) {
      _sendRuns().ignore();
    }
    _lastStep = step;
  }

  /// The phone's real parts: Android's account sheet, encrypted storage and SQLite.
  static Future<AppServices> open(Uri baseUrl) async {
    initTimeZones();
    startupStep('time zones loaded');
    final Database db = await openAnkrDatabaseOrFresh(
      path: await _databasePath(),
      note: startupStep,
    );
    startupStep('database open');
    final zone = await _readZone(phoneTimeZone) ?? 'UTC';
    startupStep('zone read');
    return AppServices(
      zone: zone,
      zoneSource: phoneTimeZone,
      client: http.Client(),
      baseUrl: baseUrl,
      credentials: const PlatformCredentials(),
      tokens: const SecureTokenStore(),
      answers: SqliteAnswerStore(db),
      outboxStore: SqliteOutboxStore(db),
      photoFiles: DirPhotoFiles(
        Directory('${File(db.path).parent.path}/photos'),
      ),
    );
  }

  final SignInFlow signIn;
  final DataCache cache;

  /// The phone's time zone (IANA), which Today and Days read times in.
  final ValueNotifier<String> zone;

  /// Reads the phone's zone again (null in tests: the zone stays as given).
  final ZoneSource? zoneSource;
  final Clock clock;
  late final AnkrApi api;
  late final Outbox outbox;
  late final PhotoStore photos;

  /// Changing and deleting what was logged, with Undo (ADR 0040).
  late final LogEdits edits;

  /// What My rhythm and the Account sheet ask of the phone's alarms (a fake in tests).
  final PhoneAlarms phoneAlarms;

  /// Keeps the phone's nudge alarms in step with the day, the logs and My rhythm.
  late final AlarmPlanner alarms;

  /// Keeps the home screen widget in step with the day and the logs.
  late final WidgetPlanner homeWidget;

  /// Keeps the wake alarm and commitment alarms in step with Settings (ADR 0031).
  late final RoutinePlanner routineAlarms;

  /// The mornings the phone's alarms kept, taken into the outbox (ADR 0031).
  late final PhoneRunInbox runInbox;

  /// Finds, downloads and installs newer builds of Ankr (ADR 0034).
  final AppUpdater updater;

  /// The get-ready checklists the phone keeps (ADR 0031; a fake in tests).
  final PhoneReady phoneReady;

  /// The get-ready list running now, for the small header over every screen (ADR 0045).
  late final RunningList running;

  /// The run whose get-ready checklist shows in full over the app, or null.
  final readyRun = ValueNotifier<String?>(null);

  /// Counts the links that asked for a checklist: one already open is read again.
  final readyAsked = ValueNotifier<int>(0);

  /// Sends the outbox, and takes in the phone's kept mornings (each one saved sends again).
  Future<void> _sendRuns() async {
    outbox.flush().ignore();
    await runInbox.pull();
  }

  /// Add's live camera, made each time the viewfinder opens (a fake in tests).
  final AddCamera Function() newCamera;

  /// The photo library and the phone's camera app.
  final PhotoPicker picker;

  /// Gets a photo ready to queue (resized, upright, no metadata), off the main isolate.
  final Future<PreparedPhoto> Function(Uint8List raw) prepare;

  /// Export my data's zip into the phone's Downloads.
  final SaveDownload saveDownload;

  /// The Privacy page, in the phone's browser.
  final OpenUrl openUrl;

  /// Reads what the phone kept, then decides sign-in (which sends the outbox). Call once at open.
  Future<void> start() async {
    await cache.restore();
    startupStep('cache restored');
    await outbox.restore();
    startupStep('outbox restored');
    listenLinks(() => pullLink().ignore());
    await pullLink();
    await signIn.start();
    startupStep('sign-in checked: ${signIn.step.name}');
    alarms.start();
    homeWidget.start();
    routineAlarms.start();
    updater.start().ignore();
  }

  /// Pages a nudge asked for, waiting for the shell (lib/links/app_links.dart).
  final links = AppLinkInbox();

  /// Takes the link the phone was opened with (LinksChannel.kt; a fake in tests).
  final LinkSource takeLink;

  /// Hears of each new link while the app runs.
  final void Function(VoidCallback onChanged) listenLinks;

  /// Moves the phone's waiting link, if any, to [links].
  Future<void> pullLink() async {
    final uri = await takeLink();
    final link = uri == null ? null : parseAppLink(uri);
    if (link != null) links.put(link);
  }

  /// The shell opened [link]: Going to bed closes its day, through the outbox so it works offline.
  void linkOpened(AppLink link) {
    final day = link.bedDay;
    if (day != null) outbox.closeDay(day).ignore();
    final run = link.readyRun;
    if (run != null) {
      // The shell may take the link while it builds: show the checklist just after.
      scheduleMicrotask(() {
        readyRun.value = run;
        readyAsked.value++;
      });
      // Start was pressed on the phone: take that step into the outbox now.
      runInbox.pull().ignore();
    } else {
      // Another page was asked for (Log food): an open checklist shrinks out of its way.
      scheduleMicrotask(() => readyRun.value = null);
    }
  }

  bool get signedIn => signIn.step == SignInStep.signedIn;

  /// The app came back to the screen: send what waits, and refresh what screens show.
  /// Frames drawn since the app opened (the Developer log's speed readout).
  final speed = SpeedMeter();

  /// The first screen is in view after the splash: the phone notes the open time.
  void firstScreenShown() {
    startupStep('first screen shown');
    phoneAlarms.opened().ignore();
  }

  /// The app left the screen: a delete still waiting for its Undo goes now, and the phone gets
  /// the frame counts for the Developer log.
  void paused() {
    edits.settle().ignore();
    phoneAlarms.frames(speed.stats).ignore();
  }

  void resumed() {
    _refreshZone().ignore();
    updater.resumed();
    if (signIn.step != SignInStep.signedIn) return;
    _sendRuns().ignore();
    cache.invalidateAll();
  }

  /// A trip across zones shows up on the next return to the app.
  Future<void> _refreshZone() async {
    final read = zoneSource;
    if (read == null) return;
    final now = await _readZone(read);
    if (now != null) zone.value = now;
  }

  /// Where ankr.db lives, from the phone; null (sqflite's own answer) if it can't say.
  static Future<String?> _databasePath() async {
    try {
      return await phoneDatabasePath().timeout(const Duration(seconds: 3));
    } on Object {
      return null;
    }
  }

  /// The phone's zone, or null if it can't say within 3 s (opening must not wait on it; it is
  /// read again whenever the app comes back).
  static Future<String?> _readZone(ZoneSource read) async {
    try {
      return await read().timeout(const Duration(seconds: 3));
    } on Object {
      return null;
    }
  }

  /// Sign out: the server session, the token and every kept answer.
  Future<void> signOut() async {
    await edits.settle();
    await signIn.signOut();
    await cache.clear();
    await photos.clear();
  }

  /// Pull to refresh: sends what waits in the outbox and asks the server again for every answer
  /// on screen. Settles once those answers are in (or failed).
  Future<void> refresh() async {
    outbox.flush().ignore();
    cache.invalidateAll();
    // The screens start their requests on the next frame.
    await Future<void>.delayed(Duration.zero);
    await cache.whenIdle();
  }

  /// Delete account: everything on the server, then everything this phone kept for it, unsent
  /// logs too. A failure leaves the phone signed in, to try again.
  Future<void> deleteAccount() async {
    await api.deleteAccount();
    edits.undo();
    await outbox.clear();
    await signIn.sessionEnded();
    await cache.clear();
    await photos.clear();
  }
}
