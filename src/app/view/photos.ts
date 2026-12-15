// A stored photo as the Rhythm components draw it: its URL once uploaded, else a placeholder tone.

import type { Photo } from "../../../components/photo-stack/photo.js";
import type { PhotoView } from "../api.ts";

const TONES = [1, 2, 3] as const;

export function photoOf(photo: PhotoView, index: number): Photo {
  return { url: photo.url, tone: TONES[index % 3] };
}

/**
 * An entry's photos in order. An entry whose first upload never started still gets one plate
 * placeholder, so its card keeps the same shape as the others.
 */
export function photosOf(photos: PhotoView[]): Photo[] {
  if (photos.length === 0) return [{ tone: 1 }];
  return [...photos].sort((a, b) => a.position - b.position).map(photoOf);
}
