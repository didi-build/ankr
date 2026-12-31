// Seam: the nudge list built on the phone (lib/view/nudge_list.dart), pure. Proves it has the
// shape `GET /api/nudges` answers (what NudgeList.java reads), that Nudges off empties the list
// but keeps the settings for the alarm code, and that Going to bed waiting to send ends the day.

import 'package:ankr/core/alerts.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/nudge_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show at, mondayAnswer, zone;

void main() {
  initTimeZones();
  final day = DayView.fromJson(mondayAnswer());
  final clock = FixedClock(at('2026-12-14T14:22'));

  Map<String, Object?> list({
    AlertSettings alerts = defaultAlerts,
    int? pendingCloseAt,
  }) => nudgeListFor(
    day,
    alerts: alerts,
    zone: zone,
    cutoffMinutes: 300,
    clock: clock,
    pendingCloseAt: pendingCloseAt,
    routines: null,
  );

  test('has the shape GET /api/nudges answers', () {
    final l = list();
    expect(l.keys, [
      'type',
      'version',
      'nudges',
      'tomorrowMorning',
      'alerts',
      'logs',
    ]);
    expect((l['type'], l['version']), ('ankr.nudges', 1));
    final first = (l['nudges']! as List).first as Map;
    expect(first.keys, ['id', 'at', 'title', 'body', 'actions', 'since']);
    final alerts = l['alerts']! as Map;
    expect((alerts['notifications']! as Map)['on'], isTrue);
    expect(alerts['nudgeAfterMinutes'], 180);
  });

  test('Nudges off: no nudges, settings still there', () {
    final l = list(alerts: setNudges(defaultAlerts, false));
    expect(l['nudges'], isEmpty);
    expect((l['alerts']! as Map)['nudgesOn'], isFalse);
    expect(l['tomorrowMorning'], isNotNull);
  });

  test('Going to bed waiting to send ends the day’s nudges', () {
    final l = list(pendingCloseAt: at('2026-12-14T14:00'));
    expect([
      for (final n in l['nudges']! as List)
        if (((n as Map)['at'] as int) > clock.now()) n,
    ], isEmpty);
  });
}
