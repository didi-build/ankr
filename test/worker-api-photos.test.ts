// Seam: the photo routes of src/worker/api.ts (unit: `createApi` on the in-memory EntryRepo and
// PhotoStore, test/api-harness.ts; ticket 7, ADR 0009). Both memory adapters pass the same
// contracts as D1 and R2 (test/entry-repo-contract.ts, test/photo-store-contract.ts), so these
// answers hold on staging's bindings too; test/worker-api-d1.test.ts runs one upload end to end on
// local D1 and R2.
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { photoKey } from "../src/core/ports.ts";
import { MAX_PHOTO_BYTES } from "../src/worker/validate.ts";
import { ALICE, at, BOB, setup, TZ } from "./api-harness.ts";
import { containsText, fakeJpeg, SECRET } from "./jpeg-fixture.ts";

const TAKEN = at("2026-12-14T17:10:00Z"); // 12:10 PM in Toronto

/** Alice's entry with an id, ready for photos. */
async function withEntry(harness = setup()) {
  const entryId = randomUUID();
  const answer = await harness.putEntry(entryId, { startedAt: TAKEN, tz: TZ });
  expect(answer.status).toBe(201);
  return { ...harness, entryId };
}

function photoPath(entryId: string, photoId: string, takenAt: number | string = TAKEN) {
  return `/api/entries/${entryId}/photos/${photoId}?takenAt=${takenAt}`;
}

async function readBytes(answer: Response): Promise<Uint8Array> {
  return new Uint8Array(await answer.arrayBuffer());
}

describe("auth on the photo routes", () => {
  it("answers 401 with no user, before validating anything", async () => {
    const { call } = setup();
    for (const [method, path] of [
      ["PUT", "/api/entries/x/photos/y"],
      ["GET", "/api/photos/not-a-uuid"],
    ]) {
      const answer = await call(method!, path!, { user: null });
      expect(answer.status, `${method} ${path}`).toBe(401);
    }
  });

  it("answers 405 with Allow for a wrong method", async () => {
    const { call } = setup();
    const id = randomUUID();
    const put = await call("PUT", `/api/photos/${id}`);
    expect(put.status).toBe(405);
    expect(put.headers.get("allow")).toBe("GET");
    const get = await call("GET", `/api/entries/${id}/photos/${id}`);
    expect(get.status).toBe(405);
    expect(get.headers.get("allow")).toBe("PUT");
  });
});

describe("PUT /api/entries/{id}/photos/{photoId}", () => {
  it("stores a new photo: 201, file in R2 under the user's key, row marked uploaded", async () => {
    const { call, repo, photos, entryId } = await withEntry();
    const photoId = randomUUID();
    const answer = await call("PUT", photoPath(entryId, photoId), {
      bytes: fakeJpeg(1600, 1200),
    });
    expect(answer.status).toBe(201);
    expect(answer.headers.get("cache-control")).toBe("no-store");
    const body = await answer.json();
    expect(body).toEqual({
      id: photoId,
      entryId,
      takenAt: TAKEN,
      position: 0,
      width: 1600,
      height: 1200,
      uploadedAt: expect.any(Number),
      url: `/api/photos/${photoId}`,
    });
    expect(JSON.stringify(body)).not.toContain("users/");
    expect(photos.keys()).toEqual([photoKey(ALICE, entryId, photoId)]);
    const stored = await repo.getPhoto(ALICE, photoId);
    expect(stored?.uploadedAt).toBe(body.uploadedAt);
  });

  it("strips the photo's metadata and takes its size from the file, not the client", async () => {
    const { call, repo, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg(900, 1600) });
    const file = await readBytes(await call("GET", `/api/photos/${photoId}`));
    expect(containsText(file, SECRET)).toBe(false);
    expect(await repo.getPhoto(ALICE, photoId)).toMatchObject({
      width: 900,
      height: 1600,
      bytes: file.length,
    });
  });

  it("numbers an entry's photos in the order they arrive", async () => {
    const { call, entryId } = await withEntry();
    const positions = [];
    for (let index = 0; index < 3; index += 1) {
      const answer = await call("PUT", photoPath(entryId, randomUUID()), {
        bytes: fakeJpeg(),
      });
      positions.push((await answer.json()).position);
    }
    expect(positions).toEqual([0, 1, 2]);
  });

  it("answers a retry of a finished upload with 200 and the same photo, without reading the body", async () => {
    const { call, entryId } = await withEntry();
    const photoId = randomUUID();
    const first = await (
      await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg() })
    ).json();
    const retry = await call("PUT", photoPath(entryId, photoId), {
      bytes: new Uint8Array([1, 2, 3]),
      contentType: "text/plain",
    });
    expect(retry.status).toBe(200);
    expect(await retry.json()).toEqual(first);
  });

  it("finishes an upload whose row was stored before the file (a retry after a lost write)", async () => {
    const { call, repo, photos, entryId } = await withEntry();
    const photoId = randomUUID();
    const put = photos.put.bind(photos);
    photos.put = () => Promise.reject(new Error("R2 down"));
    expect(
      (await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg() })).status,
    ).toBe(500);
    photos.put = put;
    expect((await repo.getPhoto(ALICE, photoId))?.uploadedAt).toBeNull();
    expect((await call("GET", `/api/photos/${photoId}`)).status).toBe(404);

    const retry = await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg() });
    expect(retry.status).toBe(200);
    expect((await retry.json()).url).toBe(`/api/photos/${photoId}`);
    expect((await call("GET", `/api/photos/${photoId}`)).status).toBe(200);
  });

  it("answers 404 for an entry that doesn't exist or is another user's", async () => {
    const { call, entryId } = await withEntry();
    for (const [user, entry] of [
      [ALICE, randomUUID()],
      [BOB, entryId],
    ] as const) {
      const answer = await call("PUT", photoPath(entry, randomUUID()), {
        bytes: fakeJpeg(),
        user,
      });
      expect(answer.status).toBe(404);
      expect(await answer.json()).toEqual({ error: "entry_not_found" });
    }
  });

  it("answers 409 for a photo id already used by another entry or another user", async () => {
    const harness = await withEntry();
    const photoId = randomUUID();
    await harness.call("PUT", photoPath(harness.entryId, photoId), {
      bytes: fakeJpeg(),
    });

    const other = await withEntry(harness);
    const sameUser = await harness.call("PUT", photoPath(other.entryId, photoId), {
      bytes: fakeJpeg(),
    });
    expect(sameUser.status).toBe(409);
    expect(await sameUser.json()).toEqual({ error: "id_taken", field: "photoId" });

    const bobEntry = randomUUID();
    await harness.putEntry(bobEntry, { startedAt: TAKEN, tz: TZ }, BOB);
    const otherUser = await harness.call("PUT", photoPath(bobEntry, photoId), {
      bytes: fakeJpeg(),
      user: BOB,
    });
    expect(otherUser.status).toBe(409);
    expect(harness.photos.keys()).toEqual([photoKey(ALICE, harness.entryId, photoId)]);
  });

  it("answers 400 naming the field for bad ids, a bad takenAt, or bytes that aren't a JPEG", async () => {
    const { call, entryId } = await withEntry();
    const id = randomUUID();
    for (const [path, bytes, field] of [
      [`/api/entries/nope/photos/${id}?takenAt=${TAKEN}`, fakeJpeg(), "entryId"],
      [
        `/api/entries/${entryId}/photos/${id.toUpperCase()}?takenAt=${TAKEN}`,
        fakeJpeg(),
        "photoId",
      ],
      [`/api/entries/${entryId}/photos/${id}`, fakeJpeg(), "takenAt"],
      [photoPath(entryId, id, "noon"), fakeJpeg(), "takenAt"],
      [photoPath(entryId, id, at("2019-12-31T00:00:00Z")), fakeJpeg(), "takenAt"],
      [photoPath(entryId, id, at("2026-12-15T03:00:00Z")), fakeJpeg(), "takenAt"],
      [photoPath(entryId, id), new Uint8Array(), "photo"],
      [photoPath(entryId, id), new Uint8Array([0xff, 0xd8, 0xff, 0xd9]), "photo"],
    ] as const) {
      const answer = await call("PUT", path, { bytes });
      expect(answer.status, path).toBe(400);
      expect(await answer.json(), path).toEqual({ error: "invalid_request", field });
    }
  });

  it("answers 415 for another content type and 413 for a photo over the size limit", async () => {
    const { call, entryId } = await withEntry();
    const png = await call("PUT", photoPath(entryId, randomUUID()), {
      bytes: fakeJpeg(),
      contentType: "image/png",
    });
    expect(png.status).toBe(415);
    const huge = new Uint8Array(MAX_PHOTO_BYTES + 1);
    huge.set(fakeJpeg());
    const tooLarge = await call("PUT", photoPath(entryId, randomUUID()), {
      bytes: huge,
    });
    expect(tooLarge.status).toBe(413);
    expect(await tooLarge.json()).toEqual({ error: "photo_too_large" });
  });
});

describe("GET /api/photos/{photoId}", () => {
  it("streams the photo as JPEG with long private caching", async () => {
    const { call, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), {
      bytes: fakeJpeg(800, 600, false),
    });
    const answer = await call("GET", `/api/photos/${photoId}`);
    expect(answer.status).toBe(200);
    expect(answer.headers.get("content-type")).toBe("image/jpeg");
    expect(answer.headers.get("cache-control")).toBe(
      "private, max-age=31536000, immutable",
    );
    expect(answer.headers.get("x-content-type-options")).toBe("nosniff");
    const bytes = await readBytes(answer);
    expect(answer.headers.get("content-length")).toBe(String(bytes.length));
    expect([...bytes]).toEqual([...fakeJpeg(800, 600, false)]);
  });

  it("answers the same 404 for another user's photo as for one that doesn't exist", async () => {
    const { call, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg() });
    const bobs = await call("GET", `/api/photos/${photoId}`, { user: BOB });
    const missing = await call("GET", `/api/photos/${randomUUID()}`);
    expect([bobs.status, missing.status]).toEqual([404, 404]);
    expect(await bobs.text()).toBe(await missing.text());
    expect(bobs.headers.get("cache-control")).toBe("no-store");
  });

  it("answers 404 when the photo's file is missing from the bucket", async () => {
    const { call, photos, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg() });
    await photos.delete(photoKey(ALICE, entryId, photoId));
    expect((await call("GET", `/api/photos/${photoId}`)).status).toBe(404);
  });

  it("answers 400 for an id that isn't a UUID", async () => {
    const { call } = setup();
    const answer = await call("GET", "/api/photos/not-a-uuid");
    expect(answer.status).toBe(400);
    expect(await answer.json()).toEqual({ error: "invalid_request", field: "photoId" });
  });
});

describe("photos in the day views", () => {
  it("lists each entry's photos in order, with a link once uploaded", async () => {
    const { call, repo, entryId } = await withEntry();
    const [first, second] = [randomUUID(), randomUUID()];
    await call("PUT", photoPath(entryId, first), { bytes: fakeJpeg(1600, 1200) });
    // A row whose file hasn't arrived yet: listed, with no link.
    await repo.putPhoto(ALICE, {
      id: second,
      entryId,
      takenAt: TAKEN + 60_000,
      position: 1,
      r2Key: photoKey(ALICE, entryId, second),
      width: 1200,
      height: 1600,
      bytes: 1,
      uploadedAt: null,
    });
    const day = await (await call("GET", "/api/days/2026-12-14")).json();
    expect(day.entries[0].photos).toEqual([
      expect.objectContaining({ id: first, position: 0, url: `/api/photos/${first}` }),
      expect.objectContaining({ id: second, position: 1, url: null, uploadedAt: null }),
    ]);
    const range = await (
      await call("GET", "/api/days?from=2026-12-14&to=2026-12-14")
    ).json();
    expect(range.days[0].entries[0].photos).toEqual(day.entries[0].photos);
  });

  it("gives an entry with no photos an empty list", async () => {
    const { call } = await withEntry();
    const day = await (await call("GET", "/api/days/2026-12-14")).json();
    expect(day.entries[0].photos).toEqual([]);
  });
});

describe("DELETE /api/entries/{id} (ADR 0040)", () => {
  it("removes the entry, its photo and the file; a retry answers the same", async () => {
    const { call, repo, photos, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg(1600, 1200) });
    const key = photoKey(ALICE, entryId, photoId);
    expect(await photos.get(key)).not.toBeNull();

    for (let i = 0; i < 2; i++) {
      const answer = await call("DELETE", `/api/entries/${entryId}`);
      expect(answer.status).toBe(204);
    }
    expect(await photos.get(key)).toBeNull();
    expect(await repo.listAllEntries(ALICE)).toEqual([]);
    expect((await call("GET", `/api/photos/${photoId}`)).status).toBe(404);
  });

  it("leaves another user's entry and file alone, with the same answer", async () => {
    const { call, repo, photos, entryId } = await withEntry();
    const photoId = randomUUID();
    await call("PUT", photoPath(entryId, photoId), { bytes: fakeJpeg(1600, 1200) });
    const answer = await call("DELETE", `/api/entries/${entryId}`, { user: BOB });
    expect(answer.status).toBe(204);
    expect(await repo.listAllEntries(ALICE)).toHaveLength(1);
    expect(await photos.get(photoKey(ALICE, entryId, photoId))).not.toBeNull();
  });

  it("keeps the entry when its files can't be removed, so a retry finishes", async () => {
    const { call, repo, photos, entryId } = await withEntry();
    const remove = photos.deleteUnder.bind(photos);
    photos.deleteUnder = () => Promise.reject(new Error("storage is down"));
    expect((await call("DELETE", `/api/entries/${entryId}`)).status).toBe(500);
    expect(await repo.listAllEntries(ALICE)).toHaveLength(1);
    photos.deleteUnder = remove;
    expect((await call("DELETE", `/api/entries/${entryId}`)).status).toBe(204);
    expect(await repo.listAllEntries(ALICE)).toEqual([]);
  });
});
