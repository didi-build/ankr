// Widget seam: the app starts and draws its frame in the Rhythm look.

import 'package:ankr/main.dart';
import 'package:ankr/theme/rhythm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('starts on the Today frame with the Rhythm ground', (
    tester,
  ) async {
    await tester.pumpWidget(const AnkrApp());

    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Ankr'), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    final theme = Theme.of(tester.element(find.byType(Scaffold)));
    expect(
      scaffold.backgroundColor ?? theme.scaffoldBackgroundColor,
      RhythmColors.ground,
    );
    expect(theme.textTheme.bodyMedium?.fontFamily, RhythmType.family);
  });
}
