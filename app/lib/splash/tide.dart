// The splash's tide (src/app/splash.ts, ADR 0024 "Drop and settle"): the warm ground rises from
// the bottom, uncovering the first screen, and how high it has risen IS the loading progress. It
// creeps while loading and glides to the top once the first screen is ready; there is no timed
// exit. Pure, so it is unit-tested.

import 'dart:math' as math;

/// The anchor's drop: the tide never moves before it has landed.
const anchorLandsMs = 650;

/// If the first screen never says it is ready (a hung request), show it anyway.
const giveUpMs = 8000;

/// How quickly the tide follows its goal while loading, and for the last stretch once ready.
const followLoadingS = 0.55;
const followFinishS = 0.22;

/// The highest the tide creeps before the first screen is ready.
const _creepCeiling = 0.88;

/// How long the creep takes to cover most of the way to its ceiling.
const _creepMs = 2600;

/// Where the tide is heading (0 = bottom, 1 = top) [sinceStartMs] after the tide started. In the
/// app the code and fonts are already there (the web's first two steps), so only the screen is
/// waited for.
double tideGoal({required bool screenReady, required double sinceStartMs}) {
  if (screenReady) return 1;
  const floor = 0.55;
  final creep = 1 - math.exp(-math.max(0, sinceStartMs) / _creepMs);
  return floor + (_creepCeiling - floor) * creep;
}

/// The tide's height and speed.
typedef Tide = ({double level, double speed});

/// One frame of a critically damped follow toward [goal] ("smooth damp"): it speeds up and slows
/// down smoothly however the goal moves, never overshoots, and never goes down (water does not
/// fall back while loading).
Tide followTide(Tide tide, double goal, double smoothTimeS, double dtS) {
  final omega = 2 / smoothTimeS;
  final x = omega * dtS;
  final decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
  final change = tide.level - goal;
  final temp = (tide.speed + omega * change) * dtS;
  var speed = (tide.speed - omega * temp) * decay;
  var level = goal + (change + temp) * decay;
  if ((goal - tide.level > 0) == (level > goal)) {
    level = goal;
    speed = 0;
  }
  if (level < tide.level) {
    level = tide.level;
    speed = 0;
  }
  return (level: level, speed: speed);
}
