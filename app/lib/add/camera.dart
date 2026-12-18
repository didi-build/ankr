// The live camera on Add (Didi, 2026-12-15: the viewfinder is real and its button takes the
// photo; the web's src/app/camera.ts). The back camera streams into the viewfinder; the shutter
// takes a still, which then goes through the same preparation as a library photo. Nothing leaves
// the phone until Save.
//
// The camera runs only while the viewfinder shows and the app is in front, so its light goes off
// when the phone is put away. If the camera is refused, busy or missing, the shutter falls back
// to the phone's own camera app.

import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Why the live camera can't run.
enum CameraProblem { denied, busy, missing, unsupported }

sealed class CameraState {
  const CameraState();
}

/// Not asked for yet, or stopped.
final class CameraOff extends CameraState {
  const CameraOff();
}

final class CameraStarting extends CameraState {
  const CameraStarting();
}

final class CameraLive extends CameraState {
  const CameraLive();
}

/// The shutter uses the phone's camera app instead.
final class CameraUnavailable extends CameraState {
  const CameraUnavailable(this.problem);

  final CameraProblem problem;
}

/// What a failed start means for the person, from the camera plugin's error codes.
CameraProblem cameraProblem(Object error) {
  final code = error is CameraException ? error.code : '';
  if (code.contains('Denied') || code.contains('Restricted')) {
    return CameraProblem.denied;
  }
  if (code.contains('InUse') ||
      code.contains('Busy') ||
      code.contains('Disconnected')) {
    return CameraProblem.busy;
  }
  if (code.contains('NotFound') || code.contains('noCamera')) {
    return CameraProblem.missing;
  }
  return CameraProblem.unsupported;
}

/// The viewfinder's camera: started and stopped by Add, drawn by [preview].
abstract class AddCamera extends ChangeNotifier {
  CameraState get state;
  Future<void> start();
  Future<void> stop();

  /// A still from the live camera, as the camera wrote it (usually a JPEG with its orientation).
  Future<Uint8List> capture();

  /// The live picture, filling whatever box it is given. Only while [state] is [CameraLive].
  Widget preview();
}

/// The phone's back camera, through the camera plugin (CameraX).
class DeviceCamera extends AddCamera {
  CameraController? _controller;
  CameraState _state = const CameraOff();

  /// Bumped by every start and stop, so a slow start that was overtaken lets go of the camera.
  int _turn = 0;

  @override
  CameraState get state => _state;

  void _set(CameraState state) {
    _state = state;
    notifyListeners();
  }

  @override
  Future<void> start() async {
    if (_state is CameraLive || _state is CameraStarting) return;
    final turn = ++_turn;
    _set(const CameraStarting());
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _set(const CameraUnavailable(CameraProblem.missing));
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (turn != _turn) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      _set(const CameraLive());
    } on Object catch (error) {
      if (turn == _turn) _set(CameraUnavailable(cameraProblem(error)));
    }
  }

  @override
  Future<void> stop() async {
    _turn += 1;
    final controller = _controller;
    _controller = null;
    if (_state is! CameraUnavailable) _set(const CameraOff());
    await controller?.dispose();
  }

  @override
  Future<Uint8List> capture() async {
    final controller = _controller;
    if (controller == null) throw StateError('the camera is not live');
    final file = await controller.takePicture();
    return file.readAsBytes();
  }

  @override
  Widget preview() {
    final controller = _controller;
    if (controller == null) return const SizedBox.expand();
    // The sensor is landscape; upright, the picture is 1 : aspectRatio. Cover the box, like the
    // web's `object-fit: cover`.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 1000,
          height: 1000 * controller.value.aspectRatio,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _turn += 1;
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}
