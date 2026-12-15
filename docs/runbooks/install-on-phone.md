# Install Ankr on the phone

**Purpose:** Put Ankr on an Android phone's home screen as its own app, and check the Log food shortcut. This is the manual "install, shortcut" check on staging ([architecture overview](../architecture/overview.md#testing)).

## What makes it installable

| File                          | Does                                                                                                                                  |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `public/manifest.webmanifest` | Name, standalone display (no browser bar), opens on Today (`/`), and one shortcut, **Log food**, that opens Add (`/add`)              |
| `public/icons/`               | The app icon (192 and 512 px, safe for Android's round mask), the iPhone icon (180 px) and the shortcut icon (96 px)                  |
| `index.html`                  | Links the manifest and icons                                                                                                          |
| `scripts/make-app-icons.ts`   | Draws the icons from Rhythm's accent and Hanken Grotesk. Run `node scripts/make-app-icons.ts` only when the icon changes, then commit |

Chrome on Android installs a site with a manifest like this without a service worker (Chrome 108 and later). The service worker and offline queue come in a later pull request ([ADR 0014](../decisions/0014-cache-app-shell-and-hashed-assets.md)).

## Install (Android, Chrome)

1. Open `https://ankr.didi.build` in Chrome and sign in.
2. Tap the three-dot menu, then **Add to home screen** (or **Install app**), then **Install**.
3. Find the orange **Ankr** icon on the home screen or in the app drawer. Opening it shows Today with no browser bar.
4. Long-press the icon. **Log food** opens the camera screen directly. Drag it onto the home screen to keep it one tap away.

Sign-in carries over: the installed app shares Chrome's cookies and passkeys for `ankr.didi.build`.

## When something looks wrong

- **The icon or shortcut is old after a change:** Android refreshes an installed app's manifest on its own, up to a day later. To see it now, uninstall the app (long-press, **Uninstall**) and install again.
- **No Install option:** check the manifest loads at `https://ankr.didi.build/manifest.webmanifest` and Chrome's DevTools **Application > Manifest** shows no errors (connect the phone over USB and use `chrome://inspect`).
- **Shortcut missing:** shortcuts need the app installed through Chrome (not a plain bookmark), and some launchers hide them. Try the default launcher.
