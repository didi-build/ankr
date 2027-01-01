# 0055. A ringing alarm's screen comes back after another app's alarm

- **Status:** proposed
- **Date:** 2027-01-01
- **Related:** [0028](./0028-android-alerts-banner-pinned-and-channels.md) (food alarms), [0031](./0031-wake-alarm-and-time-commitments.md) (wake and commitment alarms)

## Context

Didi's phone alarm and Ankr's went off together, and the phone's own was on top. After dismissing it, Ankr could still be heard but had nothing on screen (2027-01-01). Ankr showed its screen once, when it started to ring, and nothing checked that it stayed up. The wake, commitment and food alarms all worked that way.

## Decision

1. **While Ankr rings, it listens for another app's alarm** (`ScreenKeeper`, once a second). Android lists the sounds playing and their kind, not whose they are, so more alarm sounds than Ankr's own means another alarm.
2. **Once that alarm has been quiet for two checks, Ankr's screen is shown again**, if it isn't up: the full screen on a locked phone, and in use whatever that alarm shows then (the banner, or the wake screen).
3. **It never covers the other alarm while it sounds, or a call.**
4. **It comes back once for each time the other alarm sounds.** Leaving the screen with Home, with no other alarm, still leaves it.

## Reasons

- Showing the screen again on a timer would fight the other alarm for the screen, and make it hard to dismiss.

## Consequences

- An alarm that only vibrates can't be noticed. Ankr's ringing notification still opens the screen.
- A food alarm with "Start quiet, then louder" off is played by Android, not by Ankr, so its screen isn't brought back. It rings for a minute.
- Android 7 doesn't list what plays, so nothing changes there.
- The Developer log says when another alarm is heard and whether the screen came back.
