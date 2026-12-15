# Clickable prototype

The prototype is the real app (`src/app/`) running on fake, in-memory data, so it always matches
`main` (or the branch it is built from). It is used for design reviews before a feature merges.

## How it works

- `demo/main.tsx` mounts the real `App` inside a `MemoryRouter`. `?start=add` opens Log food.
- `demo/fake-server.ts` runs the real Worker API (`createApi`) in the browser on the memory
  adapters (`src/adapters/memory`). It answers every `/api/` fetch, says the user is signed in,
  seeds a week of sample entries with drawn photos, and serves photos as `blob:` URLs.
- No service worker, no sign-in, no network, no personal data. Everything resets on reload.
- `demo/index.html` shows the app full-screen on a phone and inside a phone frame on a desktop.

## Build

```sh
npm run build:prototype   # writes dist/demo (relative paths, so it works from any folder)
```

## Publishing

The repo does not publish the prototype. For a feature under review, Claude builds it from that
feature's branch and publishes `dist/demo` as a private claude.ai artifact, then shares the link
in the review thread.

## Not covered

Push notifications, the camera on desktop browsers, offline sync, and anything that needs the
real Worker (sessions, R2, D1) behave as the fake server answers, not as staging does.
