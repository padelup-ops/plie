#!/bin/bash
# Compile les cœurs libretro de la Game Pak pour l'iPhone, en frameworks dynamiques chargés par l'app.
# Aucun n'a besoin de JIT ; tous ont une licence compatible avec la GPL v3 de RetroFold (voir NOTICE.md) :
#   - MGBACore       : mGBA (Game Boy Advance), MPL 2.0, BIOS libre intégré
#   - MelonDSCore    : melonDS DS (Nintendo DS), GPL v3, BIOS et firmware libres intégrés
#   - FCEUmmCore     : FCEUmm (NES / Famicom), GPL v2 ou ultérieure
#   - BsnesCore      : bsnes (Super Nintendo), GPL v3
#   - GearsystemCore : Gearsystem (Master System, Game Gear, SG-1000), GPL v3
#   - ClownMDCore    : clownmdemu (Mega Drive / Genesis), AGPL v3
#   - PCEFastCore    : Beetle PCE Fast (PC Engine / TurboGrafx-16, HuCard), GPL v2 ou ultérieure
#   - PCSXCore       : PCSX ReARMed (PlayStation), GPL v2 ou ultérieure, en interpréteur (sans recompilateur)
# Écartés : Snes9x, Genesis Plus GX et PicoDrive (licences qui interdisent l'usage commercial).
# Versions fixées. ONLY : liste des cœurs à compiler (gba ds nes snes sms md pce psx), vide pour tous.
# Sortie : retrofold/Cores/*.framework (ou CoresSim avec PLATFORM=sim).
set -euo pipefail
MGBA_REV=7a12d6d4b9acb14c0ae62c9166b6a2f3d08007f6
MDS_REV=f394adbacb5722ee97c1b37c8064da9a25818310
FCEUMM_REV=fb919fb6fa881aaa6279b765d480220579e5c606
BSNES_REV=63ee22f7af8f5d1ada295c2c98fd7bf261fa62a7
GEARSYSTEM_REV=ffe0b1c1de340eb80de1b32da7fd492eae19a4e3
CLOWNMD_REV=bd9ae56b77a5e3a4f8464cebe4d8b71fdeca4228
PCEFAST_REV=2e08e70fdb558ad865b738d48ffab5b03c4716e7
PCSX_REV=921faa093e588c892d702b96419af2196f3d08dc
MIN_IOS=17.0
HERE=$(cd "$(dirname "$0")/.." && pwd)
# PLATFORM=sim : pour le simulateur (essais), dans CoresSim.
if [ "${PLATFORM:-}" = sim ]; then SDKNAME=iphonesimulator; OUT="$HERE/CoresSim"; else SDKNAME=iphoneos; OUT="$HERE/Cores"; fi
if [ "$SDKNAME" = iphonesimulator ]; then PLAT=iPhoneSimulator; TRIPLE=arm64-apple-ios$MIN_IOS-simulator; else PLAT=iPhoneOS; TRIPLE=arm64-apple-ios$MIN_IOS; fi
WORK=${WORK:-$(mktemp -d)}
mkdir -p "$OUT"
command -v cmake >/dev/null || brew install cmake
command -v ninja >/dev/null || brew install ninja
SDK=$(xcrun --sdk $SDKNAME --show-sdk-path)
export SDKROOT="$SDK"
IOS_ARGS=(-G Ninja -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" -DCMAKE_C_COMPILER=$(xcrun --sdk $SDKNAME -f clang) -DCMAKE_CXX_COMPILER=$(xcrun --sdk $SDKNAME -f clang++) -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN_IOS
          -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO)

want() { [ -z "${ONLY:-}" ] && return 0; case " ${ONLY//,/ } " in *" $1 "*) return 0;; *) return 1;; esac; }

# Les cœurs compilés par make (recettes libretro « ios-arm64 ») passent par ces deux compilateurs : ils visent
# l'iPhone ou le simulateur en iOS $MIN_IOS, quelles que soient les versions minimales écrites dans les recettes.
# IOS_EXTRA : options de plus pour un cœur (corrections pour le compilateur d'Xcode 27).
mkdir -p "$WORK/bin"
for tool in clang clang++; do
  cat > "$WORK/bin/ios-$tool" <<SH
#!/bin/bash
args=()
skip=0
for a in "\$@"; do
  if [ \$skip = 1 ]; then skip=0; continue; fi
  case "\$a" in
    -arch) skip=1 ;;
    -miphoneos-version-min=*|-mios-simulator-version-min=*|-mios-version-min=*|-marm|-mcpu=cortex-a8|-mtune=cortex-a8|-mfpu=neon) ;;
    *) args+=("\$a") ;;
  esac
done
exec "$(xcrun --sdk $SDKNAME -f $tool)" -target $TRIPLE -isysroot "$SDK" \${IOS_EXTRA:-} "\${args[@]}"
SH
  chmod +x "$WORK/bin/ios-$tool"
done
MAKE_IOS=(platform=ios-arm64 IOSSDK="$SDK" CC="$WORK/bin/ios-clang" CXX="$WORK/bin/ios-clang++" LD="$WORK/bin/ios-clang++")

fetch() { # $1 dépôt, $2 version, $3 dossier ; avec les sous-modules
  rm -rf "$3"; mkdir -p "$3"
  git -C "$3" init -q
  git -C "$3" remote add origin "$1"
  git -C "$3" fetch -q --depth 1 origin "$2"
  git -C "$3" checkout -q FETCH_HEAD
  git -C "$3" submodule -q update --init --recursive --depth 1 2>/dev/null || git -C "$3" submodule -q update --init --recursive
}

framework() { # $1 dylib, $2 name, $3 bundle id, $4 version
  local fw="$OUT/$2.framework"
  rm -rf "$fw"; mkdir -p "$fw"
  cp "$1" "$fw/$2"
  install_name_tool -id "@rpath/$2.framework/$2" "$fw/$2"
  cat > "$fw/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleExecutable</key><string>$2</string>
<key>CFBundleIdentifier</key><string>$3</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>$2</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>$4</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleSupportedPlatforms</key><array><string>$PLAT</string></array>
<key>MinimumOSVersion</key><string>$MIN_IOS</string>
</dict></plist>
PL
  lipo -info "$fw/$2"; otool -L "$fw/$2" | head -8
  nm -gU "$fw/$2" | grep -c " _retro_" || true
}

FAIL=0
if want gba; then (
set -e
  echo "=== mGBA"
  rm -rf "$WORK/mgba"; git clone -q https://github.com/libretro/mgba.git "$WORK/mgba"; git -C "$WORK/mgba" checkout -q $MGBA_REV
  cmake -S "$WORK/mgba" -B "$WORK/mgba/build" "${IOS_ARGS[@]}" \
    -DBUILD_LIBRETRO=ON -DBUILD_QT=OFF -DBUILD_SDL=OFF -DBUILD_GL=OFF -DBUILD_GLES2=OFF -DBUILD_GLES3=OFF \
    -DBUILD_SHARED=OFF -DBUILD_STATIC=OFF -DBUILD_PERF=OFF -DBUILD_TEST=OFF -DBUILD_SUITE=OFF -DBUILD_CINEMA=OFF \
    -DBUILD_EXAMPLE=OFF -DBUILD_PYTHON=OFF -DBUILD_UPDATER=OFF -DSKIP_LIBRARY=ON -DUSE_FFMPEG=OFF -DUSE_ZLIB=OFF \
    -DUSE_MINIZIP=OFF -DUSE_PNG=OFF -DUSE_LIBZIP=OFF -DUSE_SQLITE3=OFF -DUSE_ELF=OFF -DUSE_LUA=OFF -DUSE_JSON_C=OFF \
    -DUSE_EDITLINE=OFF -DUSE_EPOXY=OFF -DUSE_DISCORD_RPC=OFF -DENABLE_SCRIPTING=OFF -DUSE_DEBUGGERS=OFF -DUSE_GDB_STUB=OFF \
    -DM_CORE_GB=ON -DM_CORE_GBA=ON
  cmake --build "$WORK/mgba/build" --target mgba_libretro --parallel
  framework "$(find "$WORK/mgba/build" -name 'mgba_libretro*.dylib' | head -1)" MGBACore com.padelup.retrofold.mgba 0.11
) || { echo "ÉCHEC mGBA"; FAIL=1; }
fi

if want ds; then (
set -e
  echo "=== melonDS DS"
  rm -rf "$WORK/mds"; git clone -q https://github.com/JesseTG/melonds-ds.git "$WORK/mds"; git -C "$WORK/mds" checkout -q $MDS_REV
  cmake -S "$WORK/mds" -B "$WORK/mds/build" "${IOS_ARGS[@]}" -DENABLE_JIT=OFF -DENABLE_OPENGL=OFF -DTRACY_ENABLE=OFF -DBUILD_AS_SHARED_LIBRARY=ON \
    -DBUILD_TESTING=OFF -Wno-deprecated
  cmake --build "$WORK/mds/build" --parallel
  framework "$(find "$WORK/mds/build" -name 'melondsds_libretro*.dylib' | head -1)" MelonDSCore com.padelup.retrofold.melonds 1.2
) || { echo "ÉCHEC melonDS"; FAIL=1; }
fi

# Cœurs compilés par make : $1 clé, $2 nom, $3 dépôt, $4 version, $5 dossier de la recette, $6 fichier de recette, $7 version affichée,
# puis des variables de plus pour make.
make_core() {
  local key=$1 name=$2 repo=$3 rev=$4 sub=$5 mf=$6 ver=$7; shift 7
  want "$key" || return 0
  (
    set -e
    echo "=== $name"
    fetch "$repo" "$rev" "$WORK/$key"
    IOS_EXTRA="${IOS_EXTRA:-}" make -C "$WORK/$key/$sub" -f "$mf" "${MAKE_IOS[@]}" "$@" -j"$(sysctl -n hw.ncpu)" > "$WORK/$key.log" 2>&1 \
      || { grep -n -E "error|Error" "$WORK/$key.log" | head -40; tail -30 "$WORK/$key.log"; exit 1; }
    framework "$(find "$WORK/$key" -name '*_libretro_ios.dylib' | head -1)" "$name" "com.padelup.retrofold.$key" "$ver"
  ) || { echo "ÉCHEC $name"; FAIL=1; }
}
make_core nes  FCEUmmCore     https://github.com/libretro/libretro-fceumm.git          $FCEUMM_REV     .                Makefile.libretro 1.0
# bsnes spécialise std::is_signed pour les entiers de 128 bits, ce que le clang d'Xcode 27 refuse par défaut.
IOS_EXTRA=-Wno-invalid-specialization \
make_core snes BsnesCore      https://github.com/libretro/bsnes.git                    $BSNES_REV      .                Makefile          115
make_core sms  GearsystemCore https://github.com/drhelius/Gearsystem.git               $GEARSYSTEM_REV platforms/libretro Makefile        3.8
make_core md   ClownMDCore    https://github.com/Clownacy/clownmdemu-libretro.git      $CLOWNMD_REV    .                Makefile          1.0
# La zlib 1.2.11 de Beetle PCE remplace fdopen par NULL dès que TARGET_OS_MAC existe, ce qui casse stdio.h.
IOS_EXTRA=-Dfdopen=fdopen \
make_core pce  PCEFastCore    https://github.com/libretro/beetle-pce-fast-libretro.git $PCEFAST_REV    .                Makefile          1.0
make_core psx  PCSXCore       https://github.com/libretro/pcsx_rearmed.git             $PCSX_REV       .                Makefile.libretro 25.0 DYNAREC=0
ls -la "$OUT"
exit $FAIL
