import type { ScreenEntry } from "../../gallery/lib/types.js";
import { LandingScreen, type LandingScreenProps } from "./LandingScreen.js";

export const screen: ScreenEntry<LandingScreenProps> = {
  id: "landing/top",
  title: "Landing page (signed out, privacy below)",
  component: LandingScreen,
  props: {},
};
