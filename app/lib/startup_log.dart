// Opening the app, step by step, into the Developer log (StartupChannel.kt). Didi's phone got stuck
// on the plain launch screen with nothing in the log to say where; these steps, with the phone's
// own (screen created, first frame drawn), show the last one reached.

import 'package:flutter/services.dart';

const _channel = MethodChannel('build.didi.ankr/startup');

/// Notes [what] in the Developer log. Never waits and never fails: the log must not slow or
/// break opening the app (and tests have no phone to answer).
void startupStep(String what) {
  _channel.invokeMethod<void>('step', what).then((_) {}, onError: (_) {});
}
