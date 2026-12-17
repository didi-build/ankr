#!/usr/bin/env bash
# Drives the Android smoke test (.github/workflows/android-smoke.yml) on a booted emulator:
# installs the APK, rings a nudge through the real receiver (screen off: the anchor screen; on:
# the large banner, swiped and pulled), pulls the anchor screen, rings the Test nudge link, opens
# the developer log, and saves screenshots and logcat. Fails if the
# app crashed (a FATAL EXCEPTION in build.didi.ankr).
set -uo pipefail
apk="$1"
out="$2"
adb="${ANDROID_HOME}/platform-tools/adb"
pkg=build.didi.ankr
mkdir -p "$out"

shot() { "$adb" exec-out screencap -p > "$out/$1.png"; }
now_ms() { echo $(( $("$adb" shell date +%s | tr -d '\r') * 1000 )); }

"$adb" root > /dev/null; sleep 3; "$adb" wait-for-device
"$adb" install -r -g "$apk"
"$adb" shell pm grant "$pkg" android.permission.POST_NOTIFICATIONS || true
"$adb" shell appops set "$pkg" USE_FULL_SCREEN_INTENT allow || true
"$adb" logcat -c

now=$(now_ms)
since=$(( now - (3 * 60 + 12) * 60 * 1000 ))
nudge() {
  printf '{"id":"2026-12-17:%s","at":%s,"title":"Time for lunch","body":"It has been about 3 hours since breakfast.","actions":["log","snooze"],"since":{"at":%s,"name":"Breakfast"}}' "$1" "$now" "$since"
}

echo "== 1. Alarm screen opened directly"
"$adb" shell am start -W -n "$pkg/.AlarmActivity" --es build.didi.ankr.NUDGE "'$(nudge direct)'"
sleep 4; shot 1-alarm-direct
"$adb" shell input keyevent KEYCODE_BACK; sleep 2

echo "== 2. Nudge rung through the receiver, screen off"
"$adb" shell input keyevent KEYCODE_SLEEP; sleep 2
"$adb" shell am broadcast -n "$pkg/.NudgeReceiver" -a build.didi.ankr.RING --es build.didi.ankr.NUDGE "'$(nudge test-locked:test)'"
sleep 8; "$adb" shell input keyevent KEYCODE_WAKEUP; sleep 3; shot 2-rung-locked
"$adb" shell dumpsys activity activities | grep -E "topResumedActivity|ResumedActivity" | head -3

echo "== 3. Nudge rung through the receiver, screen on and unlocked: the large banner"
"$adb" shell appops set "$pkg" SYSTEM_ALERT_WINDOW allow || true
"$adb" shell wm dismiss-keyguard; "$adb" shell input keyevent KEYCODE_HOME; sleep 2
"$adb" shell am broadcast -n "$pkg/.NudgeReceiver" -a build.didi.ankr.RING --es build.didi.ankr.NUDGE "'$(nudge test-open:test)'"
sleep 4; shot 3-banner
echo "== 3b. Banner swiped up: snoozed"
"$adb" shell input swipe 540 500 540 100 250; sleep 2; shot 3b-banner-snoozed
echo "== 3c. Banner pulled down: Log food"
"$adb" shell am broadcast -n "$pkg/.NudgeReceiver" -a build.didi.ankr.RING --es build.didi.ankr.NUDGE "'$(nudge test-pull:test)'"
sleep 4
"$adb" shell input swipe 540 450 540 1100 600; sleep 1; shot 3c-banner-pulled
sleep 4; "$adb" shell input keyevent KEYCODE_HOME; sleep 1

echo "== 3d. Anchor screen pulled down from the water beside the buttons"
"$adb" shell am start -W -n "$pkg/.AlarmActivity" --es build.didi.ankr.NUDGE "'$(nudge pull)'"
sleep 3; "$adb" shell input swipe 120 1500 120 2000 600; sleep 1; shot 3d-anchor-pulled
sleep 4; "$adb" shell input keyevent KEYCODE_HOME; sleep 1

echo "== 3e. Test nudge link (My rhythm)"
"$adb" shell am start -W -a android.intent.action.VIEW -d "ankr://test-nudge" "$pkg"
sleep 14; shot 3e-test-nudge
"$adb" shell input swipe 540 500 100 500 250; sleep 1

echo "== 4. Developer log"
"$adb" shell am start -W -a android.intent.action.VIEW -d "ankr://dev-log" "$pkg"
sleep 3; shot 4-dev-log

"$adb" logcat -d > "$out/logcat.txt"
"$adb" logcat -d -b crash > "$out/crash.txt" || true
if grep -q "FATAL EXCEPTION" "$out/crash.txt" "$out/logcat.txt"; then
  echo "::error::The app crashed"
  grep -A40 "FATAL EXCEPTION" "$out/crash.txt" "$out/logcat.txt" | head -120
  exit 1
fi
echo "No crash."
