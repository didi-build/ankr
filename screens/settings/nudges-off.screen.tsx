import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { RHYTHM } from "./sample.js";

/** Nudges off: both ways show off, and come back as they were when Nudges is on again. */
export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/nudges-off",
  title: "Settings: nudges off",
  component: SettingsScreen,
  props: { ...RHYTHM, nudges: false, notifications: false, alarms: false },
};
