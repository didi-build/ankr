# 0028. The app rings by My rhythm: large banner, anchor screen, pinned notification

- **Status:** proposed
- **Date:** 2026-12-17
- **Related:** [0026](./0026-nudges-ring-like-alarms.md) (alarms), [0027](./0027-nudge-settings-and-account-sheet.md) (the settings and the permission links)

## Context

Didi locked the alert designs on 2026-12-17 (spec sections 3 to 5, board P_Nudge): a large banner while the phone is in use, a reworked anchor screen when it's locked, and a pinned notification. ADR 0027 puts the settings in the nudge list (`alerts`) and lets My rhythm open `ankr://permission/...` and `ankr://test-nudge`. The app (version 19) now has to ring by those settings.

## Decision

1. **Routing** (`NudgeAlarms.ring`, `Alerts`):
   - Alarms on: an alarm notification (alarm volume, repeating for a minute). Phone in use and **Display over other apps** allowed: the large banner (`BannerOverlay`, a window over other apps) instead of the pop-up. Locked: the anchor screen through the full-screen intent (`AlarmActivity`).
   - Alarms off, Notifications on: a plain notification, a pop-up when asked; a pop-up without the bar goes away after 8 seconds.
   - Keep it pinned: an ongoing notification ("Ankr · pinned", "3h 12m since breakfast", refreshed at each fetch) from the ring until a log or a snooze; after a snooze it says "Snoozed · back at 13:22". A tap opens Log food. Opening Ankr keeps it.
   - Nudges off: nothing rings, and the morning nudge the server still sends is skipped.
   - The snooze length is My rhythm's.
2. **Channels per setting.** Android fixes a channel's sound, vibration and pop-up once made, so each combination gets its own channel, made when first used: `alarm-[s][v][-banner]` and `note-[p][s][v]`, plus `nudges-quiet` for a nudge after ringing and the pinned one. The banner's channel doesn't pop up, so Android's pop-up never covers the banner. `nudges-v3` is deleted.
3. **The banner** blocks the app under it until Didi acts (drag down to log, swipe up or sideways to snooze); a tap does nothing. It has no dismiss. A new list, a snooze, a log or Ankr opening takes it away. The anchor's knots come from a new `logs` field in the list (today's log times).
4. **Permissions.** `PermissionActivity` answers `ankr://permission/notifications` (Android's pop-up, or Ankr's notification settings when Android won't ask again), `ankr://permission/alarms` (Display over other apps, then Full screen notifications, skipping those already on) and `ankr://test-nudge`, then reopens `/settings` with `perms`. Every page the app opens carries `perms`. `ankr://alarm-settings` is gone (My rhythm replaced its row).

## Reasons

- A window over other apps is the only way to draw the designed banner (rope, water and anchor) while another app is in use; a notification can't hold custom drawing that moves.
- Channels per combination keep each switch honest without the app playing sounds itself.

## Consequences

- **Start quiet then louder** (app v20): the app plays the alarm itself (`AlarmSound`: alarm volume, looping, from 10% to full over 30 s) on a channel without sound (`…-ramp`). Only while the banner or the anchor screen shows, which keeps the app running; otherwise the channel rings at full volume. Any answer, Ankr opening, a swipe or the one-minute limit stops it.
- Android's notification settings for Ankr list a channel for each combination Didi has used.
- On Android 14+, the pinned notification can be swiped away once the phone is unlocked (Android's rule); it stays on the lock screen and against Clear all.
