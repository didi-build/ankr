// Unit seam: the frame counts behind the Developer log's speed readout.

import 'package:ankr/alarms/speed_meter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counts frames, the ones that missed a 60 Hz slot, and the slowest', () {
    final meter = SpeedMeter();
    expect(meter.stats, (frames: 0, slow: 0, worstMs: 0));
    meter
      ..addFrame(8000)
      ..addFrame(slowFrameMicros)
      ..addFrame(slowFrameMicros + 1)
      ..addFrame(48400);
    expect(meter.stats, (frames: 4, slow: 2, worstMs: 48));
  });
}
