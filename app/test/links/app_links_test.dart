// Unit seam: the nudge links the Android side hands over (AppLinks.java) and the inbox the shell
// takes them from.

import 'package:ankr/links/app_links.dart';
import 'package:ankr/shell/routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the pages a nudge opens', () {
    expect(parseAppLink('ankr://app/add'), const AppLink(AppPage.add));
    expect(
      parseAppLink('ankr://app/ready?run=r1'),
      const AppLink(AppPage.today, readyRun: 'r1'),
    );
    expect(parseAppLink('ankr://app/'), const AppLink(AppPage.today));
    expect(parseAppLink('ankr://app'), const AppLink(AppPage.today));
    expect(
      parseAppLink('ankr://app/?bed=2026-12-17'),
      const AppLink(AppPage.today, bedDay: '2026-12-17'),
    );
  });

  test('a bed link with no real day opens Today without closing anything', () {
    expect(
      parseAppLink('ankr://app/?bed=2026-02-30'),
      const AppLink(AppPage.today),
    );
    expect(
      parseAppLink('ankr://app/?bed=tonight'),
      const AppLink(AppPage.today),
    );
  });

  test('anything else is not a page of the app', () {
    expect(parseAppLink('https://ankr.didi.build/add'), isNull);
    expect(parseAppLink('ankr://test-nudge'), isNull);
    expect(parseAppLink('ankr://app/settings'), isNull);
    expect(parseAppLink('::not a uri'), isNull);
  });

  test('the inbox keeps the newest link until it is taken once', () {
    final inbox = AppLinkInbox();
    var told = 0;
    inbox.addListener(() => told++);
    inbox
      ..put(const AppLink(AppPage.today))
      ..put(const AppLink(AppPage.add));
    expect(told, 2);
    expect(inbox.take(), const AppLink(AppPage.add));
    expect(inbox.take(), isNull);
  });
}
