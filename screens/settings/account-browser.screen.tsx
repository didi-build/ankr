import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AccountSheet } from "./AccountSheet.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { ACCOUNT, RHYTHM } from "./sample.js";

/** In Chrome on Android without the app: the Developer section offers the app. */
export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/account-browser",
  title: "Settings: Account sheet in Chrome",
  component: SettingsScreen,
  props: {
    ...RHYTHM,
    children: (
      <AccountSheet
        {...ACCOUNT}
        androidApp={{ value: "Get it", href: "https://example.test/ankr.apk" }}
        testNudgeHref={undefined}
        devLogHref={undefined}
        appVersion={undefined}
        signOutNotice="Couldn’t sign out just now. Please try again."
      />
    ),
  },
};
