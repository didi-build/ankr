import "../../components/rhythm-base/rhythm.css";
import "../app-frame.css";
import "./AddScreen.css";
import { Button } from "../../components/button/Button.js";
import { NavBar, type Tab } from "../../components/nav-bar/NavBar.js";
import { OrbitButton } from "../../components/orbit-button/OrbitButton.js";
import {
  ReviewStack,
  type ReviewPhoto,
} from "../../components/review-stack/ReviewStack.js";
import {
  CheckIcon,
  ChevronDownIcon,
  LinkIcon,
  PlusIcon,
} from "../../components/rhythm-base/icons.js";
import { Toast } from "../../components/toast/Toast.js";
import { Viewfinder } from "../../components/viewfinder/Viewfinder.js";

export type AddReview = {
  /** "3:12 pm": when it was eaten. It starts as the first photo's time (or now, with no photo). */
  stamp: string;
  /**
   * The same time as "15:12" for the phone's time picker. Tapping the stamp opens the picker, so
   * it can be set to when it was really eaten; the name and the countdown follow it.
   */
  timeValue?: string;
  /** The name from the time of day, or the joined entry's name. */
  name: string;
  photos: ReviewPhoto[];
  /**
   * An entry logged within the last hour that this one may join (ADR 0011). `joined` says whether
   * the new photos are part of it right now.
   */
  recent?: { time: string; name: string; joined: boolean };
  /** The note in the box: the joined entry's note, or empty. */
  note: string;
  /** True while saving: Save reads "Saving…" and does nothing. */
  saving?: boolean;
};

export type AddScreenProps =
  | {
      step: "viewfinder";
      time: string;
      period: string;
      dateLabel: string;
      /** The live camera in the frame (the app). */
      stream?: MediaStream | null;
      /** A quiet line in the frame, for example why the live camera isn't showing. */
      cameraNote?: string;
      /** A photo is being taken. */
      busy?: boolean;
      /** An extra photo for the review: offers a way back to it. */
      cancellable?: boolean;
    }
  | { step: "review"; review: AddReview }
  | { step: "saved"; title: string; next: string };

export type AddScreenHandlers = {
  /** A short message over the nav, for example when a save failed. */
  toast?: string;
  onTakePhoto?: () => void;
  onChoosePhoto?: () => void;
  /** Back from the camera to the review, without a new photo. */
  onCancelPhoto?: () => void;
  onRetake?: (index: number) => void;
  onAddPhoto?: () => void;
  onToggleJoin?: () => void;
  onNoteChange?: (note: string) => void;
  /** A time picked for the entry, as "HH:MM". */
  onTimeChange?: (value: string) => void;
  /** "No photo" on the viewfinder. */
  onNoPhoto?: () => void;
  onSave?: () => void;
  onSeeDay?: () => void;
  onAddAnother?: () => void;
  onNav?: (tab: Tab) => void;
  /**
   * Draws the screen's own bottom nav (default). The app passes false and draws one shared nav,
   * so its thumb slides between tabs and it stays put while pages change.
   */
  nav?: boolean;
};

/** The small × on the "With 12:10 lunch" chip. */
function CloseIcon() {
  return (
    <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true">
      <path d="M6 6l12 12M18 6L6 18" />
    </svg>
  );
}

function Review({ review, h }: { review: AddReview; h: AddScreenHandlers }) {
  const { recent } = review;
  const joined = recent?.joined === true;
  const meal = recent?.name.toLowerCase() ?? "";
  return (
    <div className="r-add-review r-swap">
      <div className="r-add-title">
        <h1 className="r-headline r-rise">{review.name}</h1>
        <div className="r-add-meta">
          <label className="r-add-time r-tn">
            at <span className="r-add-time-value">{review.stamp}</span>
            <ChevronDownIcon size={14} />
            {/* The phone's own time picker, opened by tapping anywhere on the time. */}
            <input
              type="time"
              className="r-add-time-input"
              aria-label={`When you ate: ${review.stamp}`}
              value={review.timeValue ?? ""}
              onChange={(e) => h.onTimeChange?.(e.target.value)}
              onClick={(e) => {
                // Desktop browsers only open the picker from its own icon; ask for it directly.
                try {
                  e.currentTarget.showPicker?.();
                } catch {
                  // Already open, or not allowed here: the field still works by typing.
                }
              }}
            />
          </label>
          {recent !== undefined &&
            (joined ? (
              <span className="r-add-joined r-tn">
                <LinkIcon size={14} />
                With {recent.time} {meal}
                <button
                  type="button"
                  className="r-add-unjoin r-press"
                  aria-label={`Make it separate from ${recent.time} ${meal}`}
                  onClick={h.onToggleJoin}
                >
                  <CloseIcon />
                </button>
              </span>
            ) : (
              <button
                type="button"
                className="r-add-rejoin r-press r-tn"
                onClick={h.onToggleJoin}
              >
                <PlusIcon size={14} />
                Add to {recent.time} {meal}
              </button>
            ))}
        </div>
      </div>
      <ReviewStack
        photos={review.photos}
        onRetake={h.onRetake}
        onAddPhoto={h.onAddPhoto}
      />
      {joined ? (
        <div className="r-add-note-label r-swap">
          <span className="r-tn">Note on this {meal}</span>
          {/* The joined entry's note: entries are not edited in v1, so it shows as plain text. */}
          <p className={`r-add-note${review.note ? "" : " r-add-note--empty"}`}>
            {review.note || "No note"}
          </p>
        </div>
      ) : (
        <textarea
          className="r-add-note r-swap"
          aria-label="Note"
          placeholder="Add a note, if you like"
          value={review.note}
          onChange={(e) => h.onNoteChange?.(e.target.value)}
        />
      )}
      <OrbitButton
        shape="wide"
        label={review.saving ? "Saving…" : "Save"}
        disabled={review.saving}
        onClick={h.onSave}
      />
    </div>
  );
}

/**
 * Add: Viewfinder (or "No photo"), then review (time you can change, auto name, join the last
 * entry or not, photos, note), then saved.
 * The home-screen shortcut opens it directly.
 */
export function AddScreen(props: AddScreenProps & AddScreenHandlers) {
  return (
    <div className="r-screen">
      {props.step === "viewfinder" && (
        <Viewfinder
          time={props.time}
          period={props.period}
          dateLabel={props.dateLabel}
          stream={props.stream}
          note={props.cameraNote}
          busy={props.busy}
          onCancel={props.cancellable ? props.onCancelPhoto : undefined}
          onTakePhoto={props.onTakePhoto}
          onChoosePhoto={props.onChoosePhoto}
          onNoPhoto={props.onNoPhoto}
        />
      )}
      {props.step === "review" && <Review review={props.review} h={props} />}
      {props.step === "saved" && (
        <div className="r-add-done r-swap">
          <span className="r-add-check">
            <CheckIcon size={34} stroke="#042F2B" />
          </span>
          <h1 className="r-headline r-rise">{props.title}</h1>
          <p className="r-add-done-next r-tn r-rise">{props.next}</p>
          <div className="r-add-done-actions">
            <Button size="lg" onClick={props.onSeeDay}>
              See your day
            </Button>
            <Button size="lg" variant="outline" onClick={props.onAddAnother}>
              Add another
            </Button>
          </div>
        </div>
      )}
      {props.toast !== undefined && (
        <div className="r-add-toast">
          <Toast message={props.toast} />
        </div>
      )}
      <div className="r-nav-space" aria-hidden="true" />
      {props.nav !== false && (
        <div className="r-app-nav">
          <NavBar active="add" onGo={props.onNav} />
        </div>
      )}
    </div>
  );
}
