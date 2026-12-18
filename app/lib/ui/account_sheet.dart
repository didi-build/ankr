// Account (screens/settings/AccountSheet.tsx): the sheet behind My rhythm's person button. It slides
// up over the dimmed page (360 ms) and slides away faster (220 ms) from the grip, the scrim,
// Android's back (through [AccountSheetState.close]) or a drag down (the web's sheet-drag.ts):
// the sheet follows the finger and the scrim fades with it; past 110 px or a downward flick it
// closes, otherwise it springs back. The drag starts anywhere on the header, and on the list only
// while the list is at its top, so scrolling the list still works.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'delete_account_button.dart';
import 'person_button.dart';
import 'press.dart';
import 'settings_list.dart';

/// A downward drag past this closes; shorter drags spring back.
const closeDragPx = 110.0;

/// A flick faster than this (px per ms, down) closes, however short.
const closeFlickPxPerMs = 0.5;

/// Whether letting go closes the sheet: [distance] px dragged down, moving at [speed] px per ms.
bool closesOnRelease(double distance, double speed) =>
    distance > 0 && (distance > closeDragPx || speed > closeFlickPxPerMs);

class AccountSheet extends StatefulWidget {
  const AccountSheet({
    super.key,
    required this.name,
    this.pictureUrl,
    this.onClosing,
    this.onClose,
    this.onExport,
    this.exporting = false,
    this.onPrivacy,
    this.signingOut = false,
    this.onSignOut,
    this.deleting = false,
    this.deleteNotice,
    this.onDelete,
    this.appVersion,
    this.onTestNudge,
    this.onDevLog,
  });

  /// Their Google name (or email when Google gave none) and photo.
  final String name;
  final String? pictureUrl;

  /// Closing started.
  final VoidCallback? onClosing;

  /// Closing finished: take the sheet away.
  final VoidCallback? onClose;
  final VoidCallback? onExport;

  /// The export is on its way.
  final bool exporting;
  final VoidCallback? onPrivacy;
  final bool signingOut;
  final VoidCallback? onSignOut;
  final bool deleting;
  final String? deleteNotice;
  final VoidCallback? onDelete;

  /// Inside the Android app: "v1.0.0 (24)". With it comes the Developer section and the version in
  /// the footer.
  final String? appVersion;

  /// Developer: ring a test nudge in 10 seconds.
  final VoidCallback? onTestNudge;

  /// Developer: open the Developer log.
  final VoidCallback? onDevLog;

  @override
  State<AccountSheet> createState() => AccountSheetState();
}

class AccountSheetState extends State<AccountSheet>
    with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 220),
  );

  /// How far the finger has pulled the sheet down, in px; springs back to 0.
  late final AnimationController _pull = AnimationController.unbounded(
    vsync: this,
  );
  final _list = ScrollController();
  bool _closing = false;

  // The drag in progress, if any.
  Offset? _downAt;
  bool? _ours;
  bool _fromHeader = false;
  double _startY = 0;
  Duration? _lastAt;
  double _lastY = 0;
  double _speed = 0;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.status == AnimationStatus.dismissed && !_closing) {
      if (_still) {
        _in.value = 1;
      } else {
        _in.forward();
      }
    }
  }

  void close() {
    if (_closing) return;
    _closing = true;
    widget.onClosing?.call();
    if (_still) {
      _in.value = 0;
      widget.onClose?.call();
      return;
    }
    _in.reverse().whenCompleteOrCancel(() {
      if (mounted) widget.onClose?.call();
    });
  }

  void _down(PointerDownEvent e) {
    _downAt = e.position;
    _ours = null;
    _speed = 0;
    _lastAt = e.timeStamp;
    _lastY = e.position.dy;
  }

  void _move(PointerMoveEvent e) {
    final from = _downAt;
    if (from == null || _ours == false || _closing) return;
    final d = e.position - from;
    if (_ours == null) {
      if (d.dx.abs() < 6 && d.dy.abs() < 6) return;
      final atTop =
          _fromHeader || !_list.hasClients || _list.position.pixels <= 0;
      _ours = d.dy > 0 && d.dy.abs() > d.dx.abs() && atTop;
      if (_ours != true) return;
      // Count from here, so the sheet doesn't jump by the slop.
      _startY = e.position.dy;
      _pull.stop();
    }
    final last = _lastAt;
    final ms = last == null ? 0 : (e.timeStamp - last).inMicroseconds / 1000;
    _speed = ms > 0 ? (e.position.dy - _lastY) / ms : 0;
    _lastAt = e.timeStamp;
    _lastY = e.position.dy;
    _pull.value = (e.position.dy - _startY).clamp(0, double.infinity);
    // The list stays at its top while the sheet moves.
    if (_list.hasClients && _list.position.pixels != 0) _list.jumpTo(0);
  }

  void _up(PointerEvent e) {
    final ours = _ours == true;
    _downAt = null;
    _ours = null;
    _fromHeader = false;
    if (!ours) return;
    if (closesOnRelease(_pull.value, _speed)) {
      close();
    } else {
      _pull.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: RhythmCurves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _pull.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final height = MediaQuery.sizeOf(context).height - insets.top - 40;
    final sheet = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Account',
      child: Container(
        decoration: const BoxDecoration(
          color: RhythmColors.ground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Color(0x66000000),
              offset: Offset(0, -20),
              blurRadius: 50,
              spreadRadius: -24,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Listener(
              onPointerDown: (_) => _fromHeader = true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Press(
                      onTap: close,
                      label: 'Close Account',
                      child: SizedBox(
                        height: 44,
                        width: double.infinity,
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 5,
                            decoration: BoxDecoration(
                              color: RhythmColors.rail,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Text('Account', style: RhythmType.headline),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _list,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 4, 16, 20 + insets.bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                      child: Row(
                        spacing: 14,
                        children: [
                          PersonAvatar(
                            name: widget.name,
                            pictureUrl: widget.pictureUrl,
                            size: 64,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Text(
                                  widget.name,
                                  style: const TextStyle(
                                    fontFamily: RhythmType.family,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: RhythmColors.ink,
                                  ),
                                ),
                                const Text(
                                  'Signed in with Google',
                                  style: TextStyle(
                                    fontFamily: RhythmType.family,
                                    fontSize: 13.5,
                                    color: RhythmColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SettingsSection(
                      title: 'Your data',
                      rows: [
                        SettingsLinkRow(
                          label: 'Export my data',
                          value: widget.exporting ? 'Saving…' : null,
                          onTap: widget.exporting ? null : widget.onExport,
                        ),
                        SettingsLinkRow(
                          label: 'Privacy',
                          onTap: widget.onPrivacy,
                        ),
                      ],
                    ),
                    if (widget.appVersion case final version?)
                      SettingsSection(
                        title: 'Developer',
                        rows: [
                          SettingsTextRow(label: 'Android app', value: version),
                          SettingsLinkRow(
                            label: 'Test nudge',
                            hint: 'Rings in 10 seconds, with your alarm settings.',
                            onTap: widget.onTestNudge,
                          ),
                          SettingsLinkRow(
                            label: 'Developer log',
                            onTap: widget.onDevLog,
                          ),
                        ],
                      ),
                    _SignOutButton(
                      busy: widget.signingOut,
                      onTap: widget.onSignOut,
                    ),
                    DeleteAccountButton(
                      deleting: widget.deleting,
                      notice: widget.deleteNotice,
                      onDelete: widget.onDelete,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        widget.appVersion == null
                            ? 'Signing out keeps your entries.'
                            : 'Signing out keeps your entries. Ankr app ${widget.appVersion}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: RhythmType.family,
                          fontSize: 12.5,
                          color: RhythmColors.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return AnimatedBuilder(
      animation: Listenable.merge([_in, _pull]),
      builder: (context, child) {
        final t = _closing
            ? RhythmCurves.easeOut.transform(_in.value)
            : RhythmCurves.easeSheet.transform(_in.value);
        final pulled = _pull.value;
        final scrim = _in.value * (1 - (pulled / height).clamp(0.0, 1.0));
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: close,
                child: ColoredBox(
                  color: Color.fromRGBO(13, 13, 13, 0.4 * scrim),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: height,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * height + pulled),
                child: child,
              ),
            ),
          ],
        );
      },
      child: Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: sheet,
      ),
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.busy, this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: busy ? null : onTap,
    label: busy ? 'Signing out…' : 'Sign out',
    child: Container(
      height: 56,
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RhythmColors.ink, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        busy ? 'Signing out…' : 'Sign out',
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: busy ? RhythmColors.inkMuted : RhythmColors.ink,
        ),
      ),
    ),
  );
}
