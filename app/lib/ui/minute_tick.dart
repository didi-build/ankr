// Rebuilds its child on every new minute of the clock, and when the app comes back to the screen,
// so countdowns and "so far" lines move (the web's useMinuteClock).

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/types.dart';

class MinuteTick extends StatefulWidget {
  const MinuteTick({super.key, required this.clock, required this.builder});

  final Clock clock;

  /// Called with the time now (UTC ms).
  final Widget Function(BuildContext context, int now) builder;

  @override
  State<MinuteTick> createState() => _MinuteTickState();
}

class _MinuteTickState extends State<MinuteTick> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _tick);
    _schedule();
  }

  void _schedule() {
    final now = widget.clock.now();
    // Just past the next minute, so the minute has surely turned.
    _timer = Timer(Duration(milliseconds: 60000 - now % 60000 + 50), _tick);
  }

  void _tick() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() {});
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.clock.now());
}
