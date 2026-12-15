import "../rhythm-base/rhythm.css";
import "./Segmented.css";

export type SegmentedProps = {
  /** Exactly two options, left then right. */
  options: [string, string];
  value: string;
  onChange?: (value: string) => void;
};

export function Segmented({ options, value, onChange }: SegmentedProps) {
  const right = value === options[1];
  return (
    <div className="r-seg">
      <span
        className="r-seg-thumb"
        aria-hidden="true"
        style={{ transform: `translateX(${right ? "100%" : "0%"})` }}
      />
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
