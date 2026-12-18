// Photos from outside the live viewfinder: the phone's photo library, and its camera app (used
// when the live camera can't run here). Behind an interface so Add is tested with a fake.

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

abstract interface class PhotoPicker {
  /// A photo chosen from the library, or null when the person backed out.
  Future<Uint8List?> fromLibrary();

  /// A photo taken with the phone's camera app, or null when the person backed out.
  Future<Uint8List?> fromCameraApp();
}

class DevicePhotoPicker implements PhotoPicker {
  const DevicePhotoPicker();

  Future<Uint8List?> _pick(ImageSource source) async {
    // No full metadata: the photo is cleaned anyway, and this asks for no extra permission.
    final file = await ImagePicker().pickImage(
      source: source,
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  }

  @override
  Future<Uint8List?> fromLibrary() => _pick(ImageSource.gallery);

  @override
  Future<Uint8List?> fromCameraApp() => _pick(ImageSource.camera);
}
