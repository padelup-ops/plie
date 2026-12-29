#!/bin/bash
# Choisit le dernier Xcode 27 publié (ni bêta, ni version candidate) du Mac de GitHub, à partir de 27.1, et installe XcodeGen
# s'il manque. S'arrête si cet Xcode n'y est pas : Apple exige le SDK iOS 27 à partir d'avril 2027, une version fabriquée avec
# un autre ne doit pas partir sans qu'on le voie.
set -e
ls -d /Applications/Xcode*
XCODE=$(ls -d /Applications/Xcode_27.*.app 2>/dev/null | grep -E '/Xcode_27\.[1-9][0-9.]*\.app$' | sort -V | tail -1)
[ -n "$XCODE" ] || { echo "::error::Xcode 27.1 est introuvable sur ce Mac"; exit 1; }
sudo xcode-select -s "$XCODE"
xcodebuild -version
command -v xcodegen >/dev/null || brew install xcodegen >/dev/null 2>&1
xcodegen --version
