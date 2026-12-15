import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SignInScreen, type SignInScreenProps } from "./SignInScreen.js";

export const screen: ScreenEntry<SignInScreenProps> = {
  id: "signin/passkey",
  title: "Sign in: offer a passkey",
  component: SignInScreen,
  props: { step: "passkey" },
};
