import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Segmented } from "./Segmented.js";

export const segmentedGallery: GalleryEntry = {
  id: "segmented",
  title: "Segmented",
  component: Segmented as GalleryEntry["component"],
  variants: [
    { name: "Photos", props: { options: ["Photos", "Trends"], value: "Photos" } },
    { name: "Trends", props: { options: ["Photos", "Trends"], value: "Trends" } },
  ],
};
