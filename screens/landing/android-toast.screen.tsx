import type { ScreenEntry } from "../../gallery/lib/types.js";
import { LandingScreen, type LandingScreenProps } from "./LandingScreen.js";

export const screen: ScreenEntry<LandingScreenProps> = {
  id: "landing/android-toast",
  title: "Landing page on Android: Get the Android app toast",
  component: LandingScreen,
  props: {
    androidApp: {
      href: "https://github.com/didi-build/ankr/releases/latest/download/ankr.apk",
      onDismiss: () => undefined,
    },
  },
};
