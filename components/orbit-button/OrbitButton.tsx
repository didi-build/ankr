import "../rhythm-base/rhythm.css";
import "./OrbitButton.css";
import { CameraIcon } from "../rhythm-base/icons.js";

export type OrbitButtonProps = {
  /** `camera`: the round shutter on Add. `wide`: a full-width main action such as Save. */
  shape: "camera" | "wide";
  /** The visible label of a wide button, or the spoken label of the camera button. */
  label: string;
  onClick?: () => void;
  disabled?: boolean;
};

/** The one main action on a screen, in accent with the Orbit arc circling its edge. */
export function OrbitButton({
  shape,
  label,
  onClick,
  disabled = false,
}: OrbitButtonProps) {
  return (
    <button
      type="button"
      className={`r-orb r-orb--${shape} r-press`}
      aria-label={shape === "camera" ? label : undefined}
      onClick={onClick}
      disabled={disabled}
    >
      <span className="r-orb-arc" aria-hidden="true" />
      <span className="r-orb-face">
        {shape === "camera" ? <CameraIcon size={38} stroke="#160A04" /> : label}
      </span>
    </button>
  );
}
