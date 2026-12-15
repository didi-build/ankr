// The prototype's backend: the real Worker API (src/worker/api.ts) running in the browser on the
// in-memory adapters, so every screen shows exactly what main ships. Seeds a believable week.

import { createApi } from "../src/worker/api.ts";
import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import { MemoryPhotoStore } from "../src/adapters/memory/photo-store.ts";

const USER = "demo-user";

type DayLike = { entries?: { photos: { url: string | null }[] }[] };
const H = 3_600_000;
const M = 60_000;

const PALETTES = [
  ["#E9D8B8", "#C9A26B", "#8FA36A"],
  ["#E4DCCB", "#B5654A", "#D8B25C"],
  ["#DCE3D2", "#7E9A5B", "#E2C79B"],
  ["#EADFD3", "#9C6B4E", "#C8D39A"],
];

/** Each look is drawn once and its bytes reused, so the sample week costs four encodes, not ~30. */
const drawn = new Map<number, Promise<Uint8Array>>();
function fakePhoto(seed: number): Promise<Uint8Array> {
  const look = seed % LOOKS;
  let made = drawn.get(look);
  if (!made) {
    made = drawPhoto(look);
    drawn.set(look, made);
  }
  return made;
}

const LOOKS = 6;

async function drawPhoto(seed: number): Promise<Uint8Array> {
  const c = new OffscreenCanvas(320, 320);
  const g = c.getContext("2d")!;
  g.scale(320 / 480, 320 / 480); // drawn in 480 units, stored small: thumbnails never need more
  const [bg, a, b] = PALETTES[seed % PALETTES.length]!;
  g.fillStyle = bg!;
  g.fillRect(0, 0, 480, 480);
  g.fillStyle = "#FAF9F6";
  g.beginPath();
  g.arc(240, 250, 170, 0, Math.PI * 2);
  g.fill();
  g.strokeStyle = "rgba(0,0,0,.08)";
  g.lineWidth = 10;
  g.beginPath();
  g.arc(240, 250, 130, 0, Math.PI * 2);
  g.stroke();
  const blob = (x: number, y: number, r: number, color: string) => {
    g.fillStyle = color;
    g.beginPath();
    g.ellipse(x, y, r, r * 0.8, seed, 0, Math.PI * 2);
    g.fill();
  };
  blob(200 + (seed % 3) * 10, 220, 60, a!);
  blob(290, 280 - (seed % 2) * 20, 48, b!);
  blob(220, 310, 30, a!);
  const out = await c.convertToBlob({ type: "image/jpeg", quality: 0.8 });
  return new Uint8Array(await out.arrayBuffer());
}

export async function startFakeServer(): Promise<void> {
  const api = createApi({
    repo: new MemoryEntryRepo(),
    photos: new MemoryPhotoStore(),
    clock: { now: () => Date.now() },
    auth: { userIdFor: async () => USER },
  });
  const realFetch = window.fetch.bind(window);
  const handle = async (path: string, init?: RequestInit): Promise<Response> => {
    if (path === "/api/auth/session")
      return Response.json({ signedIn: true, hasPasskey: true });
    if (path.startsWith("/api/auth/") || path.startsWith("/api/account"))
      return new Response(null, { status: 204 });
    const answer = await api(new Request(new URL(path, "https://ankr.demo"), init));
    // Photos are <img> addresses, not fetches, so day answers point them at blob: URLs instead.
    if (
      !path.startsWith("/api/days") ||
      !answer.ok ||
      (init?.method ?? "GET") !== "GET"
    )
      return answer;
    const body = (await answer.json()) as { days?: DayLike[] } & DayLike;
    for (const day of body.days ?? [body]) {
      for (const entry of day.entries ?? []) {
        for (const photo of entry.photos)
          if (photo.url) photo.url = await blobUrl(photo.url);
      }
    }
    return Response.json(body);
  };
  const blobs = new Map<string, string>();
  const blobUrl = async (url: string): Promise<string> => {
    const known = blobs.get(url);
    if (known) return known;
    const file = await api(new Request(new URL(url, "https://ankr.demo")));
    const made = URL.createObjectURL(await file.blob());
    blobs.set(url, made);
    return made;
  };
  window.fetch = (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    const path = url.startsWith("/")
      ? url
      : new URL(url).pathname + new URL(url).search;
    return path.startsWith("/api/") ? handle(path, init) : realFetch(input, init);
  };

  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const send = (path: string, method: string, body: unknown) =>
    handle(path, {
      method,
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
    });
  await send("/api/settings", "PUT", { tz, dayCutoffMinutes: 300 });

  let seed = 0;
  const log = async (startedAt: number, note: string | null, photos: number) => {
    const id = crypto.randomUUID();
    await send(`/api/entries/${id}`, "PUT", { startedAt, tz, note });
    for (let i = 0; i < photos; i++) {
      const jpeg = await fakePhoto(seed++);
      await handle(
        `/api/entries/${id}/photos/${crypto.randomUUID()}?takenAt=${startedAt + i * 4 * M}`,
        {
          method: "PUT",
          headers: { "content-type": "image/jpeg" },
          body: new Blob([jpeg.slice()], { type: "image/jpeg" }),
        },
      );
    }
  };

  // Past six days: four entries each, then Going to bed.
  const now = Date.now();
  const midnight = new Date();
  midnight.setHours(0, 0, 0, 0);
  const notes = [
    "After the gym.",
    null,
    "Apple and almonds",
    "Out with a friend, nice and slow.",
    null,
  ];
  for (let d = 6; d >= 1; d--) {
    const base = midnight.getTime() - d * 24 * H;
    const jitter = (d * 7) % 25;
    const times = [9 * H + 35 * M, 12 * H + 40 * M, 16 * H + 5 * M, 19 * H + 20 * M];
    for (let i = 0; i < times.length; i++) {
      if (d === 3 && i === 2) continue; // one lighter day
      await log(
        base + times[i]! + jitter * M,
        notes[(d + i) % notes.length]!,
        (d + i) % 3 === 0 ? 2 : 1,
      );
    }
    const day = new Date(base).toLocaleDateString("en-CA");
    await handle(`/api/days/${day}/close`, { method: "POST" });
  }
  // Today: breakfast and lunch, timed from now so the countdown is live.
  const lunch = now - 2 * H - 15 * M;
  if (lunch - 3 * H - 30 * M > midnight.getTime() + 5 * H) {
    await log(lunch - 3 * H - 30 * M, "Really hungry.", 1);
  }
  if (lunch > midnight.getTime() + 5 * H)
    await log(lunch, "Food came out in rounds.", 3);
}
