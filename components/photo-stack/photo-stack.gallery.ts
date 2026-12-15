import type { GalleryEntry } from "../../gallery/lib/types.js";
import { PhotoStack } from "./PhotoStack.js";

export const photoStackGallery: GalleryEntry = {
  id: "photo-stack",
  title: "PhotoStack",
  component: PhotoStack as GalleryEntry["component"],
  variants: [
    { name: "One photo", props: { photos: [{ tone: 1 }] } },
    { name: "Two photos", props: { photos: [{ tone: 1 }, { tone: 2 }] } },
    {
      name: "Three photos",
      props: { photos: [{ tone: 2 }, { tone: 3 }, { tone: 1 }] },
    },
    {
      name: "Small",
      props: { photos: [{ tone: 2 }, { tone: 3 }], size: 34, small: true },
    },
  ],
};
