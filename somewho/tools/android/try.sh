#!/bin/bash
# Installs the APK on the running emulator and walks through the app with Maestro, while a scripted
# person (stranger.mjs) waits on the same server to be proposed. Screenshots and logs go to ./try.
set -u
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
OUT="$ROOT/try"
mkdir -p "$OUT"
APK=$(ls "$ROOT"/somewho/app/android/app/build/outputs/apk/release/*.apk | head -1)
adb install -r "$APK" > "$OUT/install.txt" 2>&1
adb logcat -c
node "$ROOT/somewho/tools/android/stranger.mjs" > "$OUT/stranger.txt" 2>&1 &
STRANGER=$!
cd "$OUT"
maestro test "$ROOT/somewho/tools/android/flow.yaml" > "$OUT/maestro.txt" 2>&1
STATUS=$?
adb exec-out screencap -p > "$OUT/9-last-screen.png"
adb logcat -d -t 4000 | grep -E "ReactNativeJS|AndroidRuntime|FATAL|com.padelup.somewho" | tail -300 > "$OUT/logcat.txt"
kill $STRANGER 2>/dev/null
echo "maestro exit $STATUS" >> "$OUT/maestro.txt"
exit $STATUS
