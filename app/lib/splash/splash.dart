// The splash (ADR 0024, Didi's pick 2026-12-17: "Drop and settle"), as the web's index.html and
// src/app/splash.ts draw it: a Sea glass screen, the anchor dropping on its rope and settling,
// "Ankr / Anchor your day" fading in. Then the tide: the warm ground rises from the bottom,
// uncovering the first screen underneath, as fast as the app gets ready (./tide.dart).
//
// Android shows plain Sea glass from the tap on the icon (res/values*/styles.xml), so this
// starts on the same colour.

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/rhythm.dart';
import 'tide.dart';

const _ink = RhythmColors.onAccent;

/// The anchor (lucide "anchor"), as the web splash draws it.
const _anchorSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#042F2B" stroke-width="1.8" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="5" r="3"/><path d="M12 22V8"/><path d="M8 11h8"/>'
    '<path d="M5 12H2a10 10 0 0 0 20 0h-3"/></svg>';

/// The anchor's drop: from 180 px up, with a small settle past its place.
const _dropCurve = Cubic(0.34, 1.18, 0.64, 1);

class Splash extends StatefulWidget {
  const Splash({super.key, required this.ready, required this.onDone});

  /// True once the first screen has what it needs.
  final ValueListenable<bool> ready;

  /// The tide has reached the top: remove the splash.
  final VoidCallback onDone;

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _now = Duration.zero;
  Duration _last = Duration.zero;
  Tide _tide = (level: 0, speed: 0);
  double _fade = 1;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  bool get _ready => widget.ready.value || _now.inMilliseconds >= giveUpMs;

  void _tick(Duration elapsed) {
    if (_done) return;
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    setState(() {
      _now = elapsed;
      if (reduced) {
        // Everything stays still; the splash fades out once ready.
        if (_ready) _fade = (_fade - dt / 0.2).clamp(0, 1);
        if (_fade == 0) _finish();
        return;
      }
      if (elapsed.inMilliseconds < anchorLandsMs) return;
      final goal = tideGoal(
        screenReady: _ready,
        sinceStartMs: (elapsed.inMilliseconds - anchorLandsMs).toDouble(),
      );
      _tide = followTide(
        _tide,
        goal,
        _ready ? followFinishS : followLoadingS,
        dt,
      );
      if (_ready && _tide.level > 0.998) _finish();
    });
  }

  void _finish() {
    _done = true;
    _ticker.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone());
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final ms = _now.inMilliseconds.toDouble();
    final drop = reduced
        ? 1.0
        : _dropCurve.transform((ms / anchorLandsMs).clamp(0, 1));
    final words = reduced
        ? 1.0
        : RhythmCurves.easeOut.transform(((ms - 300) / 450).clamp(0, 1));
    return Semantics(
      label: 'Loading Ankr',
      liveRegion: true,
      child: IgnorePointer(
        child: Opacity(
          opacity: _fade,
          child: LayoutBuilder(
            builder: (context, box) {
              final h = box.maxHeight;
              final rise = _tide.level * (h + 20);
              final rope = h * 0.34;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // The sea moves up with the tide; what it holds moves down by as much, so the
                  // anchor and words stay put while the water uncovers the screen.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -rise,
                    height: h,
                    child: ClipRect(
                      child: ColoredBox(
                        color: RhythmColors.accent,
                        child: Transform.translate(
                          offset: Offset(0, rise),
                          child: Stack(
                            children: [
                              Positioned(
                                left: 0,
                                right: 0,
                                top: 0,
                                child: Opacity(
                                  opacity: drop.clamp(0, 1),
                                  child: Transform.translate(
                                    offset: Offset(0, -180 * (1 - drop)),
                                    child: Column(
                                      children: [
                                        Container(
                                          width: 2,
                                          height: rope,
                                          color: _ink,
                                        ),
                                        Transform.translate(
                                          offset: const Offset(0, -3),
                                          child: SvgPicture.string(
                                            _anchorSvg,
                                            width: 88,
                                            height: 88,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                top: rope + 130,
                                child: Opacity(
                                  opacity: words,
                                  child: const Column(
                                    children: [
                                      Text(
                                        'Ankr',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: RhythmType.family,
                                          fontSize: 88,
                                          height: 1,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 88 * -0.045,
                                          color: _ink,
                                        ),
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        'Anchor your day',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: RhythmType.family,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          color: _ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // The wave on the water's edge, drifting left forever.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: h - rise - 1,
                    height: 18,
                    child: CustomPaint(
                      painter: _WavePainter(reduced ? 0 : (ms % 2400) / 2400),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The web's wave strip: four crests per screen width, scrolling by half its width every 2.4 s.
class _WavePainter extends CustomPainter {
  _WavePainter(this.phase);

  /// 0 to 1 through one loop.
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    // The web draws a strip twice the screen wide (8 crests) and slides it left by half.
    final strip = size.width * 2;
    final crest = strip / 8;
    final x0 = -phase * size.width;
    final path = Path()
      ..moveTo(x0, 0)
      ..lineTo(x0 + strip, 0)
      ..lineTo(x0 + strip, size.height / 2);
    for (var i = 8; i > 0; i--) {
      final end = x0 + (i - 1) * crest;
      final mid = end + crest / 2;
      // Each crest dips to the bottom between two points on the middle line.
      path.quadraticBezierTo(
        mid,
        i.isEven ? size.height : 0,
        end,
        size.height / 2,
      );
    }
    path.close();
    canvas.drawPath(path, Paint()..color = RhythmColors.accent);
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.phase != phase;
}
