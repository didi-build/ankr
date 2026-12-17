import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { RHYTHM } from "./sample.js";

/** An update took Android's permissions away: the switches stay on, each with Grant permission. */
export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/permission-lost",
  title: "Settings: Android took the permissions away",
  component: SettingsScreen,
  props: {
    ...RHYTHM,
    bar: false,
    alarms: false,
    notificationsNeedPermission: true,
  },
};
