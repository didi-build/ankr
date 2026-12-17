import "../rhythm-base/rhythm.css";
import "./Segmented.css";
import { useRef } from "react";
import { usePillGlide } from "../rhythm-base/pill-glide.js";

export type SegmentedProps = {
  /** Exactly two options, left then right. */
  options: [string, string];
  value: string;
  onChange?: (value: string) => void;
};

export function Segmented({ options, value, onChange }: SegmentedProps) {
  const right = value === options[1];
  const thumb = useRef<HTMLSpanElement>(null);
  // The pill is half the track; the right option starts one pill width along.
  usePillGlide(thumb, right ? 1 : 0, (i, pill) => i * pill.offsetWidth);
  return (
    <div className="r-seg">
      <span ref={thumb} className="r-seg-thumb" aria-hidden="true" />
      {options.map((option) => (
        <button
          key={option}
          type="button"
          className="r-seg-option"
          aria-pressed={option === value}
          onClick={() => onChange?.(option)}
        >
          {option}
        </button>
      ))}
    </div>
  );
}
