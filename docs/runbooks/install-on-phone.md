# Install Ankr on the phone

**Purpose:** Put Ankr on an Android phone's home screen as its own app, and check the Log food shortcut. This is the manual "install, shortcut" check on staging ([architecture overview](../architecture/overview.md#testing)).

## What makes it installable

| File                          | Does                                                                                                                                  |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `public/manifest.webmanifest` | Name, standalone display (no browser bar), opens on Today (`/`), and one shortcut, **Log food**, that opens Add (`/add`)              |
| `public/icons/`               | The app icon (192 and 512 px, safe for Android's round mask), the iPhone icon (180 px) and the shortcut icon (96 px)                  |
| `index.html`                  | Links the manifest and icons                                                                                                          |
| `scripts/make-app-icons.ts`   | Draws the icons from Rhythm's accent and Hanken Grotesk. Run `node scripts/make-app-icons.ts` only when the icon changes, then commit |

| `src/app/sw.ts`, `src/app/sw-cache.ts` | The service worker, built to `/sw.js` and registered by `src/app/main.tsx`. Chrome shows its install prompt only for a site whose service worker answers fetches. Its caching follows [ADR 0014](../decisions/0014-cache-app-shell-and-hashed-assets.md): pages network first with the last saved page as the fallback, hashed `/assets/*` cache first, icons and manifest revalidated; `/api` and `/gallery` are never touched |

Without a service worker Chrome only offers **Install app** in its menu; with it, Chrome also shows its own install prompt (an **Install** banner or an install icon in the address bar). Chrome decides when to show it, and stops showing it for a while after you dismiss it. The menu item always works. The offline upload queue comes in a later pull request.

## Install (Android, Chrome)

1. Open `https://ankr.didi.build` in Chrome and sign in.
2. Tap **Install** on Chrome's prompt. If it doesn't show, tap the three-dot menu, then **Add to home screen** (or **Install app**), then **Install**.
3. Find the orange **Ankr** icon on the home screen or in the app drawer. Opening it shows Today with no browser bar.
4. Long-press the icon. **Log food** opens the camera screen directly. Drag it onto the home screen to keep it one tap away.

Sign-in carries over: the installed app shares Chrome's cookies and passkeys for `ankr.didi.build`.

## When something looks wrong

- **The icon or shortcut is old after a change:** Android refreshes an installed app's manifest on its own, up to a day later. To see it now, uninstall the app (long-press, **Uninstall**) and install again.
- **No install prompt:** it appears on a visit after the service worker has started, so reload once. Chrome also holds it back for a while after it was dismissed; use the menu instead. On a computer, DevTools **Application > Service workers** should show `/sw.js` running.
- **No Install option:** check the manifest loads at `https://ankr.didi.build/manifest.webmanifest` and Chrome's DevTools **Application > Manifest** shows no errors (connect the phone over USB and use `chrome://inspect`).
- **Shortcut missing:** shortcuts need the app installed through Chrome (not a plain bookmark), and some launchers hide them. Try the default launcher.
