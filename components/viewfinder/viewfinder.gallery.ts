import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Viewfinder } from "./Viewfinder.js";

export const viewfinderGallery: GalleryEntry = {
  id: "viewfinder",
  title: "Viewfinder",
  component: Viewfinder as GalleryEntry["component"],
  variants: [
    {
      name: "Afternoon",
      props: { time: "3:12", period: "pm", dateLabel: "Monday, Dec 14" },
    },
    {
      name: "Extra photo for the review (no No photo button)",
      props: {
        time: "3:12",
        period: "pm",
        dateLabel: "Monday, Dec 14",
        onCancel: () => {},
      },
    },
  ],
};
