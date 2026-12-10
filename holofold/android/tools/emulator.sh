#!/usr/bin/env bash
# Lance l'APK sur l'émulateur « 6,7 pouces à pli horizontal » (un pliable à clapet), pose la charnière à plusieurs
# angles et capture l'écran à chaque fois. Ce sont des angles imposés à l'émulateur, pas mesurés sur un vrai téléphone.
# Sortie : le dossier $OUT (captures, journal de l'app, état du pli vu par le système).
set -u
export PATH="${ANDROID_HOME:-/usr/local/lib/android/sdk}/platform-tools:$PATH"
command -v adb > /dev/null || { echo "adb introuvable"; exit 1; }
OUT=${OUT:-shots}
APK=${APK:-app/build/outputs/apk/debug/app-debug.apk}
mkdir -p "$OUT"

adb wait-for-device
for i in $(seq 1 120); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 2
done
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell input keyevent 82 || true
# Le bandeau « Affichage en plein écran » du système couvrirait les captures.
adb shell settings put secure immersive_mode_confirmations confirmed || true
# L'émulateur, lent en rendu logiciel, fait « ne pas répondre » son propre lanceur : la boîte couvrirait les captures.
adb shell settings put global hide_error_dialogs 1 || true

adb install -r "$APK"
adb shell pm grant com.padelup.foldholo android.permission.CAMERA || true
adb logcat -c

shoot() { # nom
  sleep 4
  adb exec-out screencap -p > "$OUT/$1.png"
  adb shell dumpsys device_state > "$OUT/$1-device_state.txt" 2>&1 || true
}

hinge() { # degrés
  adb emu sensor set hinge-angle0 "$1" || true
}

# Pliable livre : d'abord en mode livre (pli vertical, portrait), où l'app doit dire de tourner le téléphone ;
# puis tourné à l'horizontale (pli horizontal), où le coin doit s'afficher. La rotation est imposée à l'émulateur.
if [ "${BOOK:-0}" = 1 ]; then
  hinge 100
  adb shell settings put system accelerometer_rotation 0
  adb shell settings put system user_rotation 0
  adb shell am start -W -n com.padelup.foldholo/.MainActivity
  shoot livre-portrait-100
  adb shell am force-stop com.padelup.foldholo
  adb shell settings put system user_rotation 1
  adb shell wm user-rotation lock 1 || true
  sleep 3
  adb shell wm user-rotation > "$OUT/rotation.txt" 2>&1 || true
  adb shell dumpsys window displays | grep -iE "rotation|cur=|app=" | head -20 >> "$OUT/rotation.txt" 2>&1 || true
  adb shell wm size >> "$OUT/rotation.txt" 2>&1 || true
fi

hinge 180
adb shell am start -W -n com.padelup.foldholo/.MainActivity
shoot ouvert-180
for a in 120 100 90 75; do
  hinge "$a"
  shoot "flex-$a"
done
hinge 180
shoot rouvert-180

# L'objet appelé : les faisceaux, puis l'objet entier. Ce sont des arguments de lancement, pas des mesures.
hinge 100
adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --es exhibit earth --ez summon true --ez festive false
shoot terre-appelee-100
adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --es exhibit planet --ez summon true --ez festive false
sleep 2
shoot saturne-appelee-100
adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --ez festive true --ez summon true
sleep 4
shoot sapin-voeux-100
for d in trex diplodocus; do
  adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --es exhibit $d --ez summon true --ez festive false
  sleep 3
  shoot "$d-appele-100"
done
adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --es exhibit jupiter --ez summon true --ez festive false
sleep 1.4
adb exec-out screencap -p > "$OUT/jupiter-pendant-apparition.png"

# Images de la fiche Google Play : sans le texte de diagnostic, en anglais puis en français.
mkdir -p "$OUT/fiche"
for lang in en-US fr-FR; do
  adb shell cmd locale set-app-locales com.padelup.foldholo --locales "$lang" || true
  for d in earth planet trex jupiter diplodocus mars; do
    adb shell am start -W -S -n com.padelup.foldholo/.MainActivity --es exhibit $d --ez summon true --ez festive false --ez clean true
    sleep 4
    adb exec-out screencap -p > "$OUT/fiche/$lang-$d.png"
  done
done
adb shell cmd locale set-app-locales com.padelup.foldholo --locales "" || true

adb logcat -d -s FoldHolo:V AndroidRuntime:E > "$OUT/journal.txt" || true
adb shell dumpsys gfxinfo com.padelup.foldholo > "$OUT/gfxinfo.txt" 2>&1 || true
ls -la "$OUT"
# Une capture qui n'est pas une image PNG est un échec, pas un résultat.
for f in "$OUT"/*.png "$OUT"/fiche/*.png; do
  head -c 8 "$f" | grep -q PNG || { echo "Capture ratée : $f"; exit 1; }
done
