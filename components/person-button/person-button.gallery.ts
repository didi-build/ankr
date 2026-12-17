import type { GalleryEntry } from "../../gallery/lib/types.js";
import { PersonButton } from "./PersonButton.js";

export const personButtonGallery: GalleryEntry = {
  id: "person-button",
  title: "PersonButton",
  component: PersonButton as GalleryEntry["component"],
  variants: [
    // The gallery renders offline, so the photo case is shown by the screens' sample data only.
    { name: "First letter (no photo yet)", props: { name: "Didi" } },
  ],
};
