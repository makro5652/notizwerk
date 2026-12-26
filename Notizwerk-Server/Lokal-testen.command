#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! command -v node >/dev/null || ! node -e 'process.exit(parseInt(process.versions.node)<24?1:0)'; then
  echo "Für den lokalen Test wird Node.js ab Version 24 benötigt."
  exit 1
fi
if ! test -f node_modules/pdfjs-dist/build/pdf.min.mjs || ! test -d node_modules/nodemailer; then
 npm ci --omit=optional --ignore-scripts --no-audit --no-fund
fi
export LOCAL_ONLY=1 PORT=18746 DATA_DIR="$PWD/data" ADMIN_LOGIN=admin
if ! test -s "$DATA_DIR/kurse.sqlite"; then
 echo "Lege ein lokales Testpasswort für admin fest. Mindestens 12 Zeichen."
 read -rs ADMIN_PASSWORD
 echo
 export ADMIN_PASSWORD
fi
echo "Testserver für fiktive Daten. Zum Beenden Ctrl+C drücken."
node server.mjs
