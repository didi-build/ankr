// Add's review stack (components/review-stack): the new log's photos as a big stack to swipe or
// tap through, Retake on the photo on top, and an "Add photo" tile beside it. With no photos
// (logged with "No photo") a quiet plate stands where the stack would be.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../view/photos.dart';
import 'photo.dart';
import 'press.dart';

/// A photo on the review. While joining an earlier entry, [tag] is "NEW" on the photos just
/// taken and the earlier entry's time ("12:10") on its photos, which are [earlier].
class ReviewPhoto {
  const ReviewPhoto(this.look, {this.tag, this.earlier = false});

  final PhotoLook look;
  final String? tag;
  final bool earlier;
}

class ReviewStack extends StatefulWidget {
  const ReviewStack({
    super.key,
    required this.photos,
    this.onRetake,
    this.onAddPhoto,
  });

  final List<ReviewPhoto> photos;
  final ValueChanged<int>? onRetake;
  final VoidCallback? onAddPhoto;

  static const size = 150.0;

  @override
  State<ReviewStack> createState() => _ReviewStackState();
}

class _ReviewStackState extends State<ReviewStack> {
  /// The photo on top; starts at the newest.
  late int _current = math.max(0, widget.photos.length - 1);
  int _flips = 0;
  double _from = 0;
  double _dx = 0;
  bool _dragging = false;

  /// The swipe's first and latest event times (touch timestamps, not the wall clock).
  Duration? _downAt;
  Duration? _lastAt;

  static const _deg = math.pi / 180;

  @override
  void didUpdateWidget(ReviewStack old) {
    super.didUpdateWidget(old);
    final n = widget.photos.length;
    // A photo added lands on top; one taken away leaves a valid index.
    if (n > old.photos.length) _current = n - 1;
    if (_current >= n) _current = math.max(0, n - 1);
  }

  void _step(int dir) {
    final n = widget.photos.length;
    if (n < 2) return;
    setState(() {
      _current = (_current + dir + n) % n;
      _flips += 1;
      _from = dir * 28.0;
      _dx = 0;
    });
  }

  void _end(DragEndDetails d) {
    final start = _downAt;
    final last = _lastAt;
    final speed = start == null || last == null
        ? 0.0
        : _dx.abs() / math.max(1, (last - start).inMilliseconds);
    _dragging = false;
    if (_dx.abs() > 40 || (_dx.abs() > 12 && speed > 0.4)) {
      _step(_dx < 0 ? 1 : -1);
    } else {
      setState(() => _dx = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final n = photos.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 14),
      child: Row(
        children: [
          if (n == 0) const _NoPhoto() else _stack(photos),
          const SizedBox(width: 22),
          _AddPhotoTile(onTap: widget.onAddPhoto),
        ],
      ),
    );
  }

  Widget _stack(List<ReviewPhoto> photos) {
    final n = photos.length;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    ReviewPhoto at(int i) => photos[i % n];
    final front = at(_current);
    Widget tile(PhotoLook look) => PhotoTile(
      photo: look,
      radius: 20,
      borderWidth: 3,
      decodeWidth: ReviewStack.size,
    );
    return Semantics(
      label: 'Photo ${_current + 1} of $n, swipe to see the others',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _step(1),
        onHorizontalDragStart: (d) {
          _dragging = true;
          _downAt = _lastAt = d.sourceTimeStamp;
        },
        onHorizontalDragUpdate: (d) => setState(() {
          _lastAt = d.sourceTimeStamp;
          _dx = (_dx + d.delta.dx).clamp(-140, 140);
        }),
        onHorizontalDragEnd: _end,
        child: SizedBox.square(
          dimension: ReviewStack.size,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              if (n > 2)
                Transform.rotate(
                  angle: 8 * _deg,
                  child: Transform.translate(
                    offset: const Offset(12, -2),
                    child: tile(at(_current + 2).look),
                  ),
                ),
              if (n > 1)
                Transform.rotate(
                  angle: -8 * _deg,
                  child: Transform.translate(
                    offset: const Offset(-10, 2),
                    child: tile(at(_current + 1).look),
                  ),
                ),
              TweenAnimationBuilder<double>(
                tween: Tween(end: _dx),
                duration: _dragging || reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                curve: RhythmCurves.easeOut,
                builder: (context, dx, child) => Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.rotate(angle: dx / 18 * _deg, child: child),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Flip(
                      key: ValueKey(_flips),
                      from: _flips == 0 ? null : _from,
                      child: tile(front.look),
                    ),
                    if (front.tag case final tag?)
                      Positioned(
                        right: 10,
                        top: 10,
                        child: _Tag(tag, earlier: front.earlier),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: -10,
                top: -10,
                child: Press(
                  onTap: () => widget.onRetake?.call(_current),
                  label: 'Retake photo ${_current + 1}',
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: RhythmColors.ink,
                      shape: BoxShape.circle,
                      border: Border.all(color: RhythmColors.ground, width: 3),
                    ),
                    child: const Center(
                      child: RhythmIcon(
                        RhythmIcons.retake,
                        size: 18,
                        color: Color(0xFFFFFFFF),
                      ),
                    ),
                  ),
                ),
              ),
              if (n > 1) ...[
                Positioned(
                  right: -5,
                  bottom: -5,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 26),
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: RhythmColors.ink,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFFFFFFFF),
                        width: 2,
                      ),
                    ),
                    child: Text(
                      '${_current + 1}/$n',
                      style: const TextStyle(
                        fontFamily: RhythmType.family,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1,
                        color: Color(0xFFFFFFFF),
                        fontFeatures: RhythmType.tabular,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -20,
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < n; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: RhythmCurves.easeOut,
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            width: i == _current ? 14 : 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: i == _current
                                  ? RhythmColors.ink
                                  : RhythmColors.rail,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The new photo on top arriving from the side it was swiped from (`r-rv-flip`, 300 ms; blur
/// left out, as elsewhere in the app).
class _Flip extends StatelessWidget {
  const _Flip({super.key, required this.from, required this.child});

  final double? from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final from = this.from;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (from == null || reduced) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: RhythmCurves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(from * (1 - t), 0),
          child: Transform.scale(scale: 0.95 + 0.05 * t, child: child),
        ),
      ),
      child: child,
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.earlier});

  final String text;
  final bool earlier;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: earlier ? const Color(0xFFFFFFFF) : RhythmColors.ink,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 11 * 0.02,
          height: 1,
          color: earlier ? RhythmColors.ink : const Color(0xFFFFFFFF),
          fontFeatures: RhythmType.tabular,
        ),
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'No photo',
      image: true,
      child: ExcludeSemantics(
        child: Container(
          width: ReviewStack.size,
          height: ReviewStack.size,
          decoration: BoxDecoration(
            color: RhythmColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: RhythmColors.line),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(size: Size.square(56), painter: _RingsPainter()),
              SizedBox(height: 8),
              Text(
                'No photo',
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An empty plate: two rings, as the web's 24-unit SVG (r 9 and 5.5, stroke 1.5).
class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * unit
      ..color = RhythmColors.inkMuted;
    final center = size.center(Offset.zero);
    canvas
      ..drawCircle(center, 9 * unit, paint)
      ..drawCircle(center, 5.5 * unit, paint);
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Press(
      onTap: onTap,
      label: 'Add photo',
      child: CustomPaint(
        foregroundPainter: const DashedBorder(),
        child: Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            color: RhythmColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '+',
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 26,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.accentText,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Add photo',
                style: TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: RhythmColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 1.5 px dashed edge with round corners (`border: 1.5px dashed`): the Add photo tile, and the
/// "Add to 12:10 lunch" chip.
class DashedBorder extends CustomPainter {
  const DashedBorder({this.color = RhythmColors.rail, this.radius = 20});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(
          metric.extractPath(d, math.min(d + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) =>
      old.color != color || old.radius != radius;
}
