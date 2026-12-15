import type { GalleryEntry } from "../../gallery/lib/types.js";
import { ReviewStack } from "./ReviewStack.js";

export const reviewStackGallery: GalleryEntry = {
  id: "review-stack",
  title: "ReviewStack",
  component: ReviewStack as GalleryEntry["component"],
  variants: [
    { name: "One new photo", props: { photos: [{ tone: 2 }] } },
    { name: "No photo", props: { photos: [] } },
    {
      name: "Joining lunch",
      props: {
        photos: [
          { tone: 2, tag: "12:10", earlier: true },
          { tone: 3, tag: "12:10", earlier: true },
          { tone: 1, tag: "12:10", earlier: true },
          { tone: 2, tag: "NEW" },
        ],
      },
    },
  ],
};
