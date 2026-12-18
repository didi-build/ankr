// Golden tests here allow a sliver of difference (0.5% of pixels), so a screen drawn on a CI runner
// still matches one drawn on another Linux machine where anti-aliasing lands a shade apart. A real
// change to a screen moves far more than that.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _tolerance = 0.005;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final local = goldenFileComparator;
  if (local is LocalFileComparator) {
    goldenFileComparator = _TolerantComparator(
      local.basedir.resolve('golden_test.dart'),
    );
  }
  await testMain();
}

class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
