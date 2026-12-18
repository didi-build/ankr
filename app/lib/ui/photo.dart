// One photo tile (`.r-ph`): the real photo once it is on the phone, else a plate placeholder in
// one of three tones. White 2 px border and a soft shadow, as the web draws it. The photo comes
// from the PhotoStore in [PhotoScope]; without one (tests, galleries) every tile is a plate.

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../data/photo_store.dart';
import '../view/photos.dart';

/// Hands the photo store to the tiles below it.
class PhotoScope extends InheritedWidget {
  const PhotoScope({super.key, required this.store, required super.child});

  final PhotoStore store;

  static PhotoStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhotoScope>()?.store;

  @override
  bool updateShouldNotify(PhotoScope oldWidget) =>
      !identical(store, oldWidget.store);
}

class PhotoTile extends StatefulWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.radius,
    this.decodeWidth,
    this.shadow = true,
    this.borderWidth = 2,
  });

  final PhotoLook photo;
  final double radius;

  /// The width to decode the photo at, in logical pixels (a 52 px tile needs far fewer pixels
  /// than the camera took).
  final double? decodeWidth;
  final bool shadow;

  /// The white edge (2 on cards, 3 on Add's review stack).
  final double borderWidth;

  @override
  State<PhotoTile> createState() => _PhotoTileState();
}

class _PhotoTileState extends State<PhotoTile> {
  Uint8List? _bytes;
  String? _asked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ask();
  }

  @override
  void didUpdateWidget(PhotoTile old) {
    super.didUpdateWidget(old);
    if (old.photo != widget.photo) _ask();
  }

  void _ask() {
    final photo = widget.photo;
    if (photo.bytes case final local?) {
      _bytes = local;
      _asked = null;
      return;
    }
    final store = PhotoScope.maybeOf(context);
    if (!photo.hasPhoto || store == null) {
      _bytes = null;
      _asked = null;
      return;
    }
    if (_asked == photo.id) return;
    _asked = photo.id;
    // In memory: drawn on this very frame. Otherwise the plate shows until it arrives.
    _bytes = store.peek(photo.id!);
    if (_bytes != null) return;
    final id = photo.id!;
    store.bytes(id, photo.url!).then((bytes) {
      if (mounted && _asked == id) setState(() => _bytes = bytes);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    final width = widget.decodeWidth;
    final radius = BorderRadius.circular(widget.radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: widget.shadow
            ? const [
                BoxShadow(color: Color(0x0A000000), offset: Offset(0, 1)),
                BoxShadow(
                  color: Color(0x59000000),
                  offset: Offset(0, 6),
                  blurRadius: 14,
                  spreadRadius: -8,
                ),
              ]
            : null,
      ),
      child: Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: const Color(0xFFFFFFFF),
            width: widget.borderWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: PlatePainter(widget.photo.tone)),
              if (bytes != null)
                Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  cacheWidth: width == null ? null : (width * ratio).round(),
                  frameBuilder: (context, child, frame, sync) => sync
                      ? child
                      : AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: const Duration(milliseconds: 160),
                          child: child,
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The plate placeholder (`.r-ph-1` to `.r-ph-3`): a plate on a warm ground, with two bits of
/// food on it. Never a photo of anything; just the shape of one.
class PlatePainter extends CustomPainter {
  const PlatePainter(this.tone);

  final int tone;

  static const _tones = [
    (
      plate: (Color(0xFFF4F2EE), Color(0xFFDCD8D1), Color(0xFFCFCAC2), 0.38),
      center: Offset(0.5, 0.52),
      food: [
        (Offset(0.42, 0.46), 0.17, Color(0xFFC9AE86)),
        (Offset(0.60, 0.58), 0.14, Color(0xFF9DA588)),
      ],
    ),
    (
      plate: (Color(0xFFF1EFEA), Color(0xFFD6D1C9), Color(0xFFC4BEB4), 0.40),
      center: Offset(0.5, 0.5),
      food: [
        (Offset(0.55, 0.45), 0.22, Color(0xFFD7B98C)),
        (Offset(0.40, 0.60), 0.12, Color(0xFFB48B66)),
      ],
    ),
    (
      plate: (Color(0xFFF3F1ED), Color(0xFFDAD6CF), Color(0xFFCBC6BD), 0.39),
      center: Offset(0.5, 0.5),
      food: [
        (Offset(0.48, 0.50), 0.20, Color(0xFFA9B394)),
        (Offset(0.62, 0.40), 0.10, Color(0xFFE2C79B)),
      ],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final look = _tones[(tone - 1).clamp(0, 2)];
    final (plate, rim, ground, plateR) = look.plate;
    // CSS sizes these circles against the distance to the farthest corner (about 0.72 of a side).
    final reach = size.shortestSide * 0.72;
    Offset at(Offset f) => Offset(f.dx * size.width, f.dy * size.height);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final center = at(look.center);
    canvas
      ..drawCircle(center, reach * (plateR + 0.05), Paint()..color = rim)
      ..drawCircle(center, reach * plateR, Paint()..color = plate);
    for (final (where, r, color) in look.food) {
      canvas.drawCircle(at(where), reach * r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(PlatePainter old) => old.tone != tone;
}
