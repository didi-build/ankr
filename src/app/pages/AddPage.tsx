// Add wired to data (the Log food shortcut opens it at /add). Viewfinder → the phone's camera or
// photo library → review → save:
//
// - Each photo is prepared on the phone (src/app/photo-prep.ts: resized, upright, no metadata).
// - Within an hour of the last entry, the new photos are offered as part of it (ADR 0011,
//   `offersJoinLastEntry`); joining is the default and "Make it separate" undoes it.
// - Save `PUT`s the entry (unless joining), then each photo. Ids are made here once (ADR 0010), so
//   pressing Save again after a failure repeats the same writes and never makes a second entry.
//   The offline queue (ticket 9) will take over sending.

import { useEffect, useRef, useState } from "react";
import { useNavigate } from "react-router-dom";
import type { ReviewPhoto } from "../../../components/review-stack/ReviewStack.js";
import { AddScreen, type AddScreenProps } from "../../../screens/add/AddScreen.js";
import { dayFor } from "../../core/day-rules.ts";
import {
  nameEntries,
  nextWindowAfter,
  offersJoinLastEntry,
} from "../../core/entry-rules.ts";
import type { DayEntryView } from "../api.ts";
import { useApp, useMinuteClock } from "../context.tsx";
import { preparePhoto } from "../photo-prep.ts";
import { useLoad, useSignedOutGuard } from "../use-load.ts";
import { clockTime, clockWithPeriod, dayLabel, period } from "../view/format.ts";
import { photoOf } from "../view/photos.ts";
import { tabPath } from "./tabs.ts";

/** A photo taken in this Add, ready to send. */
interface Shot {
  id: string;
  takenAt: number;
  bytes: Uint8Array;
  /** An object URL for showing it before it is uploaded. */
  preview: string;
}

/** What the next file the camera or library gives is for. */
type Pending = { kind: "first" } | { kind: "add" } | { kind: "retake"; index: number };

const SAVE_FAILED = "Couldn’t save. Check your connection and try again.";

export function AddPage() {
  const { api, tz, cutoffMinutes } = useApp();
  const clock = useMinuteClock();
  const navigate = useNavigate();
  const today = dayFor(clock.now(), tz, cutoffMinutes);
  const [loaded] = useLoad(() => api.day(today), [today]);

  const [shots, setShots] = useState<Shot[]>([]);
  const [joinChoice, setJoinChoice] = useState(true);
  const [note, setNote] = useState("");
  const [saving, setSaving] = useState(false);
  const [toast, setToast] = useState<string>();
  const [saved, setSaved] = useState<{ title: string; next: string }>();
  const entryId = useRef(crypto.randomUUID());
  const camera = useRef<HTMLInputElement>(null);
  const library = useRef<HTMLInputElement>(null);
  const pending = useRef<Pending>({ kind: "first" });
  const guard = useSignedOutGuard(() => setToast(SAVE_FAILED));

  // Free the previews when leaving the page.
  const shotsRef = useRef(shots);
  shotsRef.current = shots;
  useEffect(
    () => () => shotsRef.current.forEach((s) => URL.revokeObjectURL(s.preview)),
    [],
  );

  const pick = (from: "camera" | "library", next: Pending) => {
    pending.current = next;
    (from === "camera" ? camera : library).current?.click();
  };

  const onFile = async (input: HTMLInputElement) => {
    const file = input.files?.[0];
    input.value = "";
    if (!file) return;
    try {
      const prepared = await preparePhoto(file);
      const shot: Shot = {
        id: crypto.randomUUID(),
        takenAt: Date.now(),
        bytes: prepared.bytes,
        preview: URL.createObjectURL(
          new Blob([prepared.bytes.slice()], { type: "image/jpeg" }),
        ),
      };
      const next = pending.current;
      setShots((current) => {
        if (next.kind === "retake" && current[next.index]) {
          URL.revokeObjectURL(current[next.index]!.preview);
          return current.map((s, i) =>
            i === next.index ? { ...shot, takenAt: s.takenAt } : s,
          );
        }
        return next.kind === "first" ? [shot] : [...current, shot];
      });
      setToast(undefined);
    } catch {
      setToast("That photo couldn’t be opened. Try another.");
    }
  };

  // --- What the review shows ------------------------------------------------------------------

  const startedAt = shots[0]?.takenAt ?? clock.now();
  const dayView = loaded.state === "ready" ? loaded.data : null;
  const sameDay =
    dayView !== null && dayView.day === dayFor(startedAt, tz, cutoffMinutes);
  const entries: DayEntryView[] = sameDay ? dayView.entries : [];
  const last = entries.at(-1);
  const offer =
    last !== undefined && offersJoinLastEntry(last, startedAt, tz, cutoffMinutes);
  const joined = offer && joinChoice;
  const name = joined
    ? last!.name
    : nameEntries([...entries, { startedAt, tz }], cutoffMinutes).at(-1)!;
  const earlier: ReviewPhoto[] = joined
    ? [...last!.photos]
        .sort((a, b) => a.position - b.position)
        .map((p, i) => ({
          ...photoOf(p, i),
          tag: clockTime(last!.startedAt, last!.tz),
          earlier: true,
        }))
    : [];
  const fresh: ReviewPhoto[] = shots.map((s) => ({
    url: s.preview,
    tag: joined ? "NEW" : undefined,
  }));

  const save = async () => {
    if (saving || shots.length === 0) return;
    setSaving(true);
    setToast(undefined);
    try {
      const target = joined ? last!.id : entryId.current;
      if (!joined) {
        await api.putEntry(target, { startedAt, tz, note: note.trim() || null });
      }
      for (const shot of shots) {
        await api.putPhoto(target, shot.id, shot.takenAt, shot.bytes);
      }
      const from = joined ? last!.startedAt : startedAt;
      const window = nextWindowAfter(from);
      const opens = clockTime(window.opensAt, tz);
      const closes = clockTime(window.closesAt, tz);
      setSaved(
        joined
          ? {
              title: `Added to ${last!.name.toLowerCase()}`,
              next: `Your next window still counts from ${clockTime(from, tz)}: around ${opens} to ${closes}.`,
            }
          : {
              title: `${name} saved`,
              next: `Next: something around ${opens} to ${closes} ${period(window.closesAt, tz)}.`,
            },
      );
    } catch (error) {
      guard(error);
    } finally {
      setSaving(false);
    }
  };

  const reset = () => {
    shots.forEach((s) => URL.revokeObjectURL(s.preview));
    setShots([]);
    setJoinChoice(true);
    setNote("");
    setSaved(undefined);
    setToast(undefined);
    entryId.current = crypto.randomUUID();
  };

  let screen: AddScreenProps;
  if (saved) {
    screen = { step: "saved", ...saved };
  } else if (shots.length === 0) {
    const now = clock.now();
    screen = {
      step: "viewfinder",
      time: clockTime(now, tz),
      period: period(now, tz),
      dateLabel: dayLabel(today),
    };
  } else {
    screen = {
      step: "review",
      review: {
        stamp: clockWithPeriod(startedAt, tz),
        name,
        photos: [...earlier, ...fresh],
        recent: offer
          ? { time: clockTime(last!.startedAt, last!.tz), name: last!.name, joined }
          : undefined,
        note: joined ? (last!.note ?? "") : note,
        saving,
      },
    };
  }

  return (
    <>
      <AddScreen
        key={
          screen.step === "review" ? `review-${joined}-${shots.length}` : screen.step
        }
        {...screen}
        toast={toast}
        onTakePhoto={() => pick("camera", { kind: "first" })}
        onChoosePhoto={() => pick("library", { kind: "first" })}
        onAddPhoto={() => pick("camera", { kind: "add" })}
        onRetake={(index) => {
          const own = index - earlier.length;
          if (own >= 0) pick("camera", { kind: "retake", index: own });
        }}
        onToggleJoin={() => setJoinChoice(!joinChoice)}
        onNoteChange={setNote}
        onSave={() => void save()}
        onSeeDay={() => navigate("/")}
        onAddAnother={reset}
        onNav={(tab) => navigate(tabPath(tab))}
      />
      <input
        ref={camera}
        type="file"
        accept="image/*"
        capture="environment"
        hidden
        onChange={(e) => void onFile(e.currentTarget)}
      />
      <input
        ref={library}
        type="file"
        accept="image/*"
        hidden
        onChange={(e) => void onFile(e.currentTarget)}
      />
    </>
  );
}
