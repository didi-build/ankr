// Getting a photo ready on the phone before it is queued (ADR 0009 rule 6, ADR 0016; the web's
// src/app/photo-prep.ts): shrink it to [maxEdgePx] on the long side, turn it upright, re-encode it
// as JPEG and drop its metadata (location included). Runs on a background isolate so the screen
// never stutters. The Worker cleans every JPEG again on upload, so a photo is clean even if this
// step is skipped.

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The long side of a stored photo, in pixels: about 300 KB as JPEG.
const maxEdgePx = 1600;

/// JPEG quality for stored photos, 0 to 100.
const jpegQuality = 82;

/// A photo ready to queue: JPEG bytes without metadata, and the size it draws at.
typedef PreparedPhoto = ({Uint8List bytes, int width, int height});

/// The size to draw a [width] x [height] image at so its long side is at most [maxEdge], keeping
/// its shape. A smaller image keeps its size (never enlarged). Sides are whole pixels, at least 1.
({int width, int height}) fitWithin(
  int width,
  int height, [
  int maxEdge = maxEdgePx,
]) {
  final scale = math.min(1.0, maxEdge / math.max(width, height));
  return (
    width: math.max(1, (width * scale).round()),
    height: math.max(1, (height * scale).round()),
  );
}

/// Resizes, turns upright and strips a photo the camera or library gave (JPEG, PNG, WebP...).
/// Throws a [FormatException] for anything that isn't an image.
Future<PreparedPhoto> preparePhoto(Uint8List raw) =>
    Isolate.run(() => prepareNow(raw));

/// [preparePhoto] on the calling isolate (tests).
PreparedPhoto prepareNow(Uint8List raw) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) throw const FormatException('not an image');
  final upright = img.bakeOrientation(decoded);
  final size = fitWithin(upright.width, upright.height);
  final sized = size.width == upright.width && size.height == upright.height
      ? upright
      : img.copyResize(
          upright,
          width: size.width,
          height: size.height,
          interpolation: img.Interpolation.average,
        );
  // No EXIF in the stored photo: not the camera's, not the location.
  sized.exif = img.ExifData();
  return (
    bytes: img.encodeJpg(sized, quality: jpegQuality),
    width: sized.width,
    height: sized.height,
  );
}
