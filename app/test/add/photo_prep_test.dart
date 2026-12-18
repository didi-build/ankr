// Seam: preparing a photo before it is queued (pure bytes in, bytes out; the isolate hop in
// preparePhoto is the plain Isolate.run around prepareNow). Proves the size rule, that a photo
// held sideways by its EXIF orientation comes out upright, that no EXIF leaves the phone, and
// that a file that isn't an image is refused.

import 'dart:typed_data';

import 'package:ankr/add/photo_prep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  group('fitWithin', () {
    test('shrinks the long side to 1600, keeping the shape', () {
      expect(fitWithin(4000, 3000), (width: 1600, height: 1200));
      expect(fitWithin(3000, 4000), (width: 1200, height: 1600));
    });

    test('never enlarges a small photo', () {
      expect(fitWithin(800, 600), (width: 800, height: 600));
      expect(fitWithin(1600, 1600), (width: 1600, height: 1600));
    });

    test('keeps every side at least one pixel', () {
      expect(fitWithin(100000, 10), (width: 1600, height: 1));
    });
  });

  group('prepareNow', () {
    Uint8List sidewaysJpeg() {
      final image = img.Image(width: 40, height: 20);
      img.fill(image, color: img.ColorRgb8(200, 120, 40));
      // The camera held the phone upright and wrote "turn 90° clockwise to view".
      image.exif.imageIfd['Orientation'] = 6;
      image.exif.imageIfd['Make'] = 'PhoneCo';
      return img.encodeJpg(image);
    }

    test('turns the photo upright and drops its metadata', () {
      final raw = sidewaysJpeg();
      expect(img.decodeJpgExif(raw)!.imageIfd['Orientation']?.toInt(), 6);

      final prepared = prepareNow(raw);
      expect((prepared.width, prepared.height), (20, 40));
      final back = img.decodeJpg(prepared.bytes)!;
      expect((back.width, back.height), (20, 40));
      final exif = img.decodeJpgExif(prepared.bytes);
      expect(exif == null || exif.isEmpty, isTrue);
    });

    test('shrinks a big photo', () {
      final big = img.encodePng(img.Image(width: 3200, height: 1000));
      final prepared = prepareNow(big);
      expect((prepared.width, prepared.height), (1600, 500));
      expect(img.decodeJpg(prepared.bytes), isNotNull);
    });

    test('refuses a file that is not an image', () {
      expect(
        () => prepareNow(Uint8List.fromList('hello'.codeUnits)),
        throwsFormatException,
      );
    });
  });
}
