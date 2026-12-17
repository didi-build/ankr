import "../rhythm-base/rhythm.css";
import "./DeleteAccountButton.css";
import { useEffect, useRef, useState, type KeyboardEvent } from "react";
import { TrashIcon } from "../rhythm-base/icons.js";

/** At rest, after one tap, after two, after three (now held to delete). */
export type DeleteStage = 0 | 1 | 2 | 3;

const LABELS = [
  "Delete account",
  "Are you sure?",
  "Are you really sure?",
  "Hold for 5 seconds to delete",
] as const;

export type DeleteAccountButtonProps = {
  /** Called once the button has been held for `holdMs`. */
  onDelete?: () => void;
  /** True while the server deletes: the button stays full and says so. */
  deleting?: boolean;
  /** Why the last try didn't finish, in plain words. */
  notice?: string;
  /** How long to hold, in ms. 5 seconds (Settings canvas, C2_Delete). */
  holdMs?: number;
  /** Where the flow starts: the gallery shows each stage. */
  initialStage?: DeleteStage;
  /** Gallery only: how full the hold is drawn (0 to 1) at stage 3. */
  initialFill?: number;
};

/**
 * Delete account, staged so it can't happen by accident (Didi, 2026-12-17): tap "Are you sure?",
 * tap "Are you really sure?", tap "Hold for 5 seconds to delete", then hold while the red fill
 * crosses the button. Letting go early empties it; Keep my account (or leaving) starts over.
 * Muted red is used here only (ADR 0027).
 */
export function DeleteAccountButton({
  onDelete,
  deleting = false,
  notice,
  holdMs = 5000,
  initialStage = 0,
  initialFill = 0,
}: DeleteAccountButtonProps) {
  const [stage, setStage] = useState<DeleteStage>(initialStage);
  const [holding, setHolding] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const onDeleteRef = useRef(onDelete);
  onDeleteRef.current = onDelete;

  const stop = () => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    setHolding(false);
  };
  useEffect(() => stop, []);

  const start = () => {
    if (stage !== 3 || deleting || timer.current) return;
    setHolding(true);
    timer.current = setTimeout(() => {
      timer.current = null;
      setHolding(false);
      onDeleteRef.current?.();
    }, holdMs);
  };
  const reset = () => {
    stop();
    setStage(0);
  };
  const onKeyDown = (event: KeyboardEvent) => {
    if ((event.key === " " || event.key === "Enter") && !event.repeat && stage === 3) {
      event.preventDefault();
      start();
    }
  };
  const onKeyUp = (event: KeyboardEvent) => {
    if (event.key === " " || event.key === "Enter") stop();
  };

  const label = deleting ? "Deleting…" : LABELS[stage];
  const full = deleting || holding;
  const fill = deleting ? 1 : holding ? 1 : stage === 3 ? initialFill : 0;
  return (
    <div className="r-del">
      <button
        type="button"
        className={full ? "r-del-btn is-holding" : "r-del-btn"}
        style={{ ["--r-del-hold" as string]: `${holdMs}ms` }}
        disabled={deleting}
        aria-live="polite"
        onClick={() => {
          if (stage < 3) setStage((stage + 1) as DeleteStage);
        }}
        onPointerDown={start}
        onPointerUp={stop}
        onPointerLeave={stop}
        onPointerCancel={stop}
        onKeyDown={onKeyDown}
        onKeyUp={onKeyUp}
        onContextMenu={(event) => event.preventDefault()}
      >
        <span className="r-del-layer">
          {stage === 0 && !deleting && <TrashIcon size={18} />}
          {label}
        </span>
        <span
          className="r-del-layer r-del-fill"
          style={{ clipPath: `inset(0 ${100 - fill * 100}% 0 0)` }}
          aria-hidden="true"
        >
          {stage === 0 && !deleting && <TrashIcon size={18} />}
          {label}
        </span>
      </button>
      {notice && (
        <p className="r-del-notice" role="alert">
          {notice}
        </p>
      )}
      {stage > 0 && !deleting && (
        <>
          <button type="button" className="r-del-keep r-press" onClick={reset}>
            Keep my account
          </button>
          <p className="r-del-note">
            Every entry, photo and setting leaves Ankr for good. Export first if you’d
            like a copy.
          </p>
        </>
      )}
    </div>
  );
}
