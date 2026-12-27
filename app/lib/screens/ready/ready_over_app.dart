// The running get-ready list over the whole app (ADR 0045): a small header at the top of every
// screen, setup pages and sheets too, which makes room for it. It steps aside while the full list
// is open. While the app is away the list floats over other apps (ReadyFloat.java), whether it was open
// in full or small.

import 'package:flutter/widgets.dart';

import '../../alarms/phone_ready.dart';
import '../../app_services.dart';
import '../../links/app_links.dart';
import '../../shell/routes.dart';
import '../../ui/minute_tick.dart';
import 'ready_header.dart';

class ReadyOverApp extends StatefulWidget {
  const ReadyOverApp({
    super.key,
    required this.services,
    required this.onOpen,
    required this.child,
  });

  final AppServices services;

  /// Opens run [runId]'s full list.
  final ValueChanged<String> onOpen;

  /// The app's navigator, with every page and sheet in it.
  final Widget child;

  @override
  State<ReadyOverApp> createState() => _ReadyOverAppState();
}

class _ReadyOverAppState extends State<ReadyOverApp> {
  late final AppLifecycleListener _lifecycle;

  AppServices get _services => widget.services;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _services.running.appHidden,
      onShow: _services.running.appShown,
    );
    _services.running.refresh().ignore();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _services.running.unwatched();
    super.dispose();
  }

  Future<void> _swipe(ReadyAction action) async {
    // Eating is done by logging it (ADR 0047).
    if (action == ReadyAction.done && (_services.running.run?.toLog ?? false)) {
      _services.links.put(const AppLink(AppPage.add));
      return;
    }
    final after = await _services.running.swipe(action);
    // The last step was taken: the full list says so, and closes itself.
    if (mounted && after != null && after.done && !after.unanswered) {
      widget.onOpen(after.id);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _services.running,
      _services.readyRun,
      _services.signIn,
    ]),
    child: widget.child,
    builder: (context, app) {
      final run = _services.running.run;
      final shown =
          run != null && _services.readyRun.value == null && _services.signedIn;
      final media = MediaQuery.of(context);
      // The same widgets around the app either way, so it keeps its state.
      return Column(
        // The header is drawn last, so its shadow falls on the page.
        verticalDirection: VerticalDirection.up,
        children: [
          Expanded(
            key: const ValueKey('app'),
            child: MediaQuery(
              data: shown ? media.removePadding(removeTop: true) : media,
              child: app!,
            ),
          ),
          if (shown)
            MinuteTick(
              key: const ValueKey('ready-header'),
              clock: _services.clock,
              builder: (context, now) => ReadyHeader(
                run: run,
                now: now,
                onOpen: () => widget.onOpen(run.id),
                onDone: () => _swipe(ReadyAction.done),
                onSkip: () => _swipe(ReadyAction.skip),
              ),
            ),
        ],
      );
    },
  );
}
