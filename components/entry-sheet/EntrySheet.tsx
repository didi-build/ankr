import "../rhythm-base/rhythm.css";
import "../photo-stack/PhotoStack.css";
import "./EntrySheet.css";
import { Button } from "../button/Button.js";
import { photoLook, type Photo } from "../photo-stack/photo.js";

export type SheetPhoto = Photo & {
  /** "12:10" for the first photo, "+12 min" for later ones. */
  label: string;
};

export type EntrySheetProps = {
  title: string;
  /** "Logged at 9:40", or "12:10 · 3 photos, countdown from the first". */
  meta: string;
  note: string;
  photos: SheetPhoto[];
  onClose?: () => void;
};

export function EntrySheet({ title, meta, note, photos, onClose }: EntrySheetProps) {
  const width = photos.length > 1 ? 220 : 342;
  return (
    <>
      <div className="r-sheet-scrim" onClick={onClose} />
      <div role="dialog" aria-label={title} className="r-sheet">
        <span className="r-sheet-grip" aria-hidden="true" />
        <div className="r-sheet-photos">
          {photos.map((photo, i) => {
            const look = photoLook(photo);
            return (
              <div key={i} className="r-sheet-photo">
                <div className={look.className} style={{ ...look.style, width }} />
                <span className="r-sheet-photo-label r-tn">{photo.label}</span>
              </div>
            );
          })}
        </div>
        <div className="r-sheet-head">
          <span className="r-sheet-title">{title}</span>
          <span className="r-sheet-meta r-tn">{meta}</span>
        </div>
        <p className="r-sheet-note">{note}</p>
        <Button size="lg" full onClick={onClose}>
          Done
        </Button>
      </div>
    </>
  );
}
