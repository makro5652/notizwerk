#!/bin/bash
# Gleiche Schritte wie .github/workflows/mac.yml, aber lokal; danach Installation in /Applications.
# Aufruf: ./Notizwerk/lokal.command [--schnell]   (--schnell = nur bauen und installieren)
set -eu
cd "$(dirname "$0")/.."
if test "${1:-}" != --schnell; then
  (cd Notizwerk-Server && npm ci --ignore-scripts --omit=optional >/dev/null)
  jobs=()
  for t in check tree course sync backup interface; do
    ./Notizwerk/Tests/$t.command ${TMPDIR:-/tmp}/notizwerk-ansichten & jobs+=($!)
  done
  failed=0
  for j in "${jobs[@]}"; do wait "$j" || failed=1; done
  test $failed = 0 || { echo "Tests fehlgeschlagen, nichts installiert."; exit 1; }
fi
./Notizwerk/build.command
codesign --verify --strict Notizwerk.app
osascript -e 'quit app "Notizwerk"' 2>/dev/null || true
rm -rf /Applications/Notizwerk.app
ditto Notizwerk.app /Applications/Notizwerk.app
open /Applications/Notizwerk.app
echo "Notizwerk $(defaults read "$PWD/Notizwerk.app/Contents/Info.plist" CFBundleShortVersionString) installiert und gestartet"
