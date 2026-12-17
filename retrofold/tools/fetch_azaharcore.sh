#!/bin/bash
# Le cœur 3DS de la 3DS Pak : le cœur libretro officiel d'Azahar pour iOS (GPL v3, sans JIT : interpréteur FastInterp),
# pris tel quel dans la version publiée par le projet, vérifié par son empreinte, puis rangé en framework
# (retrofold/Cores/AzaharCore.framework) : l'App Store n'accepte une bibliothèque dynamique que dans un framework.
# Avec « sim », le même binaire est réétiqueté pour le simulateur (vtool), pour les essais.
# Code source : https://github.com/azahar-emu/azahar/tree/2128.0-alpha1 (voir retrofold/NOTICE.md).
set -euo pipefail
SLICE=${1:-device}
VERSION=2128.0-alpha1
SHA256=3da52959e586ddd26c034dbd880c40ab8fd60554c09dd4b1387e5fe45b0ee986
URL="https://github.com/azahar-emu/azahar/releases/download/${VERSION}/azahar-libretro-ios-arm64-${VERSION}.zip"
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(mktemp -d)
curl -sSLf --retry 4 -o "$TMP/core.zip" "$URL"
echo "$SHA256  $TMP/core.zip" | shasum -a 256 -c -
unzip -q "$TMP/core.zip" -d "$TMP/x"
FW="$ROOT/retrofold/Cores/AzaharCore.framework"
rm -rf "$FW" && mkdir -p "$FW"
cp "$TMP/x/azahar_libretro.dylib" "$FW/AzaharCore"
install_name_tool -id @rpath/AzaharCore.framework/AzaharCore "$FW/AzaharCore"
PLATFORM=iPhoneOS
if [ "$SLICE" = sim ]; then
  vtool -set-build-version iossim 14.0 26.5 -replace -output "$FW/AzaharCore.sim" "$FW/AzaharCore"
  mv "$FW/AzaharCore.sim" "$FW/AzaharCore"
  PLATFORM=iPhoneSimulator
fi
cat > "$FW/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>AzaharCore</string>
  <key>CFBundleIdentifier</key><string>com.padelup.retrofold.core.azahar</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>AzaharCore</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>CFBundleSupportedPlatforms</key><array><string>${PLATFORM}</string></array>
  <key>MinimumOSVersion</key><string>14.0</string>
</dict>
</plist>
EOF
cp "$ROOT/retrofold/switch-core/LICENSE" "$FW/LICENSE-Azahar-GPL3.txt"
echo "Azahar ${VERSION}, libretro core for iOS, unmodified. Source: https://github.com/azahar-emu/azahar/tree/${VERSION}" > "$FW/SOURCE.txt"
codesign -f -s - "$FW" >/dev/null 2>&1 || true
rm -rf "$TMP"
ls -la "$FW"
