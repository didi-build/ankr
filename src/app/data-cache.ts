// The app's memory of what the server last answered (ADR 0023): one entry per request, shared by
// every page, so a page that comes back (a swipe, a tab, the shell's prefetch) draws at once from
// what is known and refreshes quietly behind it (stale-while-revalidate).
//
// Plain TypeScript with no React or browser, so it is unit-tested (test/app-data-cache.test.ts).
// React reads it through `useLoad` (./use-load.ts) with `useSyncExternalStore`, which is why each
// entry is an immutable snapshot replaced on every change.
//
// Memory only, for now: a fresh open still asks the server once. Keeping the last answers on the
// phone for offline reads is ADR 0010 point 7, in the offline ticket, and can sit behind this same
// class.

export interface CacheEntry<T = unknown> {
  /** The last good answer, kept while a refresh is under way or after a refresh fails. */
  readonly data?: T;
  /** The last refresh's failure, cleared by the next success. */
  readonly error?: unknown;
  /** When `data` arrived (ms since epoch). */
  readonly fetchedAt?: number;
  /** A request for this key is in flight. */
  readonly fetching: boolean;
  /** A write made `data` out of date: the next read refreshes it however recent it is. */
  readonly stale: boolean;
}

/** A request the cache can answer: its key and how to ask the server. */
export interface Query<T> {
  key: string;
  load: () => Promise<T>;
}

/** Answers younger than this are not asked again when a page mounts (a swipe, a prefetch). */
export const FRESH_MS = 30_000;

const EMPTY: CacheEntry = { fetching: false, stale: false };

export class DataCache {
  private readonly entries = new Map<string, CacheEntry>();
  private readonly inFlight = new Map<string, Promise<unknown>>();
  private readonly listeners = new Set<() => void>();
  private readonly now: () => number;
  /** Bumped by `clear`, so an answer to a request made before it is dropped. */
  private generation = 0;
  /** Bumped by `invalidateAll`, so an answer to a request made before a write stays stale. */
  private writes = 0;

  constructor(now: () => number = () => Date.now()) {
    this.now = now;
  }

  /** What is known for `key`. The same object until the entry changes. */
  peek<T>(key: string): CacheEntry<T> {
    return (this.entries.get(key) ?? EMPTY) as CacheEntry<T>;
  }

  /**
   * Whether `key` should be asked: never asked, marked stale, or answered longer than FRESH_MS ago.
   * Not while a request is in flight, and not after a failure until something marks it stale.
   */
  needsLoad(key: string): boolean {
    const entry = this.entries.get(key);
    if (!entry) return true;
    if (entry.fetching) return false;
    if (entry.stale) return true;
    // A failed answer is asked again after a write or when the app comes back (`invalidateAll`),
    // not in a loop.
    if (entry.error !== undefined) return false;
    if (entry.fetchedAt === undefined) return true;
    return this.now() - entry.fetchedAt >= FRESH_MS;
  }

  /**
   * Asks the server, or joins the request already in flight for this key. The answer replaces the
   * entry's data; an answer equal to the one held keeps the old object, so pages don't re-render
   * for nothing. A failure keeps the old data and records the error.
   */
  load<T>(query: Query<T>): Promise<T> {
    const running = this.inFlight.get(query.key);
    if (running) return running as Promise<T>;
    const generation = this.generation;
    const writes = this.writes;
    this.set(query.key, { ...this.peek(query.key), fetching: true });
    // The request leaves `inFlight` BEFORE its answer is announced. A page reloading from inside
    // that announcement (React runs a kept page's effect right there) must start a new request,
    // not join this one, whose answer a write may have made out of date already.
    const done = () => {
      if (this.inFlight.get(query.key) === request) this.inFlight.delete(query.key);
    };
    const request: Promise<T> = query.load().then(
      (data) => {
        done();
        if (generation === this.generation) {
          const held = this.peek<T>(query.key).data;
          this.set(query.key, {
            data: held !== undefined && sameJson(held, data) ? held : data,
            fetchedAt: this.now(),
            fetching: false,
            stale: writes !== this.writes,
          });
        }
        return data;
      },
      (error: unknown) => {
        done();
        if (generation === this.generation) {
          this.set(query.key, { ...this.peek(query.key), error, fetching: false });
        }
        throw error;
      },
    );
    // The caller handles the failure; the copy kept here must not count as unhandled.
    request.catch(() => undefined);
    this.inFlight.set(query.key, request);
    return request;
  }

  /** Loads `query` only if `needsLoad` says so (for prefetching). Failures are left for the page. */
  prefetch<T>(query: Query<T>): void {
    if (this.needsLoad(query.key)) this.load(query).catch(() => undefined);
  }

  /**
   * After a write (a new log, a closed day): every entry is out of date. Data stays on screen;
   * pages that show it refresh it (`useLoad` reloads stale entries).
   */
  invalidateAll(): void {
    this.writes += 1;
    for (const [key, entry] of this.entries) {
      if (!entry.stale) this.entries.set(key, { ...entry, stale: true });
    }
    this.emit();
  }

  /** Settles once no request is in flight, including ones that start while it waits. */
  async whenIdle(): Promise<void> {
    while (this.inFlight.size > 0) {
      await Promise.allSettled([...this.inFlight.values()]);
    }
  }

  /** Forgets everything (signed out), and ignores answers still on their way. */
  clear(): void {
    this.generation += 1;
    this.entries.clear();
    this.inFlight.clear();
    this.emit();
  }

  /** Called after every change. Returns the unsubscribe. */
  subscribe = (listener: () => void): (() => void) => {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  };

  private set(key: string, entry: CacheEntry): void {
    this.entries.set(key, entry);
    this.emit();
  }

  private emit(): void {
    for (const listener of [...this.listeners]) listener();
  }
}

function sameJson(a: unknown, b: unknown): boolean {
  try {
    return JSON.stringify(a) === JSON.stringify(b);
  } catch {
    return false;
  }
}
