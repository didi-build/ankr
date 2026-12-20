// The app's own pages, as a nudge opens them (AppLinks.java): `ankr://app/add` (Log food),
// `ankr://app/` (Today), `ankr://app/?bed=<day>` (Going to bed, ADR 0022) and
// `ankr://app/ready?run=<id>` (a commitment alarm's Start, ADR 0031). MainActivity keeps
// the link it was opened with (LinksChannel.kt) until the Flutter side takes it, at launch or when
// a nudge opens the app that is already running. The shell then moves to the page; a Going to bed
// link closes that day first, through the outbox, so it works with no signal.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/local_time.dart';
import '../shell/routes.dart';

/// A page a link asks for, and the day to close when it is Going to bed.
@immutable
class AppLink {
  const AppLink(this.page, {this.bedDay, this.readyRun});

  final AppPage page;

  /// The day to close (Going to bed), or null.
  final String? bedDay;

  /// The commitment alarm run whose get-ready checklist to open over the page, or null.
  final String? readyRun;

  @override
  bool operator ==(Object other) =>
      other is AppLink &&
      other.page == page &&
      other.bedDay == bedDay &&
      other.readyRun == readyRun;

  @override
  int get hashCode => Object.hash(page, bedDay, readyRun);

  @override
  String toString() => 'AppLink($page, bedDay: $bedDay, readyRun: $readyRun)';
}

/// The page [uri] asks for, or null when it isn't one of the app's own pages.
AppLink? parseAppLink(String uri) {
  final Uri parsed;
  try {
    parsed = Uri.parse(uri);
  } on FormatException {
    return null;
  }
  if (parsed.scheme != 'ankr' || parsed.host != 'app') return null;
  return switch (parsed.path) {
    '/add' => const AppLink(AppPage.add),
    // A commitment alarm's Start (CommitmentAlarms.java, ADR 0031): the get-ready checklist,
    // over Today.
    '/ready' => switch (parsed.queryParameters['run']) {
      final String run when run.isNotEmpty => AppLink(
        AppPage.today,
        readyRun: run,
      ),
      _ => const AppLink(AppPage.today),
    },
    '' ||
    '/' => AppLink(AppPage.today, bedDay: _day(parsed.queryParameters['bed'])),
    _ => null,
  };
}

String? _day(String? day) {
  if (day == null) return null;
  try {
    parseDayKey(day);
    return day;
  } on RangeError {
    return null;
  }
}

/// Takes the link the phone holds, if any (the method channel on the phone, a fake in tests).
typedef LinkSource = Future<String?> Function();

const _channel = MethodChannel('build.didi.ankr/links');

Future<String?> phoneTakeLink() async {
  try {
    return await _channel.invokeMethod<String>('take');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

/// Calls [onChanged] whenever the phone has a new link (a nudge opened the running app).
void listenForPhoneLinks(VoidCallback onChanged) {
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'changed') onChanged();
  });
}

/// The link waiting for the shell. The newest wins: two nudge taps before the app draws open the
/// page of the second.
class AppLinkInbox extends ChangeNotifier {
  AppLink? _waiting;

  bool get hasLink => _waiting != null;

  void put(AppLink link) {
    _waiting = link;
    notifyListeners();
  }

  /// The waiting link, now taken: it opens its page once.
  AppLink? take() {
    final link = _waiting;
    _waiting = null;
    return link;
  }
}
