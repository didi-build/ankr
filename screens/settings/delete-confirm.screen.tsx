import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { screen as myRhythm } from "./my-rhythm.screen.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/delete-confirm",
  title: "Settings: confirm Delete account",
  component: SettingsScreen,
  props: { ...myRhythm.props, deleteStep: "confirm" },
};
