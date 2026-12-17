// Seam: the web side of nudges (ADR 0022). Unit: the nudge list handed to the Android app from a
// day answer (pure, fixed times), the channel to the app (a fake port, no browser), and the
// Going to bed link. The rules themselves are tested in core-nudges.test.ts.
import { describe, expect, it } from "vitest";

import { HOUR_MS } from "../src/core/local-time.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../src/core/types.ts";
import type { DayView } from "../src/app/api.ts";
import { ANDROID_APP_ORIGIN, NudgeChannel } from "../src/app/nudge-channel.ts";
import { bedDayFrom } from "../src/app/view/bed-link.ts";
import { nextNudgeAt, nudgeMessage } from "../src/app/view/nudges.ts";

const TZ = "America/Toronto";
const CUTOFF = DEFAULT_DAY_CUTOFF_MINUTES;
const DAY = "2026-12-14";
/** A Toronto local time in December (UTC-5). */
const at = (local: string) => Date.parse(`${local}-05:00`);

function dayView(times: string[], closedAt?: string): DayView {
  return {
    day: DAY,
    closed: closedAt ? { closedAt: at(closedAt), closedBy: "bed" } : null,
    entries: times.map((time, i) => ({
      id: `e${i}`,
      startedAt: at(time),
      tz: TZ,
      day: DAY,
      note: null,
      createdAt: at(time),
      name: i === 0 ? "Breakfast" : "Lunch",
      gapMs: null,
      duringTheNight: false,
      photos: [],
    })),
  };
}

describe("the nudge list for the Android app", () => {
  it("lists the rest of the day after the last log, and tomorrow's morning nudge", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"]),
      TZ,
      CUTOFF,
      at("2026-12-14T10:00"),
    );
    expect(message.type).toBe("ankr.nudges");
    expect(message.version).toBe(1);
    expect(message.nudges[0]).toMatchObject({
      id: `${DAY}:window:e0`,
      at: at("2026-12-14T12:40"),
      title: "Time for lunch",
      actions: ["log", "snooze"],
    });
    expect(message.nudges[1]!.at).toBe(at("2026-12-14T13:40"));
    expect(message.tomorrowMorning).toMatchObject({
      id: "2026-12-15:morning",
      at: at("2026-12-15T09:30"),
    });
  });

  it("drops nudges already past, so a resent list never rings them again", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"]),
      TZ,
      CUTOFF,
      at("2026-12-14T13:00"),
    );
    expect(message.nudges[0]!.at).toBe(at("2026-12-14T13:40"));
  });

  it("is empty once the day is closed, keeping only tomorrow's morning nudge", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"], "2026-12-14T22:00"),
      TZ,
      CUTOFF,
      at("2026-12-14T22:05"),
    );
    expect(message.nudges).toEqual([]);
    expect(message.tomorrowMorning.at).toBe(at("2026-12-15T09:30"));
  });

  it("gives Today the same next nudge the Android app will ring", () => {
    const view = dayView(["2026-12-14T09:40"]);
    const now = at("2026-12-14T10:00");
    expect(nextNudgeAt(view, TZ, CUTOFF, now)).toBe(
      nudgeMessage(view, TZ, CUTOFF, now).nudges[0]!.at,
    );
    expect(nextNudgeAt(view, TZ, CUTOFF, now)).toBe(
      at("2026-12-14T09:40") + 3 * HOUR_MS,
    );
  });
});

describe("the channel to the Android app", () => {
  const message = nudgeMessage(
    dayView(["2026-12-14T09:40"]),
    TZ,
    CUTOFF,
    at("2026-12-14T10:00"),
  );
  const fakePort = () => {
    const posted: unknown[] = [];
    return { posted, postMessage: (m: unknown) => posted.push(m) };
  };

  it("sends nothing anywhere until the app offers a port", () => {
    const channel = new NudgeChannel();
    expect(() => channel.send(message)).not.toThrow();
  });

  it("sends the last list, as JSON text, as soon as the app's port arrives, then every new one", () => {
    const channel = new NudgeChannel();
    channel.send(message);
    const port = fakePort();
    expect(channel.offer({ origin: ANDROID_APP_ORIGIN, ports: [port] })).toBe(true);
    expect(port.posted).toEqual([
      JSON.stringify({ type: "ankr.ack" }),
      JSON.stringify(message),
    ]);
    channel.send(message);
    expect(port.posted).toHaveLength(3);
  });

  it("also takes the port when the app posts as the site itself (use_as_origin)", () => {
    const channel = new NudgeChannel("https://ankr.didi.build");
    channel.send(message);
    const port = fakePort();
    expect(channel.offer({ origin: "https://ankr.didi.build", ports: [port] })).toBe(
      true,
    );
    expect(port.posted).toEqual([
      JSON.stringify({ type: "ankr.ack" }),
      JSON.stringify(message),
    ]);
    expect(channel.status).toMatch(
      /^port from https:\/\/ankr\.didi\.build, list of \d+ sent$/,
    );
  });

  it("tells the app its origin, and nothing more, when its hello comes from an unknown origin", () => {
    const channel = new NudgeChannel("https://ankr.didi.build");
    channel.send(message);
    const port = fakePort();
    const hello = JSON.stringify({ type: "ankr.hello", version: 1 });
    expect(
      channel.offer({ origin: "https://other.example", data: hello, ports: [port] }),
    ).toBe(false);
    expect(port.posted).toEqual([
      JSON.stringify({ type: "ankr.refused", origin: "https://other.example" }),
    ]);
  });

  it("ignores a port from any other origin, or a message without one", () => {
    const channel = new NudgeChannel();
    channel.send(message);
    const port = fakePort();
    expect(channel.offer({ origin: "https://example.com", ports: [port] })).toBe(false);
    expect(channel.offer({ origin: ANDROID_APP_ORIGIN, ports: [] })).toBe(false);
    channel.send(message);
    expect(port.posted).toEqual([]);
  });
});

describe("the Going to bed link", () => {
  it("reads the day from /?bed=<day>", () => {
    expect(bedDayFrom("?bed=2026-12-14")).toBe("2026-12-14");
  });

  it("ignores no day, a malformed day or an impossible date", () => {
    expect(bedDayFrom("")).toBeNull();
    expect(bedDayFrom("?bed=tonight")).toBeNull();
    expect(bedDayFrom("?bed=2026-02-30")).toBeNull();
  });
});
