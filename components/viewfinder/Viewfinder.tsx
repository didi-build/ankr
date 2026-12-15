import "../rhythm-base/rhythm.css";
import "./Viewfinder.css";
import { useEffect, useRef } from "react";
import { OrbitButton } from "../orbit-button/OrbitButton.js";
import { BackIcon, LibraryIcon } from "../rhythm-base/icons.js";

export type ViewfinderProps = {
  /** "3:12" */
  time: string;
  /** "pm" */
  period: string;
  /** "Monday, Dec 14" */
  dateLabel: string;
  /** The live camera, shown filling the frame. Without it the frame stays dark. */
  stream?: MediaStream | null;
  /** A quiet line in the frame, for example why the live camera isn't showing. */
  note?: string;
  /** While a photo is being taken: the shutter does nothing. */
  busy?: boolean;
  /** Shown when this is an extra photo for the review: a back button returns to it. */
  onCancel?: () => void;
  onTakePhoto?: () => void;
  onChoosePhoto?: () => void;
};

/** The camera stream in a muted inline video (autoplay needs both on phones). */
function LiveVideo({ stream }: { stream: MediaStream }) {
  const video = useRef<HTMLVideoElement>(null);
  useEffect(() => {
    const el = video.current;
    if (!el) return;
    el.srcObject = stream;
    void el.play().catch(() => {});
    return () => {
      el.srcObject = null;
    };
  }, [stream]);
  return (
    <video
      ref={video}
      className="r-vf-video"
      muted
      playsInline
      autoPlay
      aria-hidden="true"
    />
  );
}

/**
 * Add's first step. The time is saved for you. In the app the frame shows the live camera and the
 * Orbit button takes the photo.
 */
export function Viewfinder({
  time,
  period,
  dateLabel,
  stream,
  note,
  busy = false,
  onCancel,
  onTakePhoto,
  onChoosePhoto,
}: ViewfinderProps) {
  const live = stream != null;
  return (
    <div className="r-vf r-swap">
      <div className={live ? "r-vf-frame is-live" : "r-vf-frame"}>
        {live && <LiveVideo stream={stream} />}
        {onCancel && (
          <button
            type="button"
            className="r-vf-cancel r-press"
            aria-label="Back to your photos"
            onClick={onCancel}
          >
            <BackIcon size={20} />
          </button>
        )}
        <div className="r-vf-corner r-vf-corner--l" aria-hidden="true" />
        <div className="r-vf-corner r-vf-corner--r" aria-hidden="true" />
        <h1 className="r-vf-ask r-rise">What are you having?</h1>
        <span className="r-vf-time r-tn r-rise">
          {time}
          <small>{period}</small>
        </span>
        <span className="r-vf-date r-tn r-rise">{dateLabel}</span>
        {note !== undefined && (
          <span className="r-vf-note" role="status">
            {note}
          </span>
        )}
      </div>
      <div className="r-vf-shutter">
        <button
          type="button"
          className="r-vf-library r-press"
          aria-label="Choose from photos"
          onClick={onChoosePhoto}
        >
          <LibraryIcon size={22} stroke="#0D0D0D" />
        </button>
        <OrbitButton
          shape="camera"
          label="Take a photo"
          disabled={busy}
          onClick={onTakePhoto}
        />
        <span className="r-vf-balance" aria-hidden="true" />
      </div>
    </div>
  );
}
