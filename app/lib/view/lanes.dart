// Where each log goes on a Days strip (Looking back › Photos); the twin of
// components/day-strip/lanes.ts (Didi picked option B, 2026-12-17). The strip's line runs 6 am
// to 2 am the next day, and every log keeps a dot at its true time on that line. The photo and
// time sit above the line for the 1st, 3rd, 5th... log and below it for the 2nd, 4th..., so close
// neighbours never share a spot. Within one side, photos keep at least [minGap] px apart: when a
// photo has to slide over, its stem leans back to its dot.

import 'dart:math' as math;

enum Lane { above, below }

typedef LogPlace = ({
  Lane lane,

  /// Centre of the dot on the line, in px from the strip's left edge.
  double dotX,

  /// Centre of the photo and its time, in px from the strip's left edge.
  double itemX,
});

/// Width of a photo stack plus room for its count badge.
const itemWidth = 38.0;

/// Smallest distance between two photo centres on the same side of the line.
const minGap = 54.0;

/// Dot size; dots sit this far in from the strip's edges at 6 am and 2 am.
const _dot = 10.0;

/// Where a time sits on the line: 6 am at the left edge, 2 am the next day at the right.
double dotX(double hour, double width) {
  final f = ((hour - 6) / 20).clamp(0.0, 1.0);
  return _dot / 2 + f * (width - _dot);
}

/// Spreads one side's photos so each is at least [gap] from the next and all stay inside.
List<double> _spread(List<double> wanted, double width, double gap) {
  const lo = itemWidth / 2;
  final hi = width - itemWidth / 2;
  final out = <double>[];
  for (final x in wanted) {
    out.add(out.isEmpty ? math.max(lo, x) : math.max(x, out.last + gap));
  }
  // Pull back from the right edge, keeping the gap, if the push ran past it.
  for (var i = out.length - 1; i >= 0; i--) {
    final limit = i == out.length - 1 ? hi : out[i + 1] - gap;
    out[i] = math.min(out[i], limit);
  }
  return out;
}

/// Places a day's logs, given their hours (in order) and the strip's width in px.
List<LogPlace> placeLogs(
  List<double> hours,
  double width, [
  double gap = minGap,
]) {
  final dots = [for (final h in hours) dotX(h, width)];
  final lanes = [
    for (var i = 0; i < dots.length; i++) i.isEven ? Lane.above : Lane.below,
  ];
  final items = [...dots];
  for (final lane in Lane.values) {
    final idx = [
      for (var i = 0; i < dots.length; i++)
        if (lanes[i] == lane) i,
    ];
    final xs = _spread([for (final i in idx) dots[i]], width, gap);
    for (var k = 0; k < idx.length; k++) {
      items[idx[k]] = xs[k];
    }
  }
  return [
    for (var i = 0; i < dots.length; i++)
      (lane: lanes[i], dotX: dots[i], itemX: items[i]),
  ];
}
