import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Button } from "./Button.js";

export const buttonGallery: GalleryEntry = {
  id: "button",
  title: "Button",
  component: Button as GalleryEntry["component"],
  variants: [
    { name: "Ink", props: { children: "Going to bed" } },
    { name: "Outline", props: { children: "Log a snack", variant: "outline" } },
    {
      name: "Accent large",
      props: { children: "Save passkey", variant: "accent", size: "xl", full: true },
    },
    { name: "Quiet", props: { children: "Not now", variant: "quiet", size: "xl" } },
  ],
};
