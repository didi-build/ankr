# 0027. Nudge settings live on the server; My rhythm and the Account sheet

- **Status:** proposed
- **Date:** 2026-12-17
- **Related:** [0022](./0022-nudges-ring-on-the-phone.md), [0025](./0025-nudge-list-from-the-server.md) (the app fetches its list), [0026](./0026-nudges-ring-like-alarms.md) (alarms), [0020](./0020-export-delete-and-session-purge.md) (Your data), [0012](./0012-google-once-then-passkeys.md) (sign-in)

## Context

Didi locked a Settings redesign on 2026-12-17 (canvas boards C3_Rhythm, C3_Account and C2_Delete; spec in the project's `settings-design/settings-and-alerts-spec.md`). My rhythm gains working nudge settings: a Nudges switch with its timings, a Notifications channel (notification bar, Keep it pinned, pop-up, sound, vibrate) and an Alarms channel (sound, vibrate, start quiet then louder). Account moves behind a person button showing the Google profile photo, with Your data, a Developer section, Sign out, and a staged Delete account.

The Android app rings the nudges, so it must read these settings, and the page must know which Android permissions the app has. The page and the app can't talk directly: the TWA postMessage channel failed (ADR 0025).

## Decision

1. **The settings are saved on the server**, in a new table `alert_settings` (one JSON `prefs` row per user who changed them; no row means the defaults). `PUT /api/alerts` replaces them; `GET /api/settings` answers them as `alerts`. The rules (`src/core/alerts.ts`) are pure and shared by the page and the server.
   - The defaults are the behaviour before this decision: nudges on, notifications on (bar and pop-up, not pinned), alarms on, 3 h, 4 h, 12:00 am, 30 min.
   - Nudges off forces both channels off but keeps their own values, so Nudges on restores them. Turning a channel on turns Nudges on. Notifications is "bar or pop-up", never stored.
2. **The server applies the timings** when it plans nudges (`src/core/nudges.ts`, `timing`): the nudge after `nudgeAfterMinutes`, the soft reminder after `softReminderMinutes`, long-gap nudges hourly from an hour after that, none from `stopAtMinutes` (0 is the midnight end of the day). The steppers move by an hour: the nudge from 2 h, the soft reminder after it and by 6 h.
3. **The app reads them from its nudge list.** `GET /api/nudges` gains `alerts` (the stored values, with `notifications.on` spelled out); with `nudgesOn` false its `nudges` list is empty and the app rings nothing. The app applies sound, vibration, pinned, pop-up and alarm choices, and the snooze length. A missing `alerts` (an older server) means today's behaviour.
4. **Permissions come from the app's launch address.** From app version 19 the app opens `/?android=19&perms=<list>` (granted ones from `notifications`, `overlay`, `fullscreen`, `exact`) and, after a permission flow, `/settings?android=19&perms=<list>`. The page keeps the list in sessionStorage, like the version (`src/app/android-app.ts`).
   - To ask, the page opens `ankr://permission/notifications` (Android's pop-up) or `ankr://permission/alarms` (Display over other apps, then Full screen notifications). Turning a channel on without its permission asks first; the switch turns on only if the returning list has it.
   - With a switch on and its permission missing, the page keeps the switch on and shows a grey "Grant permission" line with the same link.
   - Without a list (plain Chrome, a computer, an older app), the switches just save: the app applies them when installed.
5. **The Account sheet** opens from a person button on My rhythm that shows the Google profile photo, or the name's first letter.
   - Google sign-in asks for the `profile` scope too, and keeps the account's `name` and `picture` address (new `users` columns). `GET /api/account` answers `{ email, name, pictureUrl }`. Both stay null until the next Google sign-in; the photo loads from Google's servers. Google leaves `picture` out of the ID token for some Google Workspace accounts, so when `name` or `picture` is missing the Worker asks Google's userinfo endpoint once with the same exchange's access token (gaps only, same `sub` only, a failure never blocks sign-in), then drops the token.
   - Sections: Your data (Export, Privacy); Developer (Android app version or Get/update the app; Test nudge `ankr://test-nudge` and Developer log `ankr://dev-log`, inside the app only); Sign out (one tap); Delete account in muted red (#a33b30, the one exception to the one-accent rule): tap "Are you sure?", tap "Are you really sure?", tap "Hold for 5 seconds to delete", then hold while it fills. Letting go early empties it; Keep my account resets it.

## Reasons

- The server already builds the list the app rings (ADR 0025), so putting the settings next to it keeps the app a ringer: no second copy of the rules on the phone.
- A JSON row with field-by-field defaults lets a later setting ship without a migration or a version bump.
- The launch address is the one page-to-app path that has worked on Didi's phone (ADR 0021, 0025).

## Consequences

- Today's countdown and window, the saved screen after a log and Days' rhythm note use the same timings (`useNudgeTiming`), from the shared settings answer; the defaults until it arrives.
- A settings change reaches the phone's alarms at its next fetch: when Ankr opens, within 15 minutes, or just before a nudge rings.
- Sound pickers (Soft chime, Ship's bell) show their value only; choosing a sound is later work. Stop nudges at and Snooze for show their value; the server already honours other values.
- The data map gains `alert_settings` and `users.name`, `users.picture_url`; the privacy section says so. Export includes them; Delete account removes them.

## Amendment (2026-12-18): no Google photo

Didi asked not to keep the Google photo: a stored address goes stale when the Google photo changes, and the Android app can't fetch it on its own without asking Google for one more permission at sign-in. Migration 0003 drops `users.picture_url`; the Worker no longer reads `picture` and asks userinfo only for a missing name; `GET /api/account` answers `{ email, name }`. The Flutter app shows a drawn face on the Account button and sheet instead; the web Account sheet shows the first letter.
