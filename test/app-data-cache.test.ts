// Unit seam: the app's shared data cache (src/app/data-cache.ts, ADR 0023), with a fake clock and
// hand-made loaders. No React, no network.

import { describe, expect, it } from "vitest";
import { DataCache, FRESH_MS } from "../src/app/data-cache.ts";

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (error: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

function setup() {
  let now = 1_000_000;
  const cache = new DataCache(() => now);
  return { cache, tick: (ms: number) => (now += ms) };
}

describe("DataCache", () => {
  it("knows nothing at first and needs a load", () => {
    const { cache } = setup();
    expect(cache.peek("a")).toEqual({ fetching: false, stale: false });
    expect(cache.needsLoad("a")).toBe(true);
  });

  it("joins a request already in flight instead of asking twice", async () => {
    const { cache } = setup();
    let calls = 0;
    const answer = deferred<number>();
    const query = { key: "a", load: () => (calls++, answer.promise) };
    const first = cache.load(query);
    const second = cache.load(query);
    expect(cache.peek("a").fetching).toBe(true);
    expect(cache.needsLoad("a")).toBe(false);
    answer.resolve(7);
    expect(await first).toBe(7);
    expect(await second).toBe(7);
    expect(calls).toBe(1);
    expect(cache.peek("a").data).toBe(7);
  });

  it("keeps an answer fresh for FRESH_MS, then asks again", async () => {
    const { cache, tick } = setup();
    await cache.load({ key: "a", load: async () => 1 });
    expect(cache.needsLoad("a")).toBe(false);
    tick(FRESH_MS - 1);
    expect(cache.needsLoad("a")).toBe(false);
    tick(1);
    expect(cache.needsLoad("a")).toBe(true);
  });

  it("keeps the same object when the server answers the same thing", async () => {
    const { cache } = setup();
    await cache.load({ key: "a", load: async () => ({ entries: [1, 2] }) });
    const held = cache.peek("a").data;
    await cache.load({ key: "a", load: async () => ({ entries: [1, 2] }) });
    expect(cache.peek("a").data).toBe(held);
    await cache.load({ key: "a", load: async () => ({ entries: [1, 2, 3] }) });
    expect(cache.peek("a").data).toEqual({ entries: [1, 2, 3] });
  });

  it("keeps the last good data when a refresh fails, and does not retry in a loop", async () => {
    const { cache, tick } = setup();
    await cache.load({ key: "a", load: async () => 1 });
    tick(FRESH_MS);
    await expect(
      cache.load({ key: "a", load: () => Promise.reject(new Error("offline")) }),
    ).rejects.toThrow("offline");
    expect(cache.peek("a").data).toBe(1);
    expect(cache.peek("a").error).toBeInstanceOf(Error);
    expect(cache.needsLoad("a")).toBe(false);
    cache.invalidateAll();
    expect(cache.needsLoad("a")).toBe(true);
    await cache.load({ key: "a", load: async () => 2 });
    expect(cache.peek("a")).toMatchObject({ data: 2, stale: false });
    expect(cache.peek("a").error).toBeUndefined();
  });

  it("marks everything stale after a write, keeping the data to show meanwhile", async () => {
    const { cache } = setup();
    await cache.load({ key: "a", load: async () => 1 });
    await cache.load({ key: "b", load: async () => 2 });
    cache.invalidateAll();
    expect(cache.peek("a")).toMatchObject({ data: 1, stale: true });
    expect(cache.needsLoad("a")).toBe(true);
    expect(cache.needsLoad("b")).toBe(true);
  });

  it("leaves an answer stale when a write happened while it was on its way", async () => {
    const { cache } = setup();
    const answer = deferred<number>();
    const loading = cache.load({ key: "a", load: () => answer.promise });
    cache.invalidateAll();
    answer.resolve(1);
    await loading;
    expect(cache.peek("a")).toMatchObject({ data: 1, stale: true });
    expect(cache.needsLoad("a")).toBe(true);
  });

  // The Looking back bug (2026-12-18): a page kept mounted reloads from inside the change event
  // that ends its request (React runs its effect synchronously there). That reload must ask the
  // server again, not join the request that just ended with an out-of-date answer.
  it("asks again when a subscriber reloads an answer that a write made stale on its way", async () => {
    const { cache } = setup();
    const first = deferred<number>();
    let calls = 0;
    const query = {
      key: "a",
      load: () => {
        calls += 1;
        return calls === 1 ? first.promise : Promise.resolve(2);
      },
    };
    cache.subscribe(() => {
      if (cache.needsLoad("a")) void cache.load(query);
    });
    void cache.load(query);
    cache.invalidateAll();
    first.resolve(1);
    await cache.whenIdle();
    expect(calls).toBe(2);
    expect(cache.peek("a")).toMatchObject({ data: 2, stale: false });
  });

  it("asks again when a subscriber retries a failed answer that a write made stale", async () => {
    const { cache } = setup();
    const first = deferred<number>();
    let calls = 0;
    const query = {
      key: "a",
      load: () => {
        calls += 1;
        return calls === 1 ? first.promise : Promise.resolve(2);
      },
    };
    cache.subscribe(() => {
      if (cache.needsLoad("a")) cache.load(query).catch(() => undefined);
    });
    cache.load(query).catch(() => undefined);
    cache.invalidateAll();
    first.reject(new Error("offline"));
    await cache.whenIdle();
    expect(calls).toBe(2);
    expect(cache.peek("a")).toMatchObject({ data: 2, stale: false });
  });

  it("forgets everything on clear and drops answers still on their way", async () => {
    const { cache } = setup();
    await cache.load({ key: "a", load: async () => 1 });
    const answer = deferred<number>();
    const loading = cache.load({ key: "b", load: () => answer.promise });
    cache.clear();
    answer.resolve(2);
    await loading;
    expect(cache.peek("a").data).toBeUndefined();
    expect(cache.peek("b").data).toBeUndefined();
  });

  it("prefetches only what needs it and swallows failures", async () => {
    const { cache } = setup();
    let calls = 0;
    cache.prefetch({ key: "a", load: async () => (calls++, 1) });
    cache.prefetch({ key: "a", load: async () => (calls++, 1) });
    cache.prefetch({ key: "b", load: () => Promise.reject(new Error("401")) });
    await new Promise((r) => setTimeout(r, 0));
    expect(calls).toBe(1);
    expect(cache.peek("b").error).toBeInstanceOf(Error);
  });

  it("tells subscribers about each change, with a new snapshot only for the key that changed", async () => {
    const { cache } = setup();
    await cache.load({ key: "b", load: async () => 2 });
    const before = cache.peek("b");
    let calls = 0;
    const stop = cache.subscribe(() => calls++);
    await cache.load({ key: "a", load: async () => 1 });
    expect(calls).toBe(2); // fetching, then answered
    expect(cache.peek("b")).toBe(before);
    stop();
    cache.invalidateAll();
    expect(calls).toBe(2);
  });

  it("settles when idle only after every request, including one that starts while waiting", async () => {
    const { cache } = setup();
    const a = deferred<number>();
    const b = deferred<number>();
    void cache.load({ key: "a", load: () => a.promise });
    let idle = false;
    const waiting = cache.whenIdle().then(() => (idle = true));
    void cache.load({ key: "b", load: () => b.promise }).catch(() => undefined);
    a.resolve(1);
    await Promise.resolve();
    await Promise.resolve();
    expect(idle).toBe(false);
    b.reject(new Error("offline"));
    await waiting;
    expect(idle).toBe(true);
  });

  it("is idle at once with nothing in flight", async () => {
    const { cache } = setup();
    await expect(cache.whenIdle()).resolves.toBeUndefined();
  });
});
