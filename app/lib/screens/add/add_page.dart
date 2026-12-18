// Add wired to the phone (the web's src/app/pages/AddPage.tsx): live viewfinder, then the shutter,
// the photo library or "No photo", then a review, then Save into the outbox.
//
// - The live back camera runs only while the viewfinder shows and the app is in front. Where it
//   can't run (refused, busy, missing), the shutter opens the phone's camera app instead.
// - A photo shows at once from the bytes the camera gave; it is prepared (resized, upright, no
//   metadata) in the background, and Save waits for that.
// - Save puts the log in the outbox, which sends it when it can: Today shows it at once, with or
//   without signal (view/local_logs.dart).
// - "Add photo" and a tap on a photo (retake) on the review open the viewfinder again for one shot.
//
// The review here is the plain first version; the next change ports the full one (photo stack,
// time picker, join the last entry) and the "saved" screen.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../../add/camera.dart';
import '../../add/photo_prep.dart';
import '../../app_scope.dart';
import '../../app_services.dart';
import '../../core/day_rules.dart';
import '../../core/entry_rules.dart';
import '../../core/types.dart';
import '../../data/load.dart';
import '../../data/models.dart';
import '../../data/queries.dart';
import '../../shell/app_shell.dart';
import '../../shell/nav_bar.dart';
import '../../shell/routes.dart';
import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/minute_tick.dart';
import '../../ui/orbit_button.dart';
import '../../ui/photo.dart';
import '../../ui/press.dart';
import '../../ui/toast.dart';
import '../../view/format.dart';
import '../../view/local_logs.dart';
import '../../view/photos.dart';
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
  String? _toast;
  final _note = TextEditingController();

  bool get _showCamera => (_shots.isEmpty && !_noPhoto) || _capturing != null;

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
      raw = await pick();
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

  // --- Save ---------------------------------------------------------------------------------------

  int _startedAt() =>
      _chosenAt ?? _shots.firstOrNull?.takenAt ?? _services.clock.now();

  Future<void> _save() async {
    if (_saving || (_shots.isEmpty && !_noPhoto)) return;
    setState(() {
      _saving = true;
      _toast = null;
    });
    try {
      final startedAt = _startedAt();
      final prepared = await Future.wait([for (final s in _shots) s.ready]);
      // A changed time moves the photos with it, keeping their spacing from the first.
      final shift = _shots.isEmpty ? 0 : startedAt - _shots.first.takenAt;
      final note = _note.text.trim();
      await _services.outbox.saveLog(
        startedAt: startedAt,
        tz: _services.zone.value,
        note: note.isEmpty ? null : note,
        photos: [
          for (var i = 0; i < _shots.length; i++)
            (takenAt: _shots[i].takenAt + shift, jpeg: prepared[i].bytes),
        ],
      );
      if (mounted) ShellScope.of(context).go(AppPage.today);
    } on Object {
      if (mounted) setState(() => _toast = savedBadly);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- Drawing ------------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final services = _services;
    final camera = _camera!;
    final Widget step;
    if (_showCamera) {
      step = MinuteTick(
        clock: services.clock,
        builder: (context, now) {
          final zone = services.zone.value;
          return Viewfinder(
            key: const ValueKey('viewfinder'),
            time: clockTime(now, zone),
            period: period(now, zone),
            dateLabel: dayLabel(dayFor(now, zone, defaultDayCutoffMinutes)),
            live: camera.state is CameraLive ? camera.preview() : null,
            note: cameraNote(camera.state),
            busy: _shooting,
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
      step = _review(services);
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
            child: step,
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

  /// The plain review: name, time, photos, note, Save.
  Widget _review(AppServices services) {
    return ListenableBuilder(
      listenable: Listenable.merge([services.zone, services.outbox]),
      builder: (context, _) => QueryBuilder<SettingsView>(
        cache: services.cache,
        query: settingsQuery(services.api),
        builder: (context, settings) {
          final cutoff = settings is Ready<SettingsView>
              ? settings.data.dayCutoffMinutes
              : defaultDayCutoffMinutes;
          final zone = services.zone.value;
          final startedAt = _startedAt();
          final day = dayFor(startedAt, zone, cutoff);
          return QueryBuilder<DayView>(
            cache: services.cache,
            query: dayQuery(services.api, day),
            builder: (context, loaded) {
              final known = switch (loaded) {
                Ready(:final data) => withLocalLogs(
                  data,
                  local: [
                    ...services.outbox.delivered,
                    ...services.outbox.items,
                  ],
                  zone: zone,
                  cutoffMinutes: cutoff,
                ).entries,
                _ => const <DayEntryView>[],
              };
              final name = nameEntries([
                ...known,
                _NewEntry(startedAt, zone),
              ], cutoff).last;
              return _Review(
                name: name.label,
                stamp: clockWithPeriod(startedAt, zone),
                photos: [for (final s in _shots) s.raw],
                note: _note,
                saving: _saving,
                onRetake: (i) => _update(() => _capturing = _Retake(i)),
                onAddPhoto: () => _update(() => _capturing = const _Another()),
                onSave: () => _save().ignore(),
              );
            },
          );
        },
      ),
    );
  }
}

/// The log being made, for naming it among the day's others.
class _NewEntry implements TimedEntry {
  const _NewEntry(this.startedAt, this.tz);

  @override
  String get id => '\u{10FFFF}';
  @override
  final int startedAt;
  @override
  final String tz;
}

class _Review extends StatelessWidget {
  const _Review({
    required this.name,
    required this.stamp,
    required this.photos,
    required this.note,
    required this.saving,
    required this.onRetake,
    required this.onAddPhoto,
    required this.onSave,
  });

  final String name;
  final String stamp;
  final List<Uint8List> photos;
  final TextEditingController note;
  final bool saving;
  final ValueChanged<int> onRetake;
  final VoidCallback onAddPhoto;
  final VoidCallback onSave;

  static const _tile = 96.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, top + 54, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: RhythmType.headline),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  text: 'at ',
                  children: [
                    TextSpan(
                      text: stamp,
                      style: const TextStyle(color: RhythmColors.ink),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 18 * -0.01,
                  color: RhythmColors.inkMuted,
                  fontFeatures: RhythmType.tabular,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < photos.length; i++)
                Press(
                  onTap: () => onRetake(i),
                  label: 'Retake photo ${i + 1}',
                  child: SizedBox.square(
                    dimension: _tile,
                    child: PhotoTile(
                      photo: PhotoLook(bytes: photos[i]),
                      radius: 18,
                      decodeWidth: _tile,
                    ),
                  ),
                ),
              Press(
                onTap: onAddPhoto,
                label: 'Add photo',
                child: Container(
                  width: _tile,
                  height: _tile,
                  decoration: BoxDecoration(
                    color: RhythmColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: RhythmColors.line),
                  ),
                  child: const Center(
                    child: RhythmIcon(
                      RhythmIcons.plus,
                      size: 24,
                      color: RhythmColors.accentText,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: RhythmColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: RhythmColors.line),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: note,
                maxLines: null,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: RhythmColors.ink,
                ),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Add a note, if you like',
                  hintStyle: TextStyle(color: RhythmColors.inkMuted),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          OrbitButton(
            shape: OrbitShape.wide,
            label: saving ? 'Saving…' : 'Save',
            onPressed: saving ? null : onSave,
          ),
        ],
      ),
    );
  }
}
