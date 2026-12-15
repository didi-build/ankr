# Clickable prototype

The prototype is the real app (`src/app/`) running on fake, in-memory data, so it always matches
`main` (or the branch it is built from). It is used for design reviews before a feature merges.

## How it works

- `demo/main.tsx` mounts the real `App` inside a `MemoryRouter`. `?start=add` opens Log food.
- `demo/fake-server.ts` runs the real Worker API (`createApi`) in the browser on the memory
  adapters (`src/adapters/memory`). It answers every `/api/` fetch, says the user is signed in,
  seeds a week of sample entries with drawn photos, and serves photos as `blob:` URLs.
- No service worker, no sign-in, no network, no personal data. Everything resets on reload.
- `demo/index.html` shows the app full-screen on a phone and inside a phone frame on a desktop,
  with a short "Setting up a sample week…" line until the app draws.
- The build inlines the script, styles and fonts into `index.html` (`vite.demo.config.ts`), so the
  artifact page opens with one request. Sample photos are drawn once per look (six) and reused.

## Build

```sh
npm run build:prototype   # writes dist/demo/index.html, one self-contained file
```

## Publishing

The repo does not publish the prototype. For a feature under review, Claude builds it from that
feature's branch and publishes `dist/demo` as a private claude.ai artifact, then shares the link
in the review thread.

## Not covered

Push notifications, the camera on desktop browsers, offline sync, and anything that needs the
real Worker (sessions, R2, D1) behave as the fake server answers, not as staging does.
