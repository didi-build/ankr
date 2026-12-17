# 0026. Nudges ring like alarms, with the anchor-drop screen

- **Status:** proposed
- **Date:** 2026-12-17
- **Related:** [0022](./0022-nudges-ring-on-the-phone.md) (nudges ring on the phone), [0025](./0025-nudge-list-from-the-server.md) (the list from the server), [0021](./0021-android-app-as-trusted-web-activity.md) (the Android app)

## Context

From version 4 the Android app showed each nudge as a high-importance notification that buzzed once, full screen only on a locked phone, with a plain screen of title, words and buttons. Didi locked a new full-screen design on 2026-12-17 (canvas rows "R5Rope" and "R6Bubbles"): an anchor hanging on a rope over Sea glass water, dropped to log food. Didi also asked for it to behave like an alarm: sound and vibration, counted as an alarm by the phone, and ringing even while the phone is in use.

## Decision

1. **The list says what each nudge counts from.** Each nudge in `GET /api/nudges` gains `since: { at, name }`: the last log's time and its name (Breakfast, Lunch, ...), or `null` for the morning nudge. The list stays `version: 1`: older apps ignore the field, and the app treats a missing one as `null`.
2. **The full-screen screen** (`AlarmActivity`, `AnchorDrop`): Ankr and the time, the title, the live gap ("3h 12m since breakfast") and its rail on white; water, rope and anchor below.
   - Dragging the anchor down drops it: the water rises with it. Past 30% of the way (or a flick) it sinks, the water fills the screen, ring bubbles rise, then Ankr unlocks and opens Log food. Less, and it floats back.
   - In 30 min (or Going to bed late in the evening) and Not now sit on the water. Not now and Back stop the ringing and leave the nudge as a quiet notification.
   - Android's "Remove animations" turns off the drift, bob and bubbles. TalkBack reads the anchor as a button, "Drop anchor to log food".
   - The morning nudge has no gap, so it shows its words instead.
3. **It rings like an alarm.**
   - A new channel, `nudges-v3`, plays the phone's alarm sound on the alarm volume, with a vibration pattern. The notification is insistent: sound and vibration repeat until the nudge is handled, or for 1 minute. Then it moves to the low-importance `nudges-quiet` channel and stays until Didi logs or swipes it.
   - Each nudge is set with `AlarmManager.setAlarmClock`, so the status bar shows the alarm icon and the next nudge's time, and Doze lets it ring on time. The Clock app doesn't list it.
   - Do Not Disturb follows the phone's own rule for alarms.
4. **While the phone is in use**, Android shows a full-screen intent as a banner. With Android's "Display over other apps" on for Ankr (`SYSTEM_ALERT_WINDOW`), the app opens the full-screen screen itself. Settings shows "Alarm while using the phone" inside the newest app, which opens that switch (`ankr://alarm-settings`, `OverlaySettingsActivity`). The switch is off until Didi turns it on.

## Consequences

- A nudge is louder than before. One minute of ringing is a first guess; it is `NudgeAlarms.RING_MS`.
- The status bar's alarm icon shows whenever a nudge is armed, which is most of the day.
- "Display over other apps" is a broad permission. Ankr only uses it to open its own nudge screen.
- `ankr://alarm-settings` can be opened by any page or app. It only opens Android's settings page and changes nothing.
