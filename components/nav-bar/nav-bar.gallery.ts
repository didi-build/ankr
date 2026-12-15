import type { GalleryEntry } from "../../gallery/lib/types.js";
import { NavBar } from "./NavBar.js";

export const navBarGallery: GalleryEntry = {
  id: "nav-bar",
  title: "NavBar",
  component: NavBar as GalleryEntry["component"],
  variants: [
    { name: "Today", props: { active: "today" } },
    { name: "Add", props: { active: "add" } },
    { name: "Days", props: { active: "days" } },
  ],
};
