// Seam: src/app/api.ts (unit, with a fake transport). Proves the requests the phone sends to the
// Worker's routes, and that a 401 becomes `SignedOutError` while other failures stay `ApiFailure`.
import { describe, expect, it } from "vitest";

import { AnkrApi, ApiFailure, SignedOutError, type Fetch } from "../src/app/api.ts";

function fake(answer: () => Response) {
  const calls: { path: string; init?: RequestInit }[] = [];
  const fetcher: Fetch = async (path, init) => {
    calls.push({ path, init });
    return answer();
  };
  return { api: new AnkrApi(fetcher), calls };
}

const ok = (body: unknown) => () => Response.json(body);

describe("AnkrApi", () => {
  it("reads a day and a range", async () => {
    const { api, calls } = fake(ok({ days: [] }));
    await api.days("2026-12-01", "2026-12-14");
    expect(calls[0]!.path).toBe("/api/days?from=2026-12-01&to=2026-12-14");
  });

  it("creates an entry with a JSON PUT, then uploads a photo as JPEG", async () => {
    const { api, calls } = fake(() => new Response(null, { status: 201 }));
    await api.putEntry("e1", { startedAt: 1, tz: "America/Toronto", note: null });
    await api.putPhoto("e1", "p1", 2, new Uint8Array([0xff, 0xd8]));
    expect(calls[0]).toMatchObject({
      path: "/api/entries/e1",
      init: { method: "PUT" },
    });
    expect(JSON.parse(calls[0]!.init!.body as string)).toEqual({
      startedAt: 1,
      tz: "America/Toronto",
      note: null,
    });
    expect(calls[1]!.path).toBe("/api/entries/e1/photos/p1?takenAt=2");
    expect(calls[1]!.init!.headers).toEqual({ "content-type": "image/jpeg" });
  });

  it("closes a day with a POST", async () => {
    const { api, calls } = fake(ok({}));
    await api.closeDay("2026-12-14");
    expect(calls[0]).toMatchObject({
      path: "/api/days/2026-12-14/close",
      init: { method: "POST" },
    });
  });

  it("signs out with a POST to the sign-out route", async () => {
    const { api, calls } = fake(ok({ signedIn: false }));
    await api.signOut();
    expect(calls[0]).toMatchObject({
      path: "/api/auth/sign-out",
      init: { method: "POST" },
    });
  });

  it("turns a 401 into SignedOutError and any other failure into ApiFailure", async () => {
    await expect(
      fake(() => new Response(null, { status: 401 })).api.settings(),
    ).rejects.toThrow(SignedOutError);
    const failure = fake(() => new Response(null, { status: 503 })).api.day(
      "2026-12-14",
    );
    await expect(failure).rejects.toThrow(ApiFailure);
  });

  it("reports whether a passkey answer was accepted, without throwing", async () => {
    expect(
      await fake(() => new Response(null, { status: 400 })).api.passkeyVerify(
        "login",
        {},
      ),
    ).toBe(false);
    expect(await fake(ok({})).api.passkeyVerify("register", {})).toBe(true);
  });
});
