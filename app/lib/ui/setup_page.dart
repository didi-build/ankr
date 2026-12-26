// The parts of a page that sets something up from the + button (ADR 0043, 0044): a page over the whole
// app that slides in, the link back, white cards on the ground, and a foot that always says what the
// button on it will do.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../theme/rhythm_icon.dart';
import '../theme/rhythm_icons.g.dart';
import 'press.dart';

/// Shows [page] over the app; true once it did what it is for.
Future<bool> pushSetupPage(BuildContext context, Widget page) async {
  final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final duration = still ? Duration.zero : const Duration(milliseconds: 280);
  return await Navigator.of(context, rootNavigator: true).push<bool>(
        PageRouteBuilder<bool>(
          transitionDuration: duration,
          reverseTransitionDuration: duration,
          pageBuilder: (_, _, _) => page,
          transitionsBuilder: (_, animation, _, child) => SlideTransition(
            position: Tween(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).chain(CurveTween(curve: RhythmCurves.easeOut)).animate(animation),
            child: child,
          ),
        ),
      ) ??
      false;
}

/// "‹ ADD": back to where it was opened from.
class SetupBack extends StatelessWidget {
  const SetupBack({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Press(
      onTap: onTap,
      label: 'Back',
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 8),
            const RhythmIcon(
              RhythmIcons.back,
              size: 18,
              color: RhythmColors.inkMuted,
            ),
            const SizedBox(width: 4),
            Text(label, style: RhythmType.kick),
            const SizedBox(width: 8),
          ],
        ),
      ),
    ),
  );
}

class SetupCard extends StatelessWidget {
  const SetupCard(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class SetupFoot extends StatelessWidget {
  const SetupFoot({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      20,
      14,
      20,
      20 + MediaQuery.paddingOf(context).bottom,
    ),
    decoration: const BoxDecoration(
      color: RhythmColors.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      boxShadow: [
        BoxShadow(
          color: Color(0x1F042F2B),
          offset: Offset(0, -6),
          blurRadius: 24,
        ),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

const setupBig = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 34,
  height: 1.15,
  fontWeight: FontWeight.w800,
  letterSpacing: 34 * -0.02,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const setupLabel = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  height: 1.35,
  fontWeight: FontWeight.w700,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const setupStrong = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  height: 1.35,
  fontWeight: FontWeight.w800,
  color: RhythmColors.ink,
  fontFeatures: RhythmType.tabular,
);

const setupSmall = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 13,
  height: 1.35,
  fontWeight: FontWeight.w500,
  color: RhythmColors.inkMuted,
  fontFeatures: RhythmType.tabular,
);

const setupLink = TextStyle(
  fontFamily: RhythmType.family,
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: RhythmColors.accentText,
);
