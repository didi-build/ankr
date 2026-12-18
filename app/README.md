# Ankr for Android (Flutter)

The Flutter port of Ankr ([ADR 0029](../docs/decisions/0029-port-the-android-app-to-flutter.md)). Android only for now. Until switch-over it builds as **Ankr next** (`build.didi.ankr.next`), which installs beside the current app.

| Command                                           | What it does                                                  |
| ------------------------------------------------- | ------------------------------------------------------------- |
| `flutter pub get`                                 | Fetch packages                                                |
| `flutter analyze`                                 | Lints and type checks                                         |
| `dart format lib test`                            | Format                                                        |
| `flutter test`                                    | Unit and widget tests (run from `app/`; some read repo files) |
| `flutter build apk --release`                     | Test APK (needs the Android SDK; CI builds it, `flutter.yml`) |
| `flutter build apk --release -Pankr.release=true` | The switch-over build, `build.didi.ankr` (phase 6 only)       |

- `lib/theme/rhythm.dart` holds the Rhythm tokens; `test/rhythm_test.dart` keeps them equal to `components/rhythm-base/rhythm.css`.
- Fonts: Hanken Grotesk static instances (500 to 800) in `assets/fonts/`, SIL Open Font License (`assets/fonts/OFL.txt`).
- The Flutter version CI uses is `FLUTTER_VERSION` in `.github/workflows/flutter.yml`.
- Icons: `lib/theme/rhythm_icons.g.dart` is generated from `components/rhythm-base/icons.tsx` by `node scripts/flutter-icons.ts`; never edit it by hand.
- Sign-in (`lib/auth/`): Google the first time, then a passkey, through Android's Credential Manager (`android/app/src/main/kotlin/build/didi/ankr/CredentialsChannel.kt`) and the Worker's `/api/auth/app/*` routes. The session token sits in Android's encrypted storage. `--dart-define=ANKR_BASE_URL=...` points a build at another server.
- Google sign-in on a real phone needs an Android OAuth client in Google Cloud for the package and signing key's SHA-1 (one for `build.didi.ankr.next`, one for `build.didi.ankr`). The app still asks for the web client's ID token.
- Data (`lib/data/`): `AnkrApi` (bearer token; a 401 sends the app back to sign-in), `DataCache` (the web's stale-while-revalidate cache, ADR 0023, plus a copy of every answer in SQLite so the app opens on the last known data), `queries.dart` (shared cache keys). The database (`database.dart`) upgrades step by step from any old version; tests run the same SQL through `sqflite_common_ffi`.
- Outbox (`lib/data/outbox.dart`, ADR 0010): a log is written to SQLite first and sent in order (entry, then photos) when there is signal; it leaves only when the server confirms. Retries after 5 s, 15 s, 1 min, then every 5 min while the app is open, and again on every return to the app and after signing in. A request the server refuses for good (a 400 or 404) is kept as "stuck", not deleted.
- Frame (`lib/shell/`): `AppShell` holds the pages, the nav (`nav_bar.dart`, the pill glide in `glide.dart`), the page transitions and the Today / Days swipe; `routes.dart` has the pure rules. Pages reach it with `ShellScope.of(context)` (`go`, `setOverlay`). Today and Days stay alive once shown; Add and Settings only while in view. The Android back gesture goes to Today, and from Settings to the tab it came from.
- Splash (`lib/splash/`, ADR 0024): Android draws a plain Sea glass window at launch (no centred icon, Android 12+ too, `values-v31/styles.xml`); Flutter then drops the anchor and fills with the tide while sign-in is checked, and the water drains away once the first screen is ready. It gives up after 8 s; under reduced motion it just fades.
- Today (`lib/screens/today/`): `TodayPage` reads the day a log right now counts for (phone time zone from `DeviceChannel.kt`, cutoff and nudge timings from settings) through the cache and redraws each minute; the words come from `lib/view/today.dart`, the twin of `src/app/view/today.ts`. Going to bed goes through the outbox, so the day closes on screen at once, with or without signal. `QueryBuilder` (`lib/data/load.dart`) is the twin of the web's `useLoad`.
- Photos (`lib/data/photo_store.dart`, `lib/ui/photo.dart`): fetched once with the session token, kept in memory and as files on the phone (forgotten on sign-out), and prefetched with the day, so cards and the entry pager draw them without waiting. `PhotoStack` and the plate placeholders match `components/photo-stack`; the entry pager (`lib/ui/entry_pager.dart`) grows out of the tapped card and closes by sliding down, a drag down or the back gesture.
