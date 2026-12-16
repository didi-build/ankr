import "../rhythm-base/rhythm.css";
import "./Toast.css";

export type ToastProps = {
  message: string;
  /** An optional link at the end, such as "Get it". */
  action?: { label: string; href: string };
  /** Shows a "Not now" button that calls this. */
  onDismiss?: () => void;
};

/** A short confirmation or offer. The screen places it. */
export function Toast({ message, action, onDismiss }: ToastProps) {
  return (
    <div className="r-toast" role="status" aria-live="polite">
      <span className="r-toast-dot" aria-hidden="true" />
      <span className="r-toast-message">{message}</span>
      {onDismiss && (
        <button
          type="button"
          className="r-bare r-press r-toast-dismiss"
          onClick={onDismiss}
        >
          Not now
        </button>
      )}
      {action && (
        <a className="r-press r-toast-action" href={action.href}>
          {action.label}
        </a>
      )}
    </div>
  );
}
