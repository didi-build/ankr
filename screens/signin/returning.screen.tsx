import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SignInScreen, type SignInScreenProps } from "./SignInScreen.js";

export const screen: ScreenEntry<SignInScreenProps> = {
  id: "signin/returning",
  title: "Sign in: welcome back with a passkey",
  component: SignInScreen,
  props: { step: "returning" },
};
