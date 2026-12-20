// The shared engine of the planners that keep something on the phone in step with what the app
// knows (the nudge alarms, ADR 0029; the home screen widget, ADR 0030; the routine alarms,
// ADR 0031): whenever the kept answers, the outbox, the zone or the sign-in change, it builds its
// JSON and hands it to the phone once per burst of changes, skipping an unchanged one. Signing out
// clears it. [TodayPlanner] builds from today on the phone.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../auth/sign_in.dart';
import '../core/types.dart';
import 'api.dart';
import 'data_cache.dart';
import 'outbox.dart';
import 'today_on_phone.dart';

/// Hands a planner's JSON to the phone; null clears what it holds.
typedef PhoneSink = Future<void> Function(String? json);

abstract class PhonePlanner {
  PhonePlanner({
    required this.cache,
    required this.api,
    required this.outbox,
    required this.zone,
    required this.signIn,
    required this.clock,
    required this.sink,
  });

  final DataCache cache;
  final AnkrApi api;
  final Outbox outbox;
  final ValueListenable<String> zone;
  final SignInFlow signIn;
  final Clock clock;
  final PhoneSink sink;

  /// This planner's JSON while signed in; null when not enough is known yet.
  @protected
  Object? buildSignedIn();

  /// The last JSON handed over ('' once cleared), so an unchanged plan isn't sent again.
  String? _sent;
  bool _due = false;

  late final Listenable _sources = Listenable.merge([
    cache,
    outbox,
    zone,
    signIn,
  ]);

  void start() {
    _sources.addListener(_schedule);
    _schedule();
  }

  void dispose() => _sources.removeListener(_schedule);

  /// Plans once per burst of changes.
  void _schedule() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      final json = plan();
      if (json == null || json == _sent) return;
      _sent = json;
      unawaited(sink(json.isEmpty ? null : json));
    });
  }

  /// The JSON to hand over now: '' to clear (signed out), null to leave the phone as it is (not
  /// enough known yet).
  @visibleForTesting
  String? plan() {
    if (signIn.step != SignInStep.signedIn) return _sent == null ? null : '';
    final built = buildSignedIn();
    return built == null ? null : jsonEncode(built);
  }
}

/// A planner that builds from today on the phone (settings and today's day known).
abstract class TodayPlanner extends PhonePlanner {
  TodayPlanner({
    required super.cache,
    required super.api,
    required super.outbox,
    required super.zone,
    required super.signIn,
    required super.clock,
    required super.sink,
  });

  /// This planner's JSON for [today].
  @protected
  Object? build(PhoneToday today);

  @override
  Object? buildSignedIn() {
    final today = todayOnPhone(
      cache: cache,
      api: api,
      outbox: outbox,
      zone: zone.value,
      clock: clock,
    );
    return today == null ? null : build(today);
  }
}
