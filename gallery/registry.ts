import { buttonGallery } from "../components/button/button.gallery.js";
import { chipGallery } from "../components/chip/chip.gallery.js";
import { deleteAccountGallery } from "../components/delete-account/delete-account.gallery.js";
import { dayStripGallery } from "../components/day-strip/day-strip.gallery.js";
import { exampleButtonGallery } from "../components/example-button/example-button.gallery.js";
import { navBarGallery } from "../components/nav-bar/nav-bar.gallery.js";
import { orbitButtonGallery } from "../components/orbit-button/orbit-button.gallery.js";
import { personButtonGallery } from "../components/person-button/person-button.gallery.js";
import { photoStackGallery } from "../components/photo-stack/photo-stack.gallery.js";
import { reviewStackGallery } from "../components/review-stack/review-stack.gallery.js";
import { segmentedGallery } from "../components/segmented/segmented.gallery.js";
import { settingsListGallery } from "../components/settings-list/settings-list.gallery.js";
import { timelineGallery } from "../components/timeline/timeline.gallery.js";
import { toastGallery } from "../components/toast/toast.gallery.js";
import { trendSummaryGallery } from "../components/trend-summary/trend-summary.gallery.js";
import { viewfinderGallery } from "../components/viewfinder/viewfinder.gallery.js";
import { weekDotsGallery } from "../components/week-dots/week-dots.gallery.js";
import type { GalleryEntry } from "./lib/types.js";

// Rhythm's components (ADR 0015) first, then the template's sample entry. The entry pager and the
// Days bottom sheet are full-screen layers, so they show only in their screens
// (screens/today/entry-open, screens/days/entry-sheet).
export const galleryEntries: GalleryEntry[] = [
  navBarGallery,
  timelineGallery,
  photoStackGallery,
  orbitButtonGallery,
  buttonGallery,
  chipGallery,
  segmentedGallery,
  toastGallery,
  viewfinderGallery,
  reviewStackGallery,
  dayStripGallery,
  weekDotsGallery,
  trendSummaryGallery,
  settingsListGallery,
  personButtonGallery,
  deleteAccountGallery,
  exampleButtonGallery,
];
