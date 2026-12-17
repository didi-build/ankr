import "../rhythm-base/rhythm.css";
import "./PersonButton.css";
import { useState } from "react";

export type PersonAvatarProps = {
  /** The person's name, for the first letter when there is no photo. */
  name: string;
  /** The Google profile photo's address; without it (or if it fails to load) the first letter. */
  pictureUrl?: string;
  /** 44 for the button on My rhythm, 64 for the Account sheet's header. */
  size?: 44 | 64;
};

/** The person's photo, or their first letter on the accent's soft tint. Decorative. */
export function PersonAvatar({ name, pictureUrl, size = 44 }: PersonAvatarProps) {
  const [failed, setFailed] = useState(false);
  const letter = (name.trim()[0] ?? "?").toUpperCase();
  return (
    <span className={`r-avatar r-avatar--${size}`} aria-hidden="true">
      {pictureUrl && !failed ? (
        <img
          src={pictureUrl}
          alt=""
          referrerPolicy="no-referrer"
          onError={() => setFailed(true)}
        />
      ) : (
        letter
      )}
    </span>
  );
}

export type PersonButtonProps = PersonAvatarProps & {
  onClick?: () => void;
};

/** The person button on My rhythm: opens the Account sheet. */
export function PersonButton({ onClick, ...avatar }: PersonButtonProps) {
  return (
    <button
      type="button"
      className="r-person-btn r-press"
      aria-label="Account"
      onClick={onClick}
    >
      <PersonAvatar {...avatar} size={44} />
    </button>
  );
}
