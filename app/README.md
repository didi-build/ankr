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
