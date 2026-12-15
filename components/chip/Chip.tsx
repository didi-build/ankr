import "../rhythm-base/rhythm.css";
import "./Chip.css";
import type { ReactNode } from "react";

export type ChipProps = {
  children: ReactNode;
  tone?: "soft" | "plain" | "ground" | "muted" | "ink";
  /** sm 24px, md 28px, lg 32px, value 32px with larger text (settings values). */
  size?: "sm" | "md" | "lg" | "value";
  /** A small accent dot before the text (status chips such as "On phone"). */
  dot?: boolean;
  /** An icon before the text. */
  icon?: ReactNode;
};

export function Chip({
  children,
  tone = "ground",
  size = "lg",
  dot = false,
  icon,
}: ChipProps) {
  return (
    <span className={`r-chip r-chip--${size} r-chip--${tone} r-tn`}>
      {dot && <span className="r-chip-dot" aria-hidden="true" />}
      {icon}
      {children}
    </span>
  );
}
