#!/bin/bash
# Choisit Xcode 27.1 ou plus récent sur le Mac de GitHub, et installe XcodeGen s'il manque. S'arrête si cet Xcode n'y est pas :
# Apple exige le SDK iOS 27 à partir d'avril 2027, une version fabriquée avec un autre ne doit pas partir sans qu'on le voie.
set -e
XCODE=$(ls -d /Applications/Xcode_27.[1-9]*.app 2>/dev/null | grep -v -i beta | sort -V | tail -1)
[ -n "$XCODE" ] || { echo "::error::Xcode 27.1 est introuvable sur ce Mac"; ls -d /Applications/Xcode*; exit 1; }
sudo xcode-select -s "$XCODE"
xcodebuild -version
command -v xcodegen >/dev/null || brew install xcodegen >/dev/null 2>&1
xcodegen --version
