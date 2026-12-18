// Unit seam: the frame's pure rules (lib/shell/routes.dart, glide.dart), the web's
// test/app-stage, transitions and pill-glide tests in Dart.

import 'package:ankr/shell/glide.dart';
import 'package:ankr/shell/routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tabs slide toward their side of the nav; Settings pushes and pops', () {
    expect(transitionFor(AppPage.today, AppPage.days), PageTransition.tabRight);
    expect(transitionFor(AppPage.add, AppPage.days), PageTransition.tabLeft);
    expect(transitionFor(AppPage.days, AppPage.add), PageTransition.tabRight);
    expect(transitionFor(AppPage.days, AppPage.settings), PageTransition.push);
    expect(transitionFor(AppPage.settings, AppPage.today), PageTransition.pop);
  });

  test('the nav shows on the tabs, not on Settings or under an overlay', () {
    expect(showsNav(AppPage.add, overlay: false), isTrue);
    expect(showsNav(AppPage.settings, overlay: false), isFalse);
    expect(showsNav(AppPage.today, overlay: true), isFalse);
  });

  test('a swipe moves only between Today and Days', () {
    expect(swipeTarget(AppPage.today, towardLeft: true), AppPage.days);
    expect(swipeTarget(AppPage.today, towardLeft: false), isNull);
    expect(swipeTarget(AppPage.days, towardLeft: false), AppPage.today);
    expect(
      swipeTarget(AppPage.days, towardLeft: true),
      isNull,
      reason: 'Add stays a button',
    );
    expect(swipeTarget(AppPage.add, towardLeft: false), isNull);
  });

  test(
    'a swipe lands past a third of the width, or on a flick its own way',
    () {
      expect(swipeCommits(-140, 400, 0), isTrue);
      expect(swipeCommits(-100, 400, 0), isFalse);
      expect(swipeCommits(-30, 400, -0.8), isTrue);
      expect(swipeCommits(-30, 400, 0.8), isFalse, reason: 'flicked back');
      expect(
        swipeCommits(-20, 400, -2),
        isFalse,
        reason: 'too short to be a swipe',
      );
    },
  );

  test('back goes to Today, Settings back to the tab it came from, and Today leaves', () {
    expect(backFrom(AppPage.days, lastTab: AppPage.days), AppPage.today);
    expect(backFrom(AppPage.settings, lastTab: AppPage.days), AppPage.days);
    expect(backFrom(AppPage.today, lastTab: AppPage.today), isNull);
  });

  test(
    'the pill glide: the leading edge leaves first and both land together',
    () {
      const from = (left: 0.0, right: 74.0);
      const to = (left: 150.0, right: 224.0);
      expect(glideEdges(from, to, 0), from);
      final mid = glideEdges(from, to, 60);
      expect(
        mid.right,
        greaterThan(from.right),
        reason: 'right edge leads to the right',
      );
      expect(mid.left, from.left, reason: 'left edge waits 70 ms');
      expect(mid.right - mid.left, greaterThan(74), reason: 'it stretches');
      expect(glideEdges(from, to, glideLeadMs + glideLagMs.toDouble()), to);
      final back = glideEdges(to, from, 60);
      expect(
        back.left,
        lessThan(to.left),
        reason: 'leftward: the left edge leads',
      );
      expect(back.right, to.right);
    },
  );
}
