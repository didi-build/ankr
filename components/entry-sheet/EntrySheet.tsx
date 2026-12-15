import "../rhythm-base/rhythm.css";
import "../photo-stack/PhotoStack.css";
import "./EntrySheet.css";
import { useEffect, useRef, useState } from "react";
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
  /** Closing started (the scrim fades and the sheet slides down): the app brings its nav back. */
  onClosing?: () => void;
  /** Closing finished: unmount the sheet. */
  onClose?: () => void;
};

/** The exit plays in reverse and faster than the entry (Rhythm prototype: 200 ms). */
const EXIT_MS = 200;

export function EntrySheet({
  title,
  meta,
  note,
  photos,
  onClosing,
  onClose,
}: EntrySheetProps) {
  const width = photos.length > 1 ? 220 : 342;
  const [closing, setClosing] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  const close = () => {
    if (closing) return;
    setClosing(true);
    onClosing?.();
    timer.current = setTimeout(() => onClose?.(), EXIT_MS);
  };
  const out = closing ? " is-closing" : "";
  return (
    <>
      <div className={`r-sheet-scrim${out}`} onClick={close} />
      <div role="dialog" aria-label={title} className={`r-sheet${out}`}>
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
        <Button size="lg" full onClick={close}>
          Done
        </Button>
      </div>
    </>
  );
}
