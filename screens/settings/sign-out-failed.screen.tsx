import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";
import { screen as myRhythm } from "./my-rhythm.screen.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/sign-out-failed",
  title: "Settings: sign out didn’t go through",
  component: SettingsScreen,
  props: {
    ...myRhythm.props,
    signOutNotice: "Couldn’t sign out just now. Please try again.",
  },
};
