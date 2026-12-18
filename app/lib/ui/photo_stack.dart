// An entry's photos as a stack (Rhythm "Photo stack", components/photo-stack): the first photo on
// top, up to two tilted layers behind it, and a count badge when there is more than one. Depth
// replaces any "2 photos" text.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/photos.dart';
import 'photo.dart';

class PhotoStack extends StatelessWidget {
  const PhotoStack({
    super.key,
    required this.photos,
    this.size = 52,
    this.small = false,
    this.showCount = true,
  });

  final List<PhotoLook> photos;

  /// 52 on a timeline card, 34 on a Days strip.
  final double size;

  /// The smaller look used on Days (tighter corners, smaller badge).
  final bool small;
  final bool showCount;

  static const _deg = math.pi / 180;

  @override
  Widget build(BuildContext context) {
    final radius = small ? 9.0 : 12.0;
    Widget tile(PhotoLook photo) =>
        PhotoTile(photo: photo, radius: radius, decodeWidth: size);
    Widget tilted(PhotoLook photo, double degrees, Offset shift) =>
        Transform.rotate(
          angle: degrees * _deg,
          child: Transform.translate(offset: shift, child: tile(photo)),
        );
    final count = photos.length;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          if (count > 2) tilted(photos[2], 6, const Offset(3, 0)),
          if (count > 1) tilted(photos[1], -7, const Offset(-3, 1)),
          if (count > 0) tile(photos[0]),
          if (showCount && count > 1)
            Positioned(
              right: small ? -6 : -5,
              bottom: small ? -4 : -5,
              child: Container(
                constraints: BoxConstraints(minWidth: small ? 16 : 20),
                height: small ? 16 : 20,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: RhythmColors.ink,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFFFFFFF), width: 2),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: small ? 10 : 11,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    color: const Color(0xFFFFFFFF),
                    fontFeatures: RhythmType.tabular,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
