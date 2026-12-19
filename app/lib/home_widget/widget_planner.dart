// Keeps the home screen widget in step with today (ADR 0030): whenever the settings, today's day,
// the logs saved here or the sign-in change, it builds the widget's plan (lib/view/home_widget.dart)
// and hands it to the widget on the phone (WidgetChannel.kt), which redraws from it with the app
// closed. Signing out clears it. The planning engine is TodayPlanner.

import 'package:flutter/services.dart';

import '../core/alerts.dart';
import '../core/types.dart';
import '../data/today_on_phone.dart';
import '../data/today_planner.dart';
import '../view/home_widget.dart';

const _channel = MethodChannel('build.didi.ankr/widget');

/// The phone's widget (WidgetChannel.kt).
Future<void> phoneWidgetSink(String? plan) async {
  try {
    if (plan == null) {
      await _channel.invokeMethod<void>('clear');
    } else {
      await _channel.invokeMethod<void>('setPlan', {'plan': plan});
    }
  } on MissingPluginException {
    // Not on a phone (tests, desktop): no widget.
  } on PlatformException {
    // The phone refused the plan; the widget keeps the last one.
  }
}

class WidgetPlanner extends TodayPlanner {
  WidgetPlanner({
    required super.cache,
    required super.api,
    required super.outbox,
    required super.zone,
    required super.signIn,
    required super.clock,
    required super.sink,
  });

  @override
  Object? build(PhoneToday today) => homeWidgetFor(
    today.view,
    zone: today.zone,
    cutoffMinutes: today.settings.dayCutoffMinutes,
    clock: FixedClock(today.now),
    timing: nudgeTiming(today.settings.alerts),
    pendingCloseAt: today.pendingCloseAt,
  );
}
