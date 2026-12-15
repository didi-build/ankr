/**
 * A photo as the Rhythm components show it. `url` is the real photo (GET /api/photos/{id}); while
 * it is missing (not uploaded yet, or sample content in the gallery) the tile draws a plate
 * placeholder in one of three `tone`s.
 */
export type Photo = {
  url?: string | null;
  tone?: 1 | 2 | 3;
};

/** The class and style that draw one photo tile's picture. */
export function photoLook(photo: Photo): {
  className: string;
  style?: { backgroundImage: string };
} {
  if (photo.url) {
    return { className: "r-ph", style: { backgroundImage: `url("${photo.url}")` } };
  }
  return { className: `r-ph r-ph-${photo.tone ?? 1}` };
}
