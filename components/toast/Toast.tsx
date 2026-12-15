import "../rhythm-base/rhythm.css";
import "./Toast.css";

export type ToastProps = {
  message: string;
};

/** A short confirmation. The screen places it above the nav. */
export function Toast({ message }: ToastProps) {
  return (
    <div className="r-toast" role="status" aria-live="polite">
      <span className="r-toast-dot" aria-hidden="true" />
      {message}
    </div>
  );
}
