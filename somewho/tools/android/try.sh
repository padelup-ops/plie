#!/bin/bash
# Installs the APK on the running emulator and walks through the app with Maestro, while a scripted
# person (stranger.mjs) waits on the same server to be proposed. Screenshots and logs go to ./try.
set -u
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
OUT="$ROOT/try"
mkdir -p "$OUT"
APK=$(ls "$ROOT"/somewho/app/android/app/build/outputs/apk/release/*.apk | head -1)
adb install -r "$APK" > "$OUT/install.txt" 2>&1
# A slow CI emulator sometimes shows "Pixel Launcher isn't responding" over the app: that system
# dialog is the emulator's, not the app's, and it hides the screen from Maestro. Keep it away.
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure anr_show_background 0
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS > /dev/null 2>&1
adb logcat -c
node "$ROOT/somewho/tools/android/stranger.mjs" > "$OUT/stranger.txt" 2>&1 &
STRANGER=$!
cd "$OUT"
maestro test --debug-output "$OUT/debug" --flatten-debug-output "$ROOT/somewho/tools/android/flow.yaml" > "$OUT/maestro.txt" 2>&1
STATUS=$?
adb exec-out screencap -p > "$OUT/9-last-screen.png"
echo "pid of the app at the end: $(adb shell pidof com.padelup.somewho)" > "$OUT/state.txt"
adb logcat -d -b crash > "$OUT/crash.txt" 2>&1
adb logcat -d -t 8000 | grep -E "ReactNativeJS|AndroidRuntime|FATAL|somewho|ReactNative|SoLoader| E " | tail -400 > "$OUT/logcat.txt"
rm -f "$OUT"/debug/*.log.gz 2>/dev/null
kill $STRANGER 2>/dev/null
echo "maestro exit $STATUS" >> "$OUT/maestro.txt"
exit $STATUS
