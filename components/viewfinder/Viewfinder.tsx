import "../rhythm-base/rhythm.css";
import "./Viewfinder.css";
import { OrbitButton } from "../orbit-button/OrbitButton.js";
import { LibraryIcon } from "../rhythm-base/icons.js";

export type ViewfinderProps = {
  /** "3:12" */
  time: string;
  /** "pm" */
  period: string;
  /** "Monday, Dec 14" */
  dateLabel: string;
  onTakePhoto?: () => void;
  onChoosePhoto?: () => void;
};

/** Add's first step. The time is saved for you; the camera opens the phone's own camera. */
export function Viewfinder({
  time,
  period,
  dateLabel,
  onTakePhoto,
  onChoosePhoto,
}: ViewfinderProps) {
  return (
    <div className="r-vf r-swap">
      <div className="r-vf-frame">
        <div className="r-vf-corner r-vf-corner--l" aria-hidden="true" />
        <div className="r-vf-corner r-vf-corner--r" aria-hidden="true" />
        <h1 className="r-vf-ask r-rise">What are you having?</h1>
        <span className="r-vf-time r-tn r-rise">
          {time}
          <small>{period}</small>
        </span>
        <span className="r-vf-date r-tn r-rise">{dateLabel}</span>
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
        <OrbitButton shape="camera" label="Take a photo" onClick={onTakePhoto} />
        <span className="r-vf-balance" aria-hidden="true" />
      </div>
    </div>
  );
}
