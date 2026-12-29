#!/bin/bash
# Compile Quittance et ses essais pour le simulateur, dans « build/ ». À lancer depuis la racine du dépôt.
# Les remarques du compilateur vont dans captures/remarques.txt.
set -eo pipefail
"$(dirname "$0")/xcode.sh"
mkdir -p captures
(cd quittance && xcodegen generate)
xcodebuild build-for-testing -project quittance/Quittance.xcodeproj -scheme Quittance -configuration Debug -sdk iphonesimulator \
  -destination "generic/platform=iOS Simulator" -derivedDataPath build CODE_SIGN_IDENTITY=- ARCHS="$(uname -m)" \
  -IDEBuildingContinueBuildingAfterErrors=YES 2>&1 | tee build.log | grep -E "BUILD (SUCCEEDED|FAILED)" || true
grep -E "(error|warning):" build.log | grep -E "quittance/|error:" | sed "s#$PWD/##g" | sort -u | cut -c1-400 | tee captures/remarques.txt || true
grep -q "BUILD SUCCEEDED" build.log
