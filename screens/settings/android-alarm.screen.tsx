import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { screen as myRhythm } from "./my-rhythm.screen.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/android-alarm",
  title: "Settings: Alarm while using the phone",
  component: SettingsScreen,
  props: {
    ...myRhythm.props,
    androidApp: {
      kind: "alarm",
      href: "intent://alarm-settings#Intent;scheme=ankr;package=build.didi.ankr;end",
      devLogHref: "intent://dev-log#Intent;scheme=ankr;package=build.didi.ankr;end",
    },
  },
};
