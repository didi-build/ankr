// A stand-in for each page until its real screen is ported (phase 4 of ADR 0029). It shows the
// page's name in the Rhythm look, so the frame (nav, swipe, transitions) can be tried on a phone.

import 'package:flutter/widgets.dart';

import '../shell/app_shell.dart';
import '../shell/nav_bar.dart';
import '../shell/routes.dart';
import '../theme/rhythm.dart';
import '../ui/rhythm_button.dart';

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.page});

  final AppPage page;

  static const _titles = {
    AppPage.today: ('TODAY', 'Today'),
    AppPage.days: ('LOOKING BACK', 'Days'),
    AppPage.add: ('ADD', 'Log food'),
    AppPage.settings: ('SETTINGS', 'My rhythm'),
  };

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final (kick, title) = _titles[page]!;
    return ColoredBox(
      color: RhythmColors.ground,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, navBarHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kick, style: RhythmType.kick),
              const SizedBox(height: 6),
              Text(
                title,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  letterSpacing: 40 * -0.02,
                  color: RhythmColors.ink,
                ),
              ),
              const Spacer(),
              if (page == AppPage.today)
                RhythmButton(
                  label: 'My rhythm',
                  variant: RhythmButtonVariant.quiet,
                  onPressed: () => shell.go(AppPage.settings),
                ),
              if (page == AppPage.settings)
                RhythmButton(
                  label: 'Back',
                  variant: RhythmButtonVariant.quiet,
                  onPressed: () => shell.go(AppPage.today),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
