// The speed readout in the Developer log (ADR 0029, phase 6): how long the app took to open and
// how many frames missed their slot. Flutter hands over the timing of every drawn frame; this keeps
// three numbers (frames, slow ones, the slowest) and the app reports them to the phone, which shows
// them with the open time it measured itself (AlarmsChannel.kt, DevLogActivity).

import 'dart:ui' show FrameTiming;

/// A frame slower than this missed a 60 Hz screen's slot.
const slowFrameMicros = 16667;

/// Frames drawn since the app opened.
typedef FrameStats = ({int frames, int slow, int worstMs});

class SpeedMeter {
  int _frames = 0;
  int _slow = 0;
  int _worstMicros = 0;

  FrameStats get stats =>
      (frames: _frames, slow: _slow, worstMs: (_worstMicros / 1000).round());

  /// Flutter's frame timings (SchedulerBinding.addTimingsCallback).
  void addTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      addFrame(t.totalSpan.inMicroseconds);
    }
  }

  /// One frame, from the start of its build to the end of its raster.
  void addFrame(int micros) {
    _frames++;
    if (micros > slowFrameMicros) _slow++;
    if (micros > _worstMicros) _worstMicros = micros;
  }
}
