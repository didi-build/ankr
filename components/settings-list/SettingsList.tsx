import "../rhythm-base/rhythm.css";
import "./SettingsList.css";
import type { ReactNode } from "react";
import { Chip } from "../chip/Chip.js";
import { ChevronRightIcon, InfoIcon } from "../rhythm-base/icons.js";

export type SettingsSectionProps = {
  /** The small heading. Leave it out when the first row is the title (a switch row with `title`). */
  title?: string;
  /** A line in the accent's text colour under the heading. */
  lede?: string;
  footnote?: string;
  children: ReactNode;
};

export function SettingsSection({
  title,
  lede,
  footnote,
  children,
}: SettingsSectionProps) {
  return (
    <section className={title === undefined ? "r-set r-set--titled-row" : "r-set"}>
      {title !== undefined && <p className="r-kick">{title}</p>}
      {lede !== undefined && <p className="r-set-lede">{lede}</p>}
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

/** A setting shown as quiet text on the right, such as a sound's name. */
export function SettingsTextRow({ label, value }: { label: string; value: string }) {
  return (
    <div className="r-set-row">
      <span className="r-set-label">{label}</span>
      <span className="r-set-value">{value}</span>
    </div>
  );
}

export type SettingsGrantLineProps = {
  /** "Android isn’t letting Ankr show notifications." */
  text: string;
  /** "Grant permission" */
  action: string;
  onAction?: () => void;
};

/** A small grey line under a switch whose permission is missing, with the way to grant it. */
export function SettingsGrantLine({ text, action, onAction }: SettingsGrantLineProps) {
  return (
    <div className="r-set-grant" role="status">
      <InfoIcon size={15} />
      <span className="r-set-grant-text">{text}</span>
      <button type="button" className="r-set-grant-action r-press" onClick={onAction}>
        {action}
      </button>
    </div>
  );
}

export type SettingsLinkRowProps = {
  label: string;
  /** Quiet text before the chevron, such as "v19, up to date". */
  value?: string;
  /** A line under the label. */
  hint?: string;
  /** A link (a page, or a file with `download`); without it the row is a button. */
  href?: string;
  download?: boolean;
  onClick?: () => void;
};

/** A row that goes somewhere or starts something, with a chevron. */
export function SettingsLinkRow({
  label,
  value,
  hint,
  href,
  download,
  onClick,
}: SettingsLinkRowProps) {
  const inner = (
    <>
      <RowLabel label={label} hint={hint} />
      <span className="r-set-value">
        {value}
        <ChevronRightIcon size={16} />
      </span>
    </>
  );
  const cls =
    hint === undefined
      ? "r-set-row r-set-link"
      : "r-set-row r-set-link r-set-row--hint";
  return href !== undefined ? (
    <a className={cls} href={href} download={download} onClick={onClick}>
      {inner}
    </a>
  ) : (
    <button type="button" className={cls} onClick={onClick}>
      {inner}
    </button>
  );
}

function RowLabel({ label, hint }: { label: string; hint?: string }) {
  if (hint === undefined) return <span className="r-set-label">{label}</span>;
  return (
    <span className="r-set-labels">
      <span className="r-set-label">{label}</span>
      <span className="r-set-hint">{hint}</span>
    </span>
  );
}

export type SettingsStepperRowProps = {
  label: string;
  value: string;
  onLess?: () => void;
  onMore?: () => void;
  /** Shows the value without letting it change. */
  disabled?: boolean;
  /** At the end of its range: that button does nothing. */
  atLeast?: boolean;
  atMost?: boolean;
};

/** A setting changed in steps with − and +. */
export function SettingsStepperRow({
  label,
  value,
  onLess,
  onMore,
  disabled = false,
  atLeast = false,
  atMost = false,
}: SettingsStepperRowProps) {
  return (
    <div className="r-set-row r-set-row--stepper">
      <span className="r-set-label">{label}</span>
      <div className="r-stepper">
        <button
          type="button"
          className="r-press"
          aria-label={`Less: ${label}`}
          disabled={disabled || atLeast}
          onClick={onLess}
        >
          −
        </button>
        <span className="r-stepper-value r-tn">{value}</span>
        <button
          type="button"
          className="r-press"
          aria-label={`More: ${label}`}
          disabled={disabled || atMost}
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
  /** A line under the label. */
  hint?: string;
  /** The section's title: a bigger label, as the first row of a section with no heading. */
  title?: boolean;
  /** Belongs to the switch above it (indented). */
  nested?: boolean;
  onToggle?: () => void;
  disabled?: boolean;
};

export function SettingsSwitchRow({
  label,
  on,
  hint,
  title = false,
  nested = false,
  onToggle,
  disabled = false,
}: SettingsSwitchRowProps) {
  const cls = ["r-set-row", "r-set-row--switch"];
  if (hint !== undefined) cls.push("r-set-row--hint");
  if (title) cls.push("r-set-row--title");
  if (nested) cls.push("r-set-row--nested");
  return (
    <div className={cls.join(" ")}>
      <RowLabel label={label} hint={hint} />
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
