// The sheet that slides up over a dimmed page (My rhythm's Account and a task's details): 360 ms up,
// and away faster (220 ms) from the grip, the scrim, Android's back (through [DragSheetState.close])
// or a drag down (the web's sheet-drag.ts): the sheet follows the finger and the scrim fades with it;
// past 110 px or a downward flick it closes, otherwise it springs back. The drag starts anywhere on
// the header, and on the list only while the list is at its top, so scrolling the list still works.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'press.dart';
import 'sheet_drag.dart';

class DragSheet extends StatefulWidget {
  const DragSheet({
    super.key,
    required this.label,
    required this.header,
    required this.children,
    this.color = RhythmColors.ground,
    this.fits = false,
    this.onClosing,
    this.onClose,
  });

  /// What a screen reader calls it ("Account").
  final String label;

  /// Stays put above the list; a drag on it always moves the sheet.
  final Widget header;

  /// The scrolling part.
  final List<Widget> children;
  final Color color;

  /// As tall as what it holds, instead of nearly the whole screen.
  final bool fits;

  /// Closing started.
  final VoidCallback? onClosing;

  /// Closing finished: take the sheet away.
  final VoidCallback? onClose;

  @override
  State<DragSheet> createState() => DragSheetState();
}

/// Something in a [DragSheet] with a drag of its own (a reorder handle): the sheet stays still.
class NoSheetDrag extends StatelessWidget {
  const NoSheetDrag({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) =>
        context.findAncestorStateOfType<DragSheetState>()?._held = true,
    child: child,
  );
}

class DragSheetState extends State<DragSheet> with TickerProviderStateMixin {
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
  bool _held = false;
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
    // What's being typed is saved as its field loses focus.
    FocusManager.instance.primaryFocus?.unfocus();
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
    _ours = _held ? false : null;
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
    _held = false;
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
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height =
        MediaQuery.sizeOf(context).height - insets.top - 40 - keyboard;
    final list = SingleChildScrollView(
      controller: _list,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 4, 16, 20 + insets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: widget.children,
      ),
    );
    final sheet = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.label,
      child: Container(
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              offset: Offset(0, -20),
              blurRadius: 50,
              spreadRadius: -24,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                      label: 'Close ${widget.label}',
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
                    widget.header,
                  ],
                ),
              ),
            ),
            if (widget.fits) Flexible(child: list) else Expanded(child: list),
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
              bottom: keyboard,
              height: widget.fits ? null : height,
              child: Transform.translate(
                offset: Offset(0, pulled),
                child: FractionalTranslation(
                  translation: Offset(0, 1 - t),
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: sheet,
        ),
      ),
    );
  }
}
