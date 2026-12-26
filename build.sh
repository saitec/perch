#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
#  Builds Perch. Apple's free Command Line Tools are enough, no Xcode.
#
#    ./build.sh            makes build/Perch.app
#    ./build.sh open       and puts it in ~/Applications and opens it
#    ./build.sh dmg        and makes the installer, build/Perch.dmg
#    ./build.sh check      runs the checks
#    ./build.sh pictures   redraws docs/pictures
#    ./build.sh speed      measures what the notch costs while it's on screen
#    ./build.sh film       draws the Mac's moving parts for Site/film
set -euo pipefail
cd "$(dirname "$0")"

# With only the Command Line Tools, the macOS 27 SDK can't compile SwiftUI
# (its macros ship with Xcode). The newest 26 SDK can.
if [[ "$(xcode-select -p)" == *CommandLineTools* && -z "${SDKROOT:-}" ]]; then
  sdk=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)
  [[ -n "$sdk" ]] && export SDKROOT="$sdk"
fi
build() { swift build -c release --build-system native "$@"; }

case "${1:-}" in
  check) build --product perch-check; exec "$(build --show-bin-path)/perch-check" ;;
  pictures) build --product perch-pictures; exec "$(build --show-bin-path)/perch-pictures" "${2:-docs/pictures}" ;;
  speed) build --product perch-pictures; exec "$(build --show-bin-path)/perch-pictures" build speed ;;
  film) build --product perch-pictures; exec "$(build --show-bin-path)/perch-pictures" "${2:-build/film}" film ;;
esac

build --product Perch
build --product perch-tool
bin=$(build --show-bin-path)
app=build/Perch.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp "$bin/Perch" "$app/Contents/MacOS/Perch"
cp "$bin/perch-tool" "$app/Contents/Helpers/perch"
cp Mac/Info.plist "$app/Contents/Info.plist"
cp Mac/Perch.icns LICENSE NOTICE "$app/Contents/Resources/"
# What a Muse Charm opens. The app fills in where this Mac waits.
cp Charm/Perch.html "$app/Contents/Resources/Charm.html"
cp -R Phone/App/Fonts "$app/Contents/Resources/Fonts"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-1}" "$app/Contents/Info.plist"
# Set SIGN_AS to your own certificate and macOS keeps the permissions between
# builds. Without one the app is signed for this Mac only.
codesign --force --options runtime --sign "${SIGN_AS:--}" "$app/Contents/Helpers/perch"
codesign --force --options runtime --entitlements Mac/Perch.entitlements --sign "${SIGN_AS:--}" "$app"
codesign --verify --strict "$app"
echo "Made $app"

if [[ "${1:-}" == dmg ]]; then
  [[ -x build/tools/bin/dmgbuild ]] || { python3 -m venv build/tools && build/tools/bin/pip install -q "dmgbuild==1.6.*"; }
  rm -f build/Perch.dmg
  build/tools/bin/dmgbuild -s Mac/installer.py Perch build/Perch.dmg
  echo "Made build/Perch.dmg"
fi

if [[ "${1:-}" == open ]]; then
  mkdir -p ~/Applications
  osascript -e 'if application id "studio.perch.mac" is running then tell application id "studio.perch.mac" to quit' >/dev/null 2>&1 || true
  sleep 1
  rm -rf ~/Applications/Perch.app
  ditto "$app" ~/Applications/Perch.app
  open ~/Applications/Perch.app
fi
