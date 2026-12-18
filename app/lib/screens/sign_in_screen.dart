// The sign-in screen (screens/signin/SignInScreen.tsx in the web app): Google the first time on a
// phone, then the passkey offer, then "Welcome back". Pure view: the steps come from SignInFlow.

import 'package:flutter/widgets.dart';

import '../auth/sign_in.dart';
import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import '../ui/motion.dart';
import '../ui/rhythm_button.dart';

class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.step,
    this.notice,
    this.busy = false,
    this.onGoogle,
    this.onSavePasskey,
    this.onNotNow,
    this.onContinue,
    this.onUseGoogle,
  });

  final SignInStep step;

  /// A short message in place of the step's quiet line.
  final String? notice;

  /// A request is running: the buttons wait.
  final bool busy;
  final VoidCallback? onGoogle;
  final VoidCallback? onSavePasskey;
  final VoidCallback? onNotNow;
  final VoidCallback? onContinue;
  final VoidCallback? onUseGoogle;

  VoidCallback? _ready(VoidCallback? action) => busy ? null : action;

  @override
  Widget build(BuildContext context) {
    final (List<Widget> body, Widget foot) = switch (step) {
      SignInStep.first => (_first(), _firstFoot()),
      SignInStep.passkey => (_passkey(), _passkeyFoot()),
      SignInStep.returning => (_returning(), _returningFoot()),
      SignInStep.checking ||
      SignInStep.signedIn => (const <Widget>[], const SizedBox.shrink()),
    };
    return ColoredBox(
      color: RhythmColors.ground,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RhythmEnter.swap(
                  key: ValueKey(step),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: body,
                  ),
                ),
              ),
              Padding(padding: const EdgeInsets.only(bottom: 48), child: foot),
            ],
          ),
        ),
      ),
    );
  }

  static const _text = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 17,
    height: 1.45,
    fontWeight: FontWeight.w500,
    color: RhythmColors.inkMuted,
  );
  static const _headline = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 40,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 40 * -0.02,
    color: RhythmColors.ink,
  );

  List<Widget> _first() => [
    const _Mark(),
    const SizedBox(height: 18),
    const RhythmEnter.rise(
      child: Text(
        'Ankr',
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 56,
          height: 0.95,
          fontWeight: FontWeight.w800,
          letterSpacing: 56 * -0.03,
          color: RhythmColors.ink,
        ),
      ),
    ),
    const SizedBox(height: 12),
    const Text(
      'A quiet place to notice your day.',
      style: TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 18,
        height: 1.4,
        fontWeight: FontWeight.w500,
        color: RhythmColors.inkMuted,
      ),
    ),
  ];

  Widget _firstFoot() => Column(
    children: [
      RhythmButton(
        label: 'Continue with Google',
        variant: RhythmButtonVariant.outline,
        size: RhythmButtonSize.xl,
        full: true,
        leading: const _GoogleBadge(),
        onPressed: _ready(onGoogle),
      ),
      const SizedBox(height: 12),
      _Hint(
        notice ?? 'Only needed the first time on this phone.',
        isNotice: notice != null,
      ),
    ],
  );

  List<Widget> _passkey() => [
    RhythmEnter.rise(
      child: Container(
        width: 88,
        height: 88,
        decoration: const BoxDecoration(
          color: RhythmColors.accentSoft,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const RhythmIcon(
          RhythmIcons.fingerprint,
          size: 44,
          color: RhythmColors.accentSoftText,
        ),
      ),
    ),
    const SizedBox(height: 14),
    const RhythmEnter.rise(
      child: Text('Next time, just a glance', style: _headline),
    ),
    const SizedBox(height: 14),
    Text(
      notice ?? 'Save a passkey on this phone so the app opens with your face or fingerprint.',
      style: _text,
    ),
  ];

  Widget _passkeyFoot() => Column(
    children: [
      RhythmButton(
        label: 'Save passkey',
        variant: RhythmButtonVariant.accent,
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: _ready(onSavePasskey),
      ),
      const SizedBox(height: 8),
      RhythmButton(
        label: 'Not now',
        variant: RhythmButtonVariant.quiet,
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: _ready(onNotNow),
      ),
    ],
  );

  List<Widget> _returning() => [
    const _Spinner(),
    const SizedBox(height: 14),
    const RhythmEnter.rise(child: Text('Welcome back', style: _headline)),
    const SizedBox(height: 14),
    Text(notice ?? 'Opening with your passkey…', style: _text),
  ];

  Widget _returningFoot() => Column(
    children: [
      RhythmButton(
        label: 'Continue',
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: _ready(onContinue),
      ),
      const SizedBox(height: 8),
      RhythmButton(
        label: 'Use Google instead',
        variant: RhythmButtonVariant.quiet,
        size: RhythmButtonSize.xl,
        full: true,
        onPressed: _ready(onUseGoogle),
      ),
    ],
  );
}

/// The rail mark above the title: a past log, the line to now, and the next window.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    BoxDecoration ring(Color color, double width) => BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: width),
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: ring(RhythmColors.ink, 2),
          ),
          Container(width: 46, height: 2, color: RhythmColors.rail),
          Container(
            width: 12,
            height: 12,
            decoration: const BoxDecoration(
              color: RhythmColors.ink,
              shape: BoxShape.circle,
            ),
          ),
          Container(width: 70, height: 3, color: RhythmColors.accent),
          Container(
            width: 16,
            height: 16,
            decoration: ring(RhythmColors.accent, 3),
          ),
        ],
      ),
    );
  }
}

class _GoogleBadge extends StatelessWidget {
  const _GoogleBadge();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: RhythmColors.line),
    ),
    alignment: Alignment.center,
    child: const Text(
      'G',
      style: TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: RhythmColors.ink,
      ),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {required this.isNotice});

  final String text;
  final bool isNotice;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: isNotice,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: RhythmType.family,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: RhythmColors.inkMuted,
      ),
    ),
  );
}

/// The 56 px ring that turns while the passkey prompt is up (`.r-signin-spin`, 900 ms a turn).
class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RotationTransition(
      turns: _turn,
      child: CustomPaint(size: const Size(56, 56), painter: _RingPainter()),
    ),
  );
}

class _RingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(
      rect,
      0,
      6.2832,
      false,
      paint..color = RhythmColors.accentSoft,
    );
    // The top quarter in the accent, like a border-top-color.
    canvas.drawArc(
      rect,
      -2.356,
      1.571,
      false,
      paint..color = RhythmColors.accent,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
