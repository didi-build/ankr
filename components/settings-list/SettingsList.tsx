import "../rhythm-base/rhythm.css";
import "./SettingsList.css";
import type { ReactNode } from "react";
import { Chip } from "../chip/Chip.js";
import { ChevronRightIcon } from "../rhythm-base/icons.js";

export type SettingsSectionProps = {
  title: string;
  footnote?: string;
  children: ReactNode;
};

export function SettingsSection({ title, footnote, children }: SettingsSectionProps) {
  return (
    <section className="r-set">
      <p className="r-kick">{title}</p>
      {children}
      {footnote !== undefined && <p className="r-set-foot">{footnote}</p>}
    </section>
  );
}

/** A setting shown as its value in a chip. */
export function SettingsValueRow({ label, value }: { label: string; value: string }) {
  return (
    <div className="r-set-row">
      <span className="r-set-label">{label}</span>
      <Chip size="value">{value}</Chip>
    </div>
  );
}

export type SettingsLinkRowProps = {
  label: string;
  /** A link (a page, or a file with `download`); without it the row is a button. */
  href?: string;
  download?: boolean;
  onClick?: () => void;
};

/** A row that goes somewhere or starts something, with a chevron. */
export function SettingsLinkRow({
  label,
  href,
  download,
  onClick,
}: SettingsLinkRowProps) {
  const inner = (
    <>
      <span className="r-set-label">{label}</span>
      <ChevronRightIcon size={16} />
    </>
  );
  return href !== undefined ? (
    <a
      className="r-set-row r-set-link"
      href={href}
      download={download}
      onClick={onClick}
    >
      {inner}
    </a>
  ) : (
    <button type="button" className="r-set-row r-set-link" onClick={onClick}>
      {inner}
    </button>
  );
}

export type SettingsStepperRowProps = {
  label: string;
  value: string;
  onLess?: () => void;
  onMore?: () => void;
  /** Shows the value without letting it change. */
  disabled?: boolean;
};

/** A setting changed in steps with − and +. */
export function SettingsStepperRow({
  label,
  value,
  onLess,
  onMore,
}: SettingsStepperRowProps) {
  return (
    <div className="r-set-row r-set-row--stepper">
      <span className="r-set-label">{label}</span>
      <div className="r-stepper">
        <button
          type="button"
          className="r-press"
          aria-label={`Less: ${label}`}
          onClick={onLess}
        >
          −
        </button>
        <span className="r-stepper-value r-tn">{value}</span>
        <button
          type="button"
          className="r-press"
          aria-label={`More: ${label}`}
          onClick={onMore}
        >
          +
        </button>
      </div>
    </div>
  );
}

export type SettingsSwitchRowProps = {
  label: string;
  on: boolean;
  onToggle?: () => void;
  disabled?: boolean;
};

export function SettingsSwitchRow({
  label,
  on,
  onToggle,
  disabled = false,
}: SettingsSwitchRowProps) {
  return (
    <div className="r-set-row r-set-row--switch">
      <span className="r-set-label">{label}</span>
      <button
        type="button"
        role="switch"
        aria-checked={on}
        aria-label={label}
        className="r-switch"
        disabled={disabled}
        onClick={onToggle}
      >
        <span className="r-switch-knob" />
      </button>
    </div>
  );
}

export type SettingsListDemoProps = {
  nudges: boolean;
};

/** Gallery sample: one section with each kind of row. */
export function SettingsListDemo({ nudges }: SettingsListDemoProps) {
  return (
    <SettingsSection
      title="Eating rhythm"
      footnote="Nudge when the window opens, with a 30 min snooze. One softer reminder at the end."
    >
      <SettingsStepperRow label="Nudge me after" value="3 h" />
      <SettingsValueRow label="Gentle aim" value="3 meals, 2 snacks" />
      <SettingsSwitchRow label="Nudges" on={nudges} />
    </SettingsSection>
  );
}
