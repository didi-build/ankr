// What was eaten, for tests of plans that ask when to eat (ADR 0047).

import 'package:ankr/view/eating.dart';

/// Without a gap between meals none is ever due: nothing is asked.
const noMeals = DayMeals(day: '2026-12-14', gap: 0);
