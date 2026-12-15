import "../rhythm-base/rhythm.css";
import "../photo-stack/PhotoStack.css";
import "./ReviewStack.css";
import { useRef, useState, type PointerEvent } from "react";
import { photoLook, type Photo } from "../photo-stack/photo.js";
import { RetakeIcon } from "../rhythm-base/icons.js";

export type ReviewPhoto = Photo & {
  /**
   * A tag on the photo while joining an earlier entry: "NEW" on the photos just taken, the
   * earlier entry's time ("12:10") on its photos. Leave out when not joining.
   */
  tag?: string;
  /** True for a photo that belongs to the earlier entry being joined. */
  earlier?: boolean;
};

export type ReviewStackProps = {
  photos: ReviewPhoto[];
  /** The photo on top first; defaults to the newest (last) photo. */
  startIndex?: number;
  onRetake?: (index: number) => void;
  onAddPhoto?: () => void;
};

/**
 * Swipe the stack sideways, or tap it, to move through the photos. Retake replaces whichever
 * photo is on top. With no photos (logged with "No photo") it shows an empty plate instead.
 */
export function ReviewStack({
  photos,
  startIndex,
  onRetake,
  onAddPhoto,
}: ReviewStackProps) {
  const n = photos.length;
  const [current, setCurrent] = useState(Math.min(startIndex ?? n - 1, n - 1));
  const [flip, setFlip] = useState({ count: 0, from: 0 });
  const [dx, setDx] = useState(0);
  const drag = useRef<{ x: number; t: number; id: number } | null>(null);

  const at = (i: number) => photos[((i % n) + n) % n] as ReviewPhoto;
  const cur = Math.min(current, n - 1);
  const step = (dir: 1 | -1) => {
    if (n < 2) return;
    setCurrent((cur + dir + n) % n);
    setFlip({ count: flip.count + 1, from: dir * 28 });
    setDx(0);
  };

  const onDown = (e: PointerEvent<HTMLDivElement>) => {
    if (
      (e.pointerType === "mouse" && e.button !== 0) ||
      (e.target as Element).closest("button")
    )
      return;
    drag.current = { x: e.clientX, t: performance.now(), id: e.pointerId };
    e.currentTarget.setPointerCapture?.(e.pointerId);
  };
  const onMove = (e: PointerEvent<HTMLDivElement>) => {
    if (drag.current?.id !== e.pointerId) return;
    setDx(Math.max(-140, Math.min(140, e.clientX - drag.current.x)));
  };
  const onUp = () => {
    const d = drag.current;
    if (!d) return;
    drag.current = null;
    const speed = Math.abs(dx) / Math.max(1, performance.now() - d.t);
    if (Math.abs(dx) > 40 || (Math.abs(dx) > 12 && speed > 0.4)) step(dx < 0 ? 1 : -1);
    else if (Math.abs(dx) < 6) step(1);
    else setDx(0);
  };

  if (n === 0) {
    // Logged with "No photo": a quiet plate where the stack would be. Add photo still works.
    return (
      <div className="r-rv">
        <div className="r-rv-none" role="img" aria-label="No photo">
          <svg width="56" height="56" viewBox="0 0 24 24" aria-hidden="true">
            <circle cx="12" cy="12" r="9" />
            <circle cx="12" cy="12" r="5.5" />
          </svg>
          <span>No photo</span>
        </div>
        <AddPhotoTile onAddPhoto={onAddPhoto} />
      </div>
    );
  }

  const front = at(cur);
  const frontLook = photoLook(front);
  const back1 = n > 1 ? photoLook(at(cur + 1)) : null;
  const back2 = n > 2 ? photoLook(at(cur + 2)) : null;

  return (
    <div className="r-rv">
      <div
        className="r-stk r-rv-stack"
        role="group"
        aria-roledescription="photo stack"
        aria-label={`Photo ${cur + 1} of ${n}, swipe to see the others`}
        onPointerDown={onDown}
        onPointerMove={onMove}
        onPointerUp={onUp}
        onPointerCancel={onUp}
      >
        {back2 && (
          <div className={`${back2.className} r-rv-back2`} style={back2.style} />
        )}
        {back1 && (
          <div className={`${back1.className} r-rv-back1`} style={back1.style} />
        )}
        <div
          className="r-rv-front"
          style={{
            transform: `translateX(${dx}px) rotate(${dx / 18}deg)`,
            transition: drag.current
              ? "none"
              : "transform 320ms cubic-bezier(.23,1,.32,1)",
          }}
        >
          <div
            key={flip.count}
            className={`${frontLook.className}${flip.count ? " r-rv-flip" : ""}`}
            style={{ ...frontLook.style, ["--from" as string]: `${flip.from}px` }}
          />
          {front.tag !== undefined && (
            <span
              className={`r-rv-tag r-tn${front.earlier ? " r-rv-tag--earlier" : ""}`}
            >
              {front.tag}
            </span>
          )}
        </div>
        <button
          type="button"
          className="r-rv-retake r-press"
          aria-label={`Retake photo ${cur + 1}`}
          onClick={() => onRetake?.(cur)}
        >
          <RetakeIcon size={18} />
        </button>
        {n > 1 && (
          <>
            <span className="r-badge r-tn">
              {cur + 1}/{n}
            </span>
            <div className="r-rv-dots" aria-hidden="true">
              {photos.map((_, i) => (
                <span key={i} className={i === cur ? "is-current" : undefined} />
              ))}
            </div>
          </>
        )}
      </div>
      <AddPhotoTile onAddPhoto={onAddPhoto} />
    </div>
  );
}

function AddPhotoTile({ onAddPhoto }: { onAddPhoto?: () => void }) {
  return (
    <button type="button" className="r-rv-add r-press" onClick={onAddPhoto}>
      <span className="r-rv-add-plus" aria-hidden="true">
        +
      </span>
      Add photo
    </button>
  );
}
