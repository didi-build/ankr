// Seam: My rhythm's view model (lib/view/rhythm.dart), pure. The switch rules themselves are
// lib/core/alerts.dart, checked against the TypeScript by test/core_cases_test.dart.

import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/core/alerts.dart';
import 'package:ankr/view/rhythm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shows the defaults as the web does', () {
    final r = RhythmView(defaultAlerts);
    expect(r.nudges, isTrue);
    expect(r.notifications, isTrue);
    expect(r.alarms, isTrue);
    expect(r.nudgeAfter, (value: '3 h', atLeast: false, atMost: false));
    expect(r.softReminder, (value: '4 h', atLeast: true, atMost: false));
    expect(r.stopNudgesAt, '12:00 am');
    expect(r.snoozeFor, '30 min');
    expect(r.popupHint, contains('alarm’s large banner'));
  });

  test('Nudges off shows both channels off and keeps their values', () {
    final off = toggled(defaultAlerts, RhythmSwitch.nudges);
    final r = RhythmView(off);
    expect((r.nudges, r.notifications, r.alarms), (false, false, false));
    expect(r.notificationsNote, 'Off because nudges are off.');
    expect(r.alarmsNote, 'Off because nudges are off.');
    expect(r.nudgesNote, startsWith('Off: no reminders.'));
    final back = RhythmView(toggled(off, RhythmSwitch.nudges));
    expect((back.notifications, back.alarms), (true, true));
  });

  test('turning Alarms on while Nudges is off turns Nudges on', () {
    final off = toggled(defaultAlerts, RhythmSwitch.nudges);
    final r = RhythmView(toggled(off, RhythmSwitch.alarms));
    expect((r.nudges, r.alarms), (true, true));
  });

  test('the bar and the pop-up both off is Notifications off', () {
    var a = toggled(defaultAlerts, RhythmSwitch.bar);
    expect(RhythmView(a).notifications, isTrue);
    a = toggled(a, RhythmSwitch.popup);
    final r = RhythmView(a);
    expect(r.notifications, isFalse);
    expect(r.notificationsNote, 'Off: no banners. Alarms still ring.');
    expect(r.alarmsNote, startsWith('Locked phone'));
  });

  test('the small switches flip only themselves', () {
    final a = defaultAlerts;
    expect(toggled(a, RhythmSwitch.pinned).notifications.pinned, isTrue);
    expect(
      toggled(a, RhythmSwitch.notificationVibrate).notifications.vibrate,
      isFalse,
    );
    expect(toggled(a, RhythmSwitch.alarmVibrate).alarms.vibrate, isFalse);
    final louder = toggled(a, RhythmSwitch.louder);
    expect(louder.alarms.louder, isFalse);
    expect(louder.alarms.on, isTrue);
    expect(louder.notifications.toJson(), a.notifications.toJson());
  });

  test('steppers stop at their ends', () {
    var a = defaultAlerts;
    a = stepTiming(a, TimingStepper.nudgeAfter, -1);
    final r = RhythmView(a);
    expect(r.nudgeAfter, (value: '2 h', atLeast: true, atMost: false));
    a = stepTiming(a, TimingStepper.softReminder, 1);
    a = stepTiming(a, TimingStepper.softReminder, 1);
    expect(RhythmView(a).softReminder.atMost, isTrue);
  });

  test('hours and clock words', () {
    expect(hours(150), '2 h 30 min');
    expect(minuteClock(300), '5:00 am');
    expect(minuteClock(21 * 60, short: true), '9 pm');
    expect(minuteClock(21 * 60 + 30, short: true), '9:30 pm');
  });

  group('the Android permission step', () {
    const all = {'notifications', 'overlay', 'fullscreen', 'exact'};
    final alarmsOff = toggled(defaultAlerts, RhythmSwitch.alarms);

    test('alarms need both the banner and the full-screen permission', () {
      expect(channelAllowed({'overlay'}, AlertChannel.alarms), isFalse);
      expect(
        channelAllowed({'overlay', 'fullscreen'}, AlertChannel.alarms),
        isTrue,
      );
      expect(channelAllowed({'overlay'}, AlertChannel.notifications), isFalse);
      expect(missingFor({'overlay'}, AlertChannel.alarms), [
        PhonePermission.fullscreen,
      ]);
    });

    test('turning a channel on asks Android for one missing permission', () {
      expect(
        permissionToAsk(alarmsOff, RhythmSwitch.alarms, {'notifications'}),
        PhonePermission.overlay,
      );
      expect(
        permissionToAsk(alarmsOff, RhythmSwitch.alarms, {'overlay'}),
        PhonePermission.fullscreen,
      );
      expect(permissionToAsk(alarmsOff, RhythmSwitch.alarms, all), isNull);
      expect(
        permissionToAsk(alarmsOff, RhythmSwitch.alarms, null),
        isNull,
        reason: 'off a phone there is nothing to ask',
      );
      expect(
        permissionToAsk(defaultAlerts, RhythmSwitch.alarms, {}),
        isNull,
        reason: 'turning a channel off never asks',
      );
    });

    test('Nudges on brings both channels back, notifications asked first', () {
      final off = toggled(defaultAlerts, RhythmSwitch.nudges);
      expect(
        permissionToAsk(off, RhythmSwitch.nudges, {}),
        PhonePermission.notifications,
      );
      expect(
        permissionToAsk(off, RhythmSwitch.nudges, {'notifications'}),
        PhonePermission.overlay,
      );
    });

    test('a channel on shows one line per missing permission', () {
      final view = RhythmView(defaultAlerts, perms: {'notifications'});
      expect(view.notificationsMissing, isEmpty);
      expect(view.alarmsMissing, [
        PhonePermission.overlay,
        PhonePermission.fullscreen,
      ]);
      expect(
        RhythmView(
          defaultAlerts,
          perms: {'notifications', 'overlay'},
        ).alarmsMissing,
        [PhonePermission.fullscreen],
      );
      expect(RhythmView(alarmsOff, perms: {}).alarmsMissing, isEmpty);
      expect(RhythmView(defaultAlerts).alarmsMissing, isEmpty);
    });

    test('each line names the switch as the phone’s settings call it', () {
      expect(
        grantText(PhonePermission.overlay),
        contains('Display over other apps'),
      );
      expect(
        grantText(PhonePermission.fullscreen),
        contains('Full screen alerts'),
      );
    });
  });
}
