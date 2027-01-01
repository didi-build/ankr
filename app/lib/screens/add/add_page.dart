// Add wired to the phone (the web's src/app/pages/AddPage.tsx): live viewfinder, then the shutter,
// the photo library or "No photo", then a review, then Save into the outbox.
//
// - The live back camera runs only while the viewfinder shows and the app is in front. Where it
//   can't run (refused, busy, missing), the shutter opens the phone's camera app instead.
// - A photo shows at once from the bytes the camera gave; it is prepared (resized, upright, no
//   metadata) in the background, and Save waits for that.
// - Save puts the log in the outbox, which sends it when it can: Today shows it at once, with or
//   without signal (view/local_logs.dart).
// - "Add photo" and Retake on the review open the viewfinder again for one shot.
// - The review's time starts as the first photo's time (or now, with "No photo") and can be set
//   with the phone's time picker to any earlier time in the same day (view/time_pick.dart). The
//   name, the join offer and the saved screen follow it; photos keep their spacing from it.
// - Within an hour of the last entry, the new photos join it by default (ADR 0011); the chip
//   makes it separate (view/add.dart).
// - The viewfinder has a switch on top, "Food | Gym and more" (ADR 0042): the other side starts, plans
//   or logs a commitment or a routine at any time. It opens on Food every time.
// - After Save, a "saved" moment, then Today by itself (a tap skips the wait). Log food or the Add
//   button asked for from then on opens a new log, never this one's saved moment again.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay, showTimePicker;
import 'package:uuid/uuid.dart';

import '../../add/camera.dart';
import '../../add/photo_prep.dart';
import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/alerts.dart';
import '../../core/day_rules.dart';
import '../../core/local_time.dart';
import '../../core/entry_rules.dart';
import '../../core/routines.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/queries.dart';
import '../../shell/app_shell.dart';
import '../../shell/nav_bar.dart';
import '../../shell/routes.dart';
import '../../theme/rhythm.dart';
import '../../ui/minute_tick.dart';
import '../../ui/toast.dart';
import '../../ui/review_stack.dart';
import '../../view/add.dart';
import '../../view/format.dart';
import '../../view/local_logs.dart';
import '../../view/photos.dart';
import '../../view/time_pick.dart';
import '../../ui/segmented.dart';
import '../../view/any_time.dart';
import '../any_time.dart';
import '../commitment_setup.dart';
import '../ready_now.dart';
import 'gym_and_more.dart';
import 'review.dart';
import 'saved.dart';
import 'viewfinder.dart';

/// What the next photo is for.
sealed class _Pending {
  const _Pending();
}

final class _First extends _Pending {
  const _First();
}

final class _Another extends _Pending {
  const _Another();
}

final class _Retake extends _Pending {
  const _Retake(this.index);
  final int index;
}

/// A photo taken in this Add: shown from [raw] at once, sent as [ready] once prepared.
class _Shot {
  _Shot(this.raw, this.takenAt, this.ready);

  final Uint8List raw;
  final int takenAt;
  final Future<PreparedPhoto> ready;
}

const tookBadly = 'That photo didn’t take. Try again.';
const openedBadly = 'That photo couldn’t be opened. Try another.';
const savedBadly = 'Couldn’t save. Try again.';
const otherDay = 'That’s in a day that has ended. Pick a time from today.';

/// Why the frame is dark, when the live camera isn't showing.
String? cameraNote(CameraState state) => switch (state) {
  CameraUnavailable(problem: CameraProblem.denied) =>
    'Camera access is off for Ankr, so the button opens your camera app.',
  CameraUnavailable(problem: CameraProblem.busy) =>
    'Another app is using the camera, so the button opens your camera app.',
  _ => null,
};

class AddPage extends StatefulWidget {
  const AddPage({super.key});

  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> {
  late AppServices _services;
  AddCamera? _camera;
  late final AppLifecycleListener _life;
  bool _inFront = true;

  var _shots = <_Shot>[];
  bool _noPhoto = false;
  int? _chosenAt;
  _Pending? _capturing;
  bool _shooting = false;
  bool _saving = false;
  bool _joinChoice = true;
  String? _toast;
  ({String title, String next})? _saved;
  Timer? _leave;
  final _note = TextEditingController();

  /// What the review showed last (the day's entries come through the cache), for Save.
  AddReview? _review;

  /// The switch is on "Gym and more".
  bool _more = false;

  /// Nothing taken yet, so the switch shows.
  bool get _starting =>
      _saved == null && _shots.isEmpty && !_noPhoto && _capturing == null;

  bool get _showCamera =>
      _saved == null &&
      !_more &&
      ((_shots.isEmpty && !_noPhoto) || _capturing != null);

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () {
        _inFront = false;
        _syncCamera();
      },
      onShow: () {
        _inFront = true;
        _syncCamera();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services = AppScope.of(context);
    if (_camera == null) {
      _camera = _services.newCamera()..addListener(_cameraChanged);
      _syncCamera();
    }
  }

  void _cameraChanged() {
    if (mounted) setState(() {});
  }

  /// The camera runs only while the viewfinder shows and the app is in front.
  void _syncCamera() {
    final camera = _camera;
    if (camera == null) return;
    if (_showCamera && _inFront && mounted) {
      camera.start().ignore();
    } else {
      camera.stop().ignore();
    }
  }

  void _update(VoidCallback change) {
    setState(change);
    _syncCamera();
    // While an extra photo is being taken, Android's back returns to the review.
    ShellScope.of(context).setBack(_capturing == null ? null : _cancelShot);
  }

  void _cancelShot() => _update(() => _capturing = null);

  @override
  void dispose() {
    _leave?.cancel();
    _life.dispose();
    _camera
      ?..removeListener(_cameraChanged)
      ..stop().ignore()
      ..dispose();
    _note.dispose();
    super.dispose();
  }

  // --- Photos -----------------------------------------------------------------------------------

  /// The shutter: a still from the live camera, or the phone's camera app where there is none.
  Future<void> _shoot() async {
    final next = _capturing ?? const _First();
    final camera = _camera!;
    if (camera.state is! CameraLive) {
      await _fromPicker(_services.picker.fromCameraApp, next);
      return;
    }
    setState(() => _shooting = true);
    Uint8List raw;
    try {
      raw = await camera.capture();
    } on Object {
      if (mounted) setState(() => _toast = tookBadly);
      return;
    } finally {
      if (mounted) setState(() => _shooting = false);
    }
    _add(raw, next);
  }

  Future<void> _choose() =>
      _fromPicker(_services.picker.fromLibrary, _capturing ?? const _First());

  Future<void> _fromPicker(
    Future<Uint8List?> Function() pick,
    _Pending next,
  ) async {
    Uint8List? raw;
    try {
      raw = await _services.running.whilePicking(pick);
    } on Object {
      if (mounted) setState(() => _toast = openedBadly);
      return;
    }
    if (raw != null && mounted) _add(raw, next);
  }

  void _add(Uint8List raw, _Pending next) {
    final now = _services.clock.now();
    final ready = _services.prepare(raw);
    final shot = _Shot(raw, now, ready);
    _update(() {
      _shots = switch (next) {
        _Retake(:final index) when index < _shots.length => [
          for (var i = 0; i < _shots.length; i++)
            i == index ? _Shot(raw, _shots[i].takenAt, ready) : _shots[i],
        ],
        _First() => [shot],
        _ => [..._shots, shot],
      };
      _capturing = null;
      _toast = null;
    });
    // A file that isn't a photo leaves again, with a word why.
    ready.then<void>(
      (_) {},
      onError: (Object _) {
        if (!mounted) return;
        _update(() {
          _shots = [
            for (final s in _shots)
              if (s.raw != raw) s,
          ];
          _toast = openedBadly;
        });
      },
    );
  }

  // --- Review -----------------------------------------------------------------------------------

  int _startedAt() =>
      _chosenAt ?? _shots.firstOrNull?.takenAt ?? _services.clock.now();

  /// The phone's time picker; a pick moves the log's time within today.
  Future<void> _pickTime(int cutoff) async {
    final zone = _services.zone.value;
    final shown = localParts(_startedAt(), zone);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: shown.hour, minute: shown.minute),
    );
    if (picked == null || !mounted) return;
    switch (pickTime(
      picked.hour,
      picked.minute,
      _services.clock.now(),
      zone,
      cutoff,
    )) {
      case Picked(:final at):
        setState(() {
          _chosenAt = at;
          _toast = null;
        });
      case Refused(reason: PickRefused.otherDay):
        setState(() => _toast = otherDay);
      case Refused():
        break;
    }
  }

  // --- Save ---------------------------------------------------------------------------------------

  Future<void> _save(NudgeTiming timing) async {
    final review = _review;
    if (_saving || review == null || (_shots.isEmpty && !_noPhoto)) return;
    setState(() {
      _saving = true;
      _toast = null;
    });
    try {
      final startedAt = _startedAt();
      final zone = _services.zone.value;
      final prepared = await Future.wait([for (final s in _shots) s.ready]);
      // A changed time moves the photos with it, keeping their spacing from the first.
      final shift = _shots.isEmpty ? 0 : startedAt - _shots.first.takenAt;
      final photos = [
        for (var i = 0; i < _shots.length; i++)
          (takenAt: _shots[i].takenAt + shift, jpeg: prepared[i].bytes),
      ];
      final last = review.last;
      if (review.joined && last != null) {
        await _services.outbox.addPhotos(last.id, photos);
      } else {
        final note = _note.text.trim();
        await _services.outbox.saveLog(
          startedAt: startedAt,
          tz: zone,
          note: note.isEmpty ? null : note,
          photos: photos,
        );
      }
      _services.running.ate(startedAt).ignore();
      if (!mounted) return;
      _update(() {
        _saved = savedWords(
          review,
          startedAt: startedAt,
          zone: zone,
          timing: timing,
        );
      });
      ShellScope.of(context).finished();
      _leave = Timer(const Duration(milliseconds: savedScreenMs), _toToday);
    } on Object {
      if (mounted) setState(() => _toast = savedBadly);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toToday() {
    _leave?.cancel();
    if (mounted) ShellScope.of(context).go(AppPage.today);
  }

  // --- Gym and more --------------------------------------------------------------------------------

  static const _food = 'Food';
  static const _gymAndMore = 'Gym and more';

  void _switch(String side) {
    FocusScope.of(context).unfocus();
    if (side == _gymAndMore) {
      _services.cache.prefetch(routinesQuery(_services.api));
      _services.cache.prefetch(
        runsQuery(_services.api, calendarDay(_services)),
      );
    }
    _update(() {
      _more = side == _gymAndMore;
      _toast = null;
    });
  }

  Future<void> _pick(AnyTimeThing thing, ThingToday today) async {
    if (today.runningId case final running?) {
      _toToday();
      _services.readyRun.value = running;
      return;
    }
    if (await openAnyTime(context, _services, thing, planned: today.planned)) {
      _toToday();
    }
  }

  Future<void> _comingUp() async {
    if (await openCommitmentSetup(context, _services, backLabel: 'ADD')) {
      _toToday();
    }
  }

  Future<void> _readyNow(int minutes) async {
    if (await openReadyNow(context, _services, minutes: minutes)) _toToday();
  }

  Widget _moreStep() => ListenableBuilder(
    listenable: Listenable.merge([
      _services.cache,
      _services.outbox,
      _services.zone,
    ]),
    builder: (context, _) => MinuteTick(
      clock: _services.clock,
      builder: (context, now) {
        final routines = routinesNow(_services);
        final runs = runsNow(_services);
        AnyTimeOption option(AnyTimeThing thing, [Commitment? commitment]) {
          final today = thingToday(
            thing,
            commitment: commitment,
            runs: runs,
            day: calendarDay(_services),
            zone: _services.zone.value,
            now: now,
          );
          return (
            name: thing.name,
            line: today.line,
            routine: thing.of == OnceOf.routine,
            onPick: () => _pick(thing, today).ignore(),
          );
        }

        return GymAndMore(
          options: [
            for (final c in routines?.commitments ?? const <Commitment>[])
              // Set just once, it is a day of its own (ADR 0043).
              if (c.date == null) option(AnyTimeThing.commitment(c), c),
            for (final r in routines?.shared ?? const <SharedRoutine>[])
              option(
                AnyTimeThing.routine(r, prepMinutes: prepMinutesIn(routines!)),
              ),
          ],
          onName: (name) => _pick(
            AnyTimeThing.named(name, id: const Uuid().v4()),
            (line: '', runningId: null, planned: null),
          ).ignore(),
          onComing: () => _comingUp().ignore(),
          onReadyNow: readyNowRoutines(routines).isEmpty
              ? null
              : (minutes) => _readyNow(minutes).ignore(),
        );
      },
    ),
  );

  // --- Drawing ------------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final services = _services;
    final camera = _camera!;
    final Widget step;
    if (_saved case final saved?) {
      step = SavedView(
        key: const ValueKey('saved'),
        title: saved.title,
        next: saved.next,
        onTap: _toToday,
      );
    } else if (_starting && _more) {
      step = KeyedSubtree(key: const ValueKey('more'), child: _moreStep());
    } else if (_showCamera) {
      step = MinuteTick(
        key: const ValueKey('viewfinder'),
        clock: services.clock,
        builder: (context, now) {
          final zone = services.zone.value;
          return Viewfinder(
            time: clockTime(now, zone),
            period: period(now, zone),
            dateLabel: dayLabel(dayFor(now, zone, defaultDayCutoffMinutes)),
            live: camera.state is CameraLive ? camera.preview() : null,
            note: cameraNote(camera.state),
            busy: _shooting,
            underSwitch: _starting,
            onCancel: _capturing == null ? null : _cancelShot,
            onTakePhoto: () => _shoot().ignore(),
            onChoosePhoto: () => _choose().ignore(),
            onNoPhoto: () => _update(() {
              _noPhoto = true;
              _chosenAt = services.clock.now();
              _toast = null;
            }),
          );
        },
      );
    } else {
      step = KeyedSubtree(
        key: const ValueKey('review'),
        child: _reviewStep(services),
      );
    }
    return ColoredBox(
      color: RhythmColors.ground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(
              bottom: navBarHeight + MediaQuery.paddingOf(context).bottom,
            ),
            child: _starting
                ? Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          MediaQuery.paddingOf(context).top + 12,
                          16,
                          0,
                        ),
                        child: Segmented(
                          options: const (_food, _gymAndMore),
                          value: _more ? _gymAndMore : _food,
                          onChanged: _switch,
                        ),
                      ),
                      Expanded(child: step),
                    ],
                  )
                : step,
          ),
          if (_toast case final toast?)
            Positioned(
              left: 16,
              right: 16,
              bottom: 100 + MediaQuery.paddingOf(context).bottom,
              child: RhythmToast(message: toast),
            ),
        ],
      ),
    );
  }

  Widget _reviewStep(AppServices services) {
    return ListenableBuilder(
      listenable: Listenable.merge([services.zone, services.outbox]),
      builder: (context, _) => QueryBuilder<SettingsView>(
        cache: services.cache,
        query: settingsQuery(services.api),
        builder: (context, settings) {
          final known = settings is Ready<SettingsView> ? settings.data : null;
          final cutoff = known?.dayCutoffMinutes ?? defaultDayCutoffMinutes;
          final timing = nudgeTiming(known?.alerts ?? defaultAlerts);
          final zone = services.zone.value;
          final startedAt = _startedAt();
          return QueryBuilder<DayView>(
            cache: services.cache,
            query: dayQuery(services.api, dayFor(startedAt, zone, cutoff)),
            builder: (context, loaded) {
              final day = switch (loaded) {
                Ready(:final data) => withLocalLogs(
                  data,
                  local: services.outbox.local,
                  zone: zone,
                  cutoffMinutes: cutoff,
                ),
                _ => null,
              };
              final review = _review = reviewFor(
                day: day,
                startedAt: startedAt,
                hasPhotos: _shots.isNotEmpty,
                joinChoice: _joinChoice,
                zone: zone,
                cutoffMinutes: cutoff,
              );
              final last = review.last;
              final joined = review.joined && last != null;
              final earlier = joined
                  ? [
                      for (final (i, p) in last.photos.indexed)
                        ReviewPhoto(
                          photoOf(p, i),
                          tag: clockTime(last.startedAt, last.tz),
                          earlier: true,
                        ),
                    ]
                  : const <ReviewPhoto>[];
              return AddReviewView(
                name: review.name.label,
                stamp: clockWithPeriod(startedAt, zone),
                photos: [
                  ...earlier,
                  for (final s in _shots)
                    ReviewPhoto(
                      PhotoLook(bytes: s.raw),
                      tag: joined ? 'NEW' : null,
                    ),
                ],
                note: _note,
                saving: _saving,
                recent: review.offer && last != null
                    ? (
                        time: clockTime(last.startedAt, last.tz),
                        name: last.name.label,
                        joined: review.joined,
                      )
                    : null,
                joinedNote: joined ? last.note : null,
                onTime: () => _pickTime(cutoff).ignore(),
                onToggleJoin: () => setState(() => _joinChoice = !_joinChoice),
                onRetake: (index) {
                  final own = index - earlier.length;
                  if (own >= 0) _update(() => _capturing = _Retake(own));
                },
                onAddPhoto: () => _update(() => _capturing = const _Another()),
                onSave: () => _save(timing).ignore(),
              );
            },
          );
        },
      ),
    );
  }
}
