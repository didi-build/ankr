// A stored photo as the screens draw it: its id and path once uploaded, else a plate placeholder
// in one of three tones (the web's src/app/view/photos.ts and components/photo-stack/photo.ts).

import '../data/models.dart';

class PhotoLook {
  const PhotoLook({this.id, this.url, this.tone = 1});

  /// The photo's id, the key it is kept under on the phone.
  final String? id;

  /// `/api/photos/{id}` once the file is uploaded; null draws the plate.
  final String? url;

  /// Which plate placeholder (1 to 3) shows while there is no photo.
  final int tone;

  bool get hasPhoto => id != null && url != null;

  @override
  bool operator ==(Object other) =>
      other is PhotoLook &&
      other.id == id &&
      other.url == url &&
      other.tone == tone;

  @override
  int get hashCode => Object.hash(id, url, tone);
}

PhotoLook photoOf(PhotoView photo, int index) =>
    PhotoLook(id: photo.id, url: photo.url, tone: index % 3 + 1);

/// An entry's photos in order. An entry whose first upload never started still gets one plate,
/// so its card keeps the same shape as the others.
List<PhotoLook> photosOf(List<PhotoView> photos) {
  if (photos.isEmpty) return const [PhotoLook()];
  final sorted = [...photos]..sort((a, b) => a.position.compareTo(b.position));
  return [for (final (i, p) in sorted.indexed) photoOf(p, i)];
}
