#!/bin/bash
# Gleiche Schritte wie .github/workflows/mac.yml, aber lokal; danach Installation in /Applications.
# Aufruf: ./Notizwerk/lokal.command [--schnell]   (--schnell = nur bauen und installieren)
set -eu
cd "$(dirname "$0")/.."
if test "${1:-}" != --schnell; then
  (cd Notizwerk-Server && npm ci --ignore-scripts --omit=optional >/dev/null)
  ./Notizwerk/Tests/check.command
  ./Notizwerk/Tests/course.command
  ./Notizwerk/Tests/interface.command "${TMPDIR:-/tmp}/notizwerk-ansichten"
fi
./Notizwerk/build.command
codesign --verify --strict Notizwerk.app
osascript -e 'quit app "Notizwerk"' 2>/dev/null || true
rm -rf /Applications/Notizwerk.app
ditto Notizwerk.app /Applications/Notizwerk.app
open /Applications/Notizwerk.app
echo "Notizwerk $(defaults read "$PWD/Notizwerk.app/Contents/Info.plist" CFBundleShortVersionString) installiert und gestartet"
