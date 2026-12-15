import type { GalleryEntry } from "../../gallery/lib/types.js";
import { SettingsListDemo } from "./SettingsList.js";

export const settingsListGallery: GalleryEntry = {
  id: "settings-list",
  title: "SettingsList",
  component: SettingsListDemo as GalleryEntry["component"],
  variants: [
    { name: "Nudges on", props: { nudges: true } },
    { name: "Nudges off", props: { nudges: false } },
  ],
};
