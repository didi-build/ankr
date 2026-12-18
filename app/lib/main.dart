// Ankr for Android, in Flutter (ADR 0029). This first version is the frame only: the Rhythm look
// and an empty Today. Screens, sign-in and the local database arrive in the following PRs.

import 'package:material_ui/material_ui.dart';

import 'theme/rhythm.dart';

void main() {
  runApp(const AnkrApp());
}

class AnkrApp extends StatelessWidget {
  const AnkrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ankr',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: RhythmType.family,
        scaffoldBackgroundColor: RhythmColors.ground,
        colorScheme: ColorScheme.fromSeed(
          seedColor: RhythmColors.accent,
          primary: RhythmColors.accentText,
          surface: RhythmColors.surface,
          onSurface: RhythmColors.ink,
        ),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      home: const _Frame(),
    );
  }
}

/// A placeholder Today until the real screen is ported.
class _Frame extends StatelessWidget {
  const _Frame();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('TODAY', style: RhythmType.kick),
              SizedBox(height: 6),
              Text(
                'Ankr',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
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
