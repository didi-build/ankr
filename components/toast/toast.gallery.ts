import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Toast } from "./Toast.js";

export const toastGallery: GalleryEntry = {
  id: "toast",
  title: "Toast",
  component: Toast as GalleryEntry["component"],
  variants: [
    {
      name: "Saved offline",
      props: { message: "Saved on your phone. It’ll sync later." },
    },
    {
      name: "Offer with action",
      props: {
        message: "Ankr has an Android app.",
        action: { label: "Get it", href: "#" },
        onDismiss: () => undefined,
      },
    },
  ],
};
