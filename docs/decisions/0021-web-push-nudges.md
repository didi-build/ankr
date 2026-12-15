# 0021. Send nudges as web push, chosen by a cron job, worded by shared rules

- **Status:** proposed
- **Date:** 2026-12-15
- **Related:** [0011](./0011-day-rules-in-shared-core.md) (day and window rules), [0014](./0014-cache-app-shell-and-hashed-assets.md) (service worker), [0016](./0016-privacy-by-design-pipeda-on-nodrift.md) (privacy)

## Context

Nudges are the "Next: nudges" milestone (DIDI-1325). Didi settled their behaviour on the nudges design canvas (2026-12-15):

- **Morning:** one nudge at 9:30 if nothing is logged yet. This is the only nudge set by the clock.
- **After each log:** a nudge when the next window opens (+3 h). One follow-up at +4 h, but only if nothing has been logged since.
- **Long gap:** from +5 h, a nudge every hour until something is logged. The words get more persuasive each hour.
- **Snooze:** each nudge can be snoozed once, by 30 minutes. A snoozed or dismissed nudge does not stop the next one (+4 h, then the long-gap ones). Swiping a nudge away counts as ignoring it.
- **Buttons:** every nudge has Log food and In 30 min. From 9:30 pm, Going to bed replaces In 30 min. Nudges stop at 12 am, when the day closes automatically.
- **One notification at a time:** each nudge replaces the last one and buzzes once. Logging food clears it.
- **Words:** for example "Time for lunch" / "It's been about 3 hours since breakfast. Eat something to stay on track."

Ankr is a PWA. A web page can't schedule its own notifications reliably, so they must arrive as web push from the server. Only what a PWA can do on Android today is in scope. An alarm-style screen, custom vibration and a widget wait for the Android wrapper.

## Decision

1. **Rules in `src/core/nudges.ts` (pure).** `nudgeAt(day, now, state)` takes the day's entries, the closed day, the snooze and what was last sent. It answers the nudge due now, if any: its kind (morning, window, follow-up, long gap with its hour), title, body and buttons. It also answers when the next one is due. Today uses the same function for "next nudge at 1:30", and the server uses it to decide what to send. The rules are tested as plain functions, like the day rules (ADR 0011).
2. **A cron trigger every 5 minutes** (`triggers.crons` in `wrangler.jsonc`, a `scheduled` handler in the Worker). For each user with a push subscription and nudges on, it runs `nudgeAt`. When a nudge is due that hasn't been sent, it sends a push and records it. A nudge can be up to 5 minutes late. That is fine for "about 3 hours".
3. **Push with no payload.** The Worker signs a VAPID token (ES256, WebCrypto) and posts an empty message to the subscription's endpoint. The service worker wakes, fetches `GET /api/nudges/current` with the session cookie, and shows the answer. It uses `tag: "ankr-nudge"` and `renotify: true`, so a new nudge replaces the old one and buzzes once. With no payload, nothing about meals passes through the push service, and there is no payload encryption to write.
4. **Taps, handled in the service worker:**
   - The notification body opens `/` (Today).
   - Log food opens `/add`.
   - In 30 min calls `POST /api/nudges/snooze`, which is refused if this nudge was already snoozed.
   - Going to bed calls `POST /api/days/{day}/close`.

   Saving an entry closes the open nudge on the phone (`getNotifications({ tag })`). The server needs no change for that, because `nudgeAt` already counts from the new entry.

5. **Storage (new migration):**
   - `push_subscriptions`: user, endpoint, keys, created_at. Removed when the push service answers 404 or 410, at sign-out on that phone, and at Delete account.
   - `nudge_state`: user, day, last nudge sent (kind and time), snoozed until, whether that nudge was already snoozed.
   - Both are added to the data map. Chrome's push service (Google, FCM) carries an empty message and gets nothing else.
6. **Turning on:** the Settings Nudges switch asks for notification permission, subscribes with the public VAPID key from `GET /api/push/key`, and stores the subscription. Then it shows the "Pop on screen" tip. Turning the switch off deletes the subscription.
7. **Secrets:** `VAPID_PRIVATE_KEY` and `VAPID_PUBLIC_KEY` are added to `required-secrets.json` and set through Foreman's form.

## Reasons

- Sharing one rule function keeps Today's "next nudge" and the real push from disagreeing.
- A 5-minute cron is the only scheduler a Worker has without a new binding. A Durable Object alarm per user would be exact to the second, but it adds a binding that Foreman would have to support.
- An empty push avoids writing RFC 8291 payload encryption in the Worker, and keeps meal details away from the push service.

## Consequences

- **Unknown:** whether Foreman's deploy keeps `triggers.crons` from `wrangler.jsonc`. ADR 0020 avoided a cron for this reason. If it doesn't, either Foreman needs that support or nudges need another scheduler.
- A nudge needs the network on the phone twice: once for the push and once for the fetch. Offline, the nudge waits until the phone is back online, which matches the old behaviour of an unreachable push.
- Every nudge looks the same on Android: the system draws it, and only the words change (nudges design board 11).
- The cron runs every 5 minutes all day. With one user, that is well inside the Workers paid plan.
