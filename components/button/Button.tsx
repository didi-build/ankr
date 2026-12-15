import "../rhythm-base/rhythm.css";
import "./Button.css";
import type { ReactNode } from "react";

export type ButtonProps = {
  children: ReactNode;
  variant?: "ink" | "outline" | "accent" | "quiet";
  /** md 46px, lg 50px, xl 56px (a quiet xl button is 48px). */
  size?: "md" | "lg" | "xl";
  full?: boolean;
  disabled?: boolean;
  onClick?: () => void;
};

/** A pill button. The screen's single main action uses OrbitButton instead. */
export function Button({
  children,
  variant = "ink",
  size = "md",
  full = false,
  disabled = false,
  onClick,
}: ButtonProps) {
  const cls = ["r-btn", `r-btn--${variant}`, "r-press"];
  if (size !== "md") cls.push(`r-btn--${size}`);
  if (full) cls.push("r-btn--full");
  return (
    <button
      type="button"
      className={cls.join(" ")}
      disabled={disabled}
      onClick={onClick}
    >
      {children}
    </button>
  );
}
