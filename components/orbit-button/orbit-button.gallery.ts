import type { GalleryEntry } from "../../gallery/lib/types.js";
import { OrbitButton } from "./OrbitButton.js";

export const orbitButtonGallery: GalleryEntry = {
  id: "orbit-button",
  title: "OrbitButton",
  component: OrbitButton as GalleryEntry["component"],
  variants: [
    { name: "Camera", props: { shape: "camera", label: "Take a photo" } },
    { name: "Save", props: { shape: "wide", label: "Save" } },
  ],
};
