import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SignInScreen, type SignInScreenProps } from "./SignInScreen.js";

export const screen: ScreenEntry<SignInScreenProps> = {
  id: "signin/first",
  title: "Sign in: first time, with Google",
  component: SignInScreen,
  props: { step: "first" },
};
