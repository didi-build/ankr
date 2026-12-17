import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { RHYTHM } from "./sample.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/my-rhythm",
  title: "Settings: my rhythm",
  component: SettingsScreen,
  props: RHYTHM,
};
