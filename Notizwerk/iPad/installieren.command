#!/bin/bash
# Baut Notizwerk und installiert es auf dem angeschlossenen iPad. Anleitung: iPad/README.md
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo; echo "⚠️  $1"; exit 1; }
command -v xcodegen >/dev/null || fail "xcodegen fehlt. Installieren mit: brew install xcodegen"
xcrun -f devicectl >/dev/null 2>&1 || fail "Xcode fehlt oder ist nicht eingerichtet."

# Die Team-Kennung kommt aus dem Zertifikat im Schlüsselbund und landet nie im Repository.
if test -z "${NOTIZWERK_TEAM:-}"; then
  NOTIZWERK_TEAM=$(security find-certificate -c "Apple Development" -p 2>/dev/null |
    openssl x509 -noout -subject -nameopt multiline 2>/dev/null |
    awk -F' = ' '/organizationalUnitName/ {print $2; exit}') || true
fi
export NOTIZWERK_TEAM
xcodegen generate -q
if test "${1:-}" = "--xcode"; then open NotizwerkPad.xcodeproj; exit; fi
test -n "$NOTIZWERK_TEAM" || fail "Keine Apple-ID in Xcode gefunden. Xcode › Settings › Accounts › + , danach erneut starten."

list=$(mktemp)
xcrun devicectl list devices --json-output "$list" >/dev/null 2>&1 || true
ipad=$(python3 - "$list" <<'PY'
import json, sys
try: devices = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception: devices = []
for d in devices:
    h, c = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if h.get("deviceType") == "iPad" and h.get("reality") not in ("simulated", "virtual") and c.get("tunnelState") != "unavailable":
        print(h.get("udid", "")); break
PY
)
rm -f "$list"
test -n "$ipad" || fail "Kein iPad gefunden. Bitte per Kabel verbinden, entsperren und „Diesem Computer vertrauen“ antippen."

build="${TMPDIR:-/tmp}/NotizwerkPad-Bau"
echo "Baue Notizwerk für das iPad …"
if ! xcodebuild -project NotizwerkPad.xcodeproj -scheme NotizwerkPad -configuration Release \
  -destination "id=$ipad" -derivedDataPath "$build" -allowProvisioningUpdates build >"$build.log" 2>&1; then
  grep -E "error:" "$build.log" | sort -u | head -8 || true
  fail "Der Bau ist fehlgeschlagen. Vollständige Meldungen: $build.log"
fi
echo "Installiere …"
xcrun devicectl device install app --device "$ipad" "$build/Build/Products/Release-iphoneos/Notizwerk.app" ||
  fail "Installation fehlgeschlagen. iPad entsperrt? Entwicklermodus eingeschaltet?"
echo; echo "✓ Notizwerk ist auf dem iPad."
