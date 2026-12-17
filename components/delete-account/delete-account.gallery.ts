import type { GalleryEntry } from "../../gallery/lib/types.js";
import { DeleteAccountButton } from "./DeleteAccountButton.js";

export const deleteAccountGallery: GalleryEntry = {
  id: "delete-account",
  title: "DeleteAccountButton",
  component: DeleteAccountButton as GalleryEntry["component"],
  variants: [
    { name: "At rest", props: {} },
    { name: "First tap", props: { initialStage: 1 } },
    { name: "Second tap", props: { initialStage: 2 } },
    { name: "Held 2 of 5 seconds", props: { initialStage: 3, initialFill: 0.4 } },
    { name: "Deleting", props: { initialStage: 3, deleting: true } },
  ],
};
