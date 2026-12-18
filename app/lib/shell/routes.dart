// The app's pages and how they move between each other (src/app/transitions.ts and stage.ts on
// the web, from the Rhythm prototype). Pure, so it is unit-tested.

/// The signed-in pages. Today and Days are tabs a swipe moves between; Add is the last tab (and
/// the Log food shortcut's page); Settings pushes over them.
enum AppPage { today, days, add, settings }

/// Which way a page change animates.
enum PageTransition {
  /// A tab to the right of the old one.
  tabRight,

  /// A tab to the left.
  tabLeft,

  /// Settings sliding in over the tabs.
  push,

  /// Settings sliding back out.
  pop,
}

/// The tabs in nav order (Add last, Didi 2026-12-15).
const navTabs = [AppPage.today, AppPage.days, AppPage.add];

/// Pages kept alive once shown, so coming back shows them as they were (ADR 0023).
const keptPages = {AppPage.today, AppPage.days};

PageTransition transitionFor(AppPage from, AppPage to) {
  if (to == AppPage.settings) return PageTransition.push;
  if (from == AppPage.settings) return PageTransition.pop;
  return navTabs.indexOf(to) > navTabs.indexOf(from)
      ? PageTransition.tabRight
      : PageTransition.tabLeft;
}

/// The nav shows on the three tabs, and hides while a page covers itself with an overlay.
bool showsNav(AppPage page, {required bool overlay}) =>
    !overlay && navTabs.contains(page);

/// Pages a sideways swipe moves between (Didi, 2026-12-15). Add stays a button: no camera by
/// accident.
const _swipePages = [AppPage.today, AppPage.days];

/// Where a sideways swipe on [page] goes: a swipe to the left (finger moving left) shows the page
/// to the right, as if the pages sat side by side in nav order. Null where there is none.
AppPage? swipeTarget(AppPage page, {required bool towardLeft}) {
  final i = _swipePages.indexOf(page);
  if (i < 0) return null;
  final j = towardLeft ? i + 1 : i - 1;
  return j >= 0 && j < _swipePages.length ? _swipePages[j] : null;
}

/// Where the Android back gesture goes from [page], given the tab Settings was opened from.
/// Null: leave the app (back on Today).
AppPage? backFrom(AppPage page, {required AppPage lastTab}) => switch (page) {
  AppPage.today => null,
  AppPage.settings => lastTab,
  AppPage.days || AppPage.add => AppPage.today,
};

/// Whether letting go after a drag of [dx] px on a page [width] px wide, moving at [speed] px per
/// ms, lands on the next page: past a third of the width, or a flick.
bool swipeCommits(double dx, double width, double speed) {
  if (dx.abs() > width / 3) return true;
  return dx.abs() > 24 && speed.abs() > flickSpeed && speed.sign == dx.sign;
}

/// A flick commits however short: this fast, in px per ms.
const flickSpeed = 0.5;
