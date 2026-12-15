import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Chip } from "./Chip.js";

export const chipGallery: GalleryEntry = {
  id: "chip",
  title: "Chip",
  component: Chip as GalleryEntry["component"],
  variants: [
    { name: "Count", props: { children: "3 photos" } },
    { name: "Gap", props: { children: "2h 30m after breakfast", tone: "soft" } },
    { name: "Value", props: { children: "around 9:30", size: "value" } },
    {
      name: "On phone",
      props: { children: "On phone", tone: "ink", size: "sm", dot: true },
    },
    { name: "Synced", props: { children: "Synced", tone: "muted", size: "sm" } },
  ],
};
