#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
APP="../Notizwerk.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -swift-version 5 -O -parse-as-library Sources/Notizwerk/*.swift -o "$APP/Contents/MacOS/Notizwerk"
cp Info.plist "$APP/Contents/"
if test -f Icon.icns; then cp Icon.icns "$APP/Contents/Resources/"; fi
ditto Aqua "$APP/Contents/Resources/Aqua"
ditto ../Testmaterial "$APP/Contents/Resources/Testmaterial"
# With a certificate the app keeps its identity, and the keychain its trust, across versions.
ID=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
