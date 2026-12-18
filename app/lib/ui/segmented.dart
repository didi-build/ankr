// Rhythm's two-way segmented control (components/segmented; Days: Photos / Trends). The white
// pill glides to the tapped option and stretches on the way (glide.dart, as the nav).

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../shell/glide.dart';
import '../theme/rhythm.dart';

class Segmented extends StatefulWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    this.onChanged,
  });

  /// Exactly two options, left then right.
  final (String, String) options;
  final String value;
  final ValueChanged<String>? onChanged;

  @override
  State<Segmented> createState() => _SegmentedState();
}

class _SegmentedState extends State<Segmented>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late int _at = _index(widget.value);
  int _from = 0;

  /// Milliseconds into the glide, or null at rest.
  double? _ms;

  int _index(String value) => value == widget.options.$2 ? 1 : 0;

  @override
  void didUpdateWidget(Segmented old) {
    super.didUpdateWidget(old);
    final to = _index(widget.value);
    if (to == _at) return;
    _from = _at;
    _at = to;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _ms = null;
      return;
    }
    _ms = 0;
    _ticker
      ..stop()
      ..start();
  }

  void _tick(Duration elapsed) {
    final ms = elapsed.inMicroseconds / 1000;
    setState(() => _ms = ms >= glideLeadMs + glideLagMs ? null : ms);
    if (_ms == null) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (left, right) = widget.options;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE9E9E5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final half = box.maxWidth / 2;
          Edges rest(int i) => (left: i * half, right: (i + 1) * half);
          final ms = _ms;
          final edges = ms == null
              ? rest(_at)
              : glideEdges(rest(_from), rest(_at), ms);
          return Stack(
            children: [
              Positioned(
                left: edges.left,
                width: edges.right - edges.left,
                top: 0,
                bottom: 0,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1F000000),
                        offset: Offset(0, 1),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final option in [left, right])
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: option == widget.value,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onChanged?.call(option),
                          child: Center(
                            child: Text(
                              option,
                              style: const TextStyle(
                                fontFamily: RhythmType.family,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: RhythmColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
