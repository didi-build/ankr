import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AccountSheet } from "./AccountSheet.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { ACCOUNT, RHYTHM } from "./sample.js";

/** The Account sheet open over My rhythm, inside the Android app. */
export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/account",
  title: "Settings: Account sheet in the Android app",
  component: SettingsScreen,
  props: { ...RHYTHM, children: <AccountSheet {...ACCOUNT} /> },
};
