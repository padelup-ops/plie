#!/usr/bin/env bash
# Builds Repline's web layer and iOS project from openGym's source and this folder.
#
#   repline/assemble/prepare.sh <work dir>      leaves the Xcode project in <work dir>/opengym/frontend/ios/App
#
#   1. fetch openGym at the commit pinned in repline/upstream.env
#   2. lay Repline's features over it (assemble/apply.mjs features)
#   3. rename and re-identify it (assemble/apply.mjs brand)
#   4. build the web layer for the phone app and copy it into the iOS project (Capacitor)
#   5. add the watch app, the widgets and Repline's own native files to the Xcode project (macOS only)
#
# REPLINE_MEDIA=1 keeps Gym visual's stills and animations in the app. Set it only once you hold your
# own licence from gymvisual.com for them: without it the app ships none and draws its own muscle figure.
# TESTS=1 runs Repline's own unit tests in openGym's harness between steps 2 and 3.
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:?usage: prepare.sh <work dir>}"
# shellcheck disable=SC1091
. "$HERE/upstream.env"
mkdir -p "$WORK" && cd "$WORK"

if [ ! -d opengym/.git ]; then
  git init -q opengym
  git -C opengym remote add origin "$UPSTREAM_REPO"
fi
git -C opengym fetch -q --depth 1 origin "$UPSTREAM_SHA"
git -C opengym checkout -q -f FETCH_HEAD
git -C opengym clean -fdxq -e node_modules
[ "$(git -C opengym rev-parse HEAD)" = "$UPSTREAM_SHA" ] || { echo "not the pinned commit"; exit 1; }

node "$HERE/assemble/apply.mjs" features "$WORK/opengym"

cd "$WORK/opengym/frontend"
npm ci --no-audit --no-fund
if [ "${TESTS:-0}" = "1" ]; then
  cp "$HERE"/app/src/lib/*.test.js src/lib/
  npx vitest run src/lib/display.test.js src/lib/lift-goals.test.js src/lib/pass.test.js src/lib/moves.test.js src/color-mix-fallback.test.js
fi

node "$HERE/assemble/apply.mjs" brand "$WORK/opengym"

VITE_MOBILE=1 npx vite build
node scripts/check-season-clock.mjs dist
if [ "${REPLINE_MEDIA:-0}" = "1" ]; then node ../scripts/catalogue/stage-media.mjs dist; fi
if grep -rIl "opengym\.ch" dist/assets >/dev/null 2>&1; then echo "note: some screens still link to the upstream website (see README)"; fi

if [ "$(uname)" = "Darwin" ]; then
  npx cap sync ios
  ruby ios/ci/add-watch-app.rb
  ruby ios/ci/add-widgets.rb
  ruby ios/ci/add-repline.rb
else
  npx cap copy ios
  echo "not macOS: the web layer is in ios/App/App/public, the Xcode steps were skipped"
fi
echo "Repline is ready in $WORK/opengym/frontend/ios/App"
