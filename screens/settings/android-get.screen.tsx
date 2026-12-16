import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { screen as myRhythm } from "./my-rhythm.screen.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/android-get",
  title: "Settings: Get the Android app",
  component: SettingsScreen,
  props: {
    ...myRhythm.props,
    androidApp: {
      kind: "get",
      href: "https://github.com/didi-build/ankr/releases/latest/download/ankr.apk",
    },
  },
};
