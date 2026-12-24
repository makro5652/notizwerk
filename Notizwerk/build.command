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
codesign --force --sign - "$APP"
