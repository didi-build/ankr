// Delete account (components/delete-account), staged so it can't happen by accident (Didi,
// 2026-12-17): tap "Are you sure?", tap "Are you really sure?", tap "Hold for 5 seconds to delete",
// then hold while the red fill crosses the button. Letting go early empties it; Keep my account
// starts over. Muted red is for destructive actions (ADR 0027).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'press.dart';

const _danger = RhythmColors.danger;
const _dangerTint = Color(0xFFFDF3F2);

const _labels = [
  'Delete account',
  'Are you sure?',
  'Are you really sure?',
  'Hold for 5 seconds to delete',
];

class DeleteAccountButton extends StatefulWidget {
  const DeleteAccountButton({
    super.key,
    this.onDelete,
    this.deleting = false,
    this.notice,
    this.hold = const Duration(seconds: 5),
  });

  /// Called once the button has been held for [hold].
  final VoidCallback? onDelete;

  /// The server is deleting: the button stays full and says so.
  final bool deleting;

  /// Why the last try didn't finish, in plain words.
  final String? notice;
  final Duration hold;

  @override
  State<DeleteAccountButton> createState() => _DeleteAccountButtonState();
}

class _DeleteAccountButtonState extends State<DeleteAccountButton>
    with SingleTickerProviderStateMixin {
  int _stage = 0;

  /// The fill: rises steadily over the whole hold, empties in 200 ms. It keeps its pace when the
  /// phone turns animations off: the hold is the safety, not a flourish.
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: widget.hold,
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_filled);

  void _filled(AnimationStatus status) {
    if (status == AnimationStatus.completed && _stage == 3) {
      widget.onDelete?.call();
    }
  }

  void _start() {
    if (_stage != 3 || widget.deleting) return;
    _fill.forward(from: 0);
  }

  void _stop() {
    if (widget.deleting || _fill.isCompleted) return;
    _fill.animateBack(
      0,
      duration: const Duration(milliseconds: 200),
      curve: RhythmCurves.easeOut,
    );
  }

  void _keep() {
    _fill.value = 0;
    setState(() => _stage = 0);
  }

  @override
  void didUpdateWidget(DeleteAccountButton old) {
    super.didUpdateWidget(old);
    // A try that failed: empty, ready to hold again.
    if (old.deleting && !widget.deleting) _fill.value = 0;
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  Widget _layer(Color color, String label) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 8,
    children: [
      if (_stage == 0 && !widget.deleting)
        RhythmIcon(RhythmIcons.trash, size: 18, color: color),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final label = widget.deleting ? 'Deleting…' : _labels[_stage];
    const muted = TextStyle(
      fontFamily: RhythmType.family,
      fontSize: 13,
      height: 1.45,
      color: RhythmColors.inkMuted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Semantics(
          button: true,
          liveRegion: true,
          label: label,
          excludeSemantics: true,
          onTap: _stage < 3 && !widget.deleting
              ? () => setState(() => _stage += 1)
              : null,
          child: Listener(
            onPointerDown: (_) => _start(),
            onPointerUp: (_) => _stop(),
            onPointerCancel: (_) => _stop(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _stage < 3 && !widget.deleting
                  ? () => setState(() => _stage += 1)
                  : null,
              child: Container(
                height: 56,
                decoration: BoxDecoration(
                  color: _dangerTint,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _danger, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedBuilder(
                    animation: _fill,
                    builder: (context, _) => Stack(
                      fit: StackFit.expand,
                      children: [
                        _layer(_danger, label),
                        ClipRect(
                          clipper: _FillClip(widget.deleting ? 1 : _fill.value),
                          child: ColoredBox(
                            color: _danger,
                            child: _layer(const Color(0xFFFFFFFF), label),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.notice case final notice?)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                notice,
                textAlign: TextAlign.center,
                style: muted.copyWith(
                  color: RhythmColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        if (_stage > 0 && !widget.deleting) ...[
          Press(
            onTap: _keep,
            label: 'Keep my account',
            child: const SizedBox(
              height: 44,
              child: Center(
                child: Text(
                  'Keep my account',
                  style: TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: RhythmColors.inkMuted,
                  ),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Every entry, photo and setting leaves Ankr for good. Export first if you’d like a copy.',
              textAlign: TextAlign.center,
              style: muted,
            ),
          ),
        ],
      ],
    );
  }
}

/// The left [fraction] of the button.
class _FillClip extends CustomClipper<Rect> {
  const _FillClip(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_FillClip old) => old.fraction != fraction;
}
