// The temporary photo check page's logic (photo-check/index.html; ticket 7, ADR 0009). It uses the
// same steps the app will: prepare the photo on the phone (./photo-prep.ts), `PUT` a new entry,
// `PUT` its photo, then read the day back with its photo links. Ticket 8 deletes this page and
// wires the Rhythm screens to the same routes.

import { dayFor } from "../core/day-rules.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import { preparePhoto } from "./photo-prep.ts";

const input = document.getElementById("photo-check-input") as HTMLInputElement;
const message = document.getElementById("photo-check-message") as HTMLParagraphElement;
const list = document.getElementById("photo-check-list") as HTMLDivElement;

const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;

interface DayAnswer {
  entries: { photos: { id: string; url: string | null }[] }[];
}

/** Answers the response, or sends the person to sign in when there is no session. */
async function checked(answer: Response): Promise<Response> {
  if (answer.status === 401) {
    window.location.assign("/signin/");
    throw new Error("signed out");
  }
  if (!answer.ok) throw new Error(`the server answered ${answer.status}`);
  return answer;
}

async function showToday(): Promise<void> {
  const day = dayFor(Date.now(), tz, DEFAULT_DAY_CUTOFF_MINUTES);
  const answer = await checked(await fetch(`/api/days/${day}`));
  const { entries } = (await answer.json()) as DayAnswer;
  const photos = entries.flatMap((entry) => entry.photos);
  list.replaceChildren(
    ...photos
      .filter((photo) => photo.url)
      .map((photo) => Object.assign(new Image(), { src: photo.url!, alt: "" })),
  );
  message.textContent = `${photos.length} photo${photos.length === 1 ? "" : "s"} today (${day}).`;
}

async function addPhoto(file: File): Promise<void> {
  message.textContent = "Getting the photo ready…";
  const prepared = await preparePhoto(file);
  const takenAt = Date.now();
  const entryId = crypto.randomUUID();
  const photoId = crypto.randomUUID();
  message.textContent = `Sending ${Math.round(prepared.bytes.length / 1024)} KB…`;
  await checked(
    await fetch(`/api/entries/${entryId}`, {
      method: "PUT",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ startedAt: takenAt, tz }),
    }),
  );
  await checked(
    await fetch(`/api/entries/${entryId}/photos/${photoId}?takenAt=${takenAt}`, {
      method: "PUT",
      headers: { "content-type": "image/jpeg" },
      body: new Blob([prepared.bytes.slice()], { type: "image/jpeg" }),
    }),
  );
  await showToday();
}

input.addEventListener("change", () => {
  const file = input.files?.[0];
  input.value = "";
  if (!file) return;
  addPhoto(file).catch((error: unknown) => {
    message.textContent = `That didn't work: ${error instanceof Error ? error.message : "unknown error"}.`;
  });
});

showToday().catch(() => {
  message.textContent = "Couldn't load today's photos.";
});
