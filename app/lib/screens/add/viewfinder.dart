// Add's first step (components/viewfinder; layout picked 2026-12-14): a dark camera-like frame
// holds the time, and shows the live camera when it runs. Under it, the shutter row: the photo
// library on the left, the Orbit camera in the middle, "No photo" on the right.

import 'package:flutter/widgets.dart';

import '../../theme/rhythm.dart';
import '../../theme/rhythm_icon.dart';
import '../../theme/rhythm_icons.g.dart';
import '../../ui/motion.dart';
import '../../ui/orbit_button.dart';
import '../../ui/press.dart';

class Viewfinder extends StatelessWidget {
  const Viewfinder({
    super.key,
    required this.time,
    required this.period,
    required this.dateLabel,
    this.live,
    this.note,
    this.busy = false,
    this.underSwitch = false,
    this.onCancel,
    this.onTakePhoto,
    this.onChoosePhoto,
    this.onNoPhoto,
  });

  /// "3:12"
  final String time;

  /// "pm"
  final String period;

  /// "Monday, Dec 14"
  final String dateLabel;

  /// The live camera, filling the frame. Without it the frame stays dark.
  final Widget? live;

  /// A quiet line in the frame, for example why the live camera isn't showing.
  final String? note;

  /// A photo is being taken: the shutter does nothing.
  final bool busy;

  /// The Food | Gym and more switch stands above it and clears the status bar.
  final bool underSwitch;

  /// An extra photo for the review: a back button returns to it, and "No photo" isn't offered.
  final VoidCallback? onCancel;
  final VoidCallback? onTakePhoto;
  final VoidCallback? onChoosePhoto;
  final VoidCallback? onNoPhoto;

  static const _corner = BorderSide(color: Color(0x54FFFFFF), width: 2);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final live = this.live;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, underSwitch ? 12 : top + 58, 16, 18),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: ColoredBox(
                color: RhythmColors.ink,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (live != null) ...[
                      live,
                      // A soft shade at the foot keeps the time readable on any food.
                      const Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: 0.55,
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [Color(0x990D0D0D), Color(0x000D0D0D)],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (onCancel == null)
                      const Positioned(
                        top: 24,
                        left: 24,
                        child: _Corner(left: true),
                      ),
                    const Positioned(
                      top: 24,
                      right: 24,
                      child: _Corner(left: false),
                    ),
                    if (onCancel case final cancel?)
                      Positioned(
                        top: 16,
                        left: 16,
                        child: Press(
                          onTap: cancel,
                          label: 'Back to your photos',
                          child: const SizedBox.square(
                            dimension: 44,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0x730D0D0D),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: RhythmIcon(
                                  RhythmIcons.back,
                                  size: 20,
                                  color: Color(0xFFFFFFFF),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(26),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const RhythmEnter.rise(
                            child: Text(
                              'What are you having?',
                              style: TextStyle(
                                fontFamily: RhythmType.family,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: Color(0xABFFFFFF),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          RhythmEnter.rise(
                            child: Text.rich(
                              TextSpan(
                                text: time,
                                children: [
                                  TextSpan(
                                    text: ' $period',
                                    style: const TextStyle(
                                      fontSize: 24,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                fontFamily: RhythmType.family,
                                fontSize: 76,
                                height: 1,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 76 * -0.04,
                                color: Color(0xFFFFFFFF),
                                fontFeatures: RhythmType.tabular,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          RhythmEnter.rise(
                            child: Text(
                              dateLabel,
                              style: const TextStyle(
                                fontFamily: RhythmType.family,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0x80FFFFFF),
                                fontFeatures: RhythmType.tabular,
                              ),
                            ),
                          ),
                          if (note case final note?) ...[
                            const SizedBox(height: 12),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                note,
                                style: const TextStyle(
                                  fontFamily: RhythmType.family,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xABFFFFFF),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Press(
                      onTap: onChoosePhoto,
                      label: 'Choose from photos',
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: RhythmColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: RhythmColors.line),
                        ),
                        child: const Center(
                          child: RhythmIcon(RhythmIcons.library, size: 22),
                        ),
                      ),
                    ),
                  ),
                ),
                OrbitButton(
                  shape: OrbitShape.camera,
                  label: 'Take a photo',
                  onPressed: busy ? null : onTakePhoto,
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: onCancel != null
                        ? const SizedBox(width: 56)
                        : Press(
                            onTap: onNoPhoto,
                            label: 'No photo',
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: RhythmColors.surface,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: RhythmColors.line),
                              ),
                              child: const Center(
                                widthFactor: 1,
                                child: Text(
                                  'No photo',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontFamily: RhythmType.family,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: RhythmColors.accentSoftText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A top corner of the frame, as on a camera.
class _Corner extends StatelessWidget {
  const _Corner({required this.left});

  final bool left;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        border: Border(
          top: Viewfinder._corner,
          left: left ? Viewfinder._corner : BorderSide.none,
          right: left ? BorderSide.none : Viewfinder._corner,
        ),
        borderRadius: left
            ? const BorderRadius.only(topLeft: Radius.circular(8))
            : const BorderRadius.only(topRight: Radius.circular(8)),
      ),
    );
  }
}
