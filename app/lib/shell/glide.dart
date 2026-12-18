// The tap pill glide (components/rhythm-base/pill-glide.ts, Didi 2026-12-17): when the selection
// moves, the white pill glides to the tapped item and stretches on the way. The edge facing the
// target leaves first; the far edge follows a beat later.

import '../theme/rhythm.dart';

/// The leading edge's travel time.
const glideLeadMs = 240;

/// How long the trailing edge waits before it follows. Total glide: lead + lag.
const glideLagMs = 70;

/// A pill's left and right edges, in px from its resting origin.
typedef Edges = ({double left, double right});

/// Where the pill's edges are [elapsedMs] into a glide from [from] to [to].
Edges glideEdges(Edges from, Edges to, double elapsedMs) {
  double ease(double t) => RhythmCurves.easeOut.transform(t.clamp(0, 1));
  final lead = ease(elapsedMs / glideLeadMs);
  final trail = ease((elapsedMs - glideLagMs) / glideLeadMs);
  final rightward = to.left >= from.left;
  final pl = rightward ? trail : lead;
  final pr = rightward ? lead : trail;
  return (
    left: from.left + (to.left - from.left) * pl,
    right: from.right + (to.right - from.right) * pr,
  );
}
