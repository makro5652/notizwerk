#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $EUID == 0 && $(uname -m) == x86_64 ]] || { echo "Nur als root auf einem amd64-VPS ausführen."; exit 1; }
cd /opt/notizwerk
test -f compose.yaml && test -f .env || exit 1
unset COMPOSE_PROJECT_NAME COMPOSE_FILE ADMIN_PASSWORD ADMIN_LOGIN NOTIZWERK_TAG DOMAIN
exec 9>.update.lock
flock -n 9 || { echo "Ein Update läuft bereits."; exit 1; }
repo=ghcr.io/makro5652/notizwerk
docker compose config --images | grep -Fxq "$repo:latest" || { echo "Abweichende Installation. Update abgebrochen."; exit 1; }
container=$(docker compose ps -q app)
old=$(docker inspect -f '{{.Image}}' "$container")
stamp=$(date -u +%Y%m%dT%H%M%SZ)
tmp=$(mktemp -d)
trap 'rm -f "$tmp/image.tar.gz"; rmdir "$tmp"' EXIT
curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 https://github.com/makro5652/notizwerk/releases/download/server-187ee1ca342b/notizwerk-amd64.tar.gz -o "$tmp/image.tar.gz"
echo "ee879c52999d6098ddca6d7af10b25e19f58627e6de65549594ef57f563735e2  $tmp/image.tar.gz" | sha256sum -c -
mkdir -p backups
file="backups/kurse-$stamp.sqlite"
docker compose exec -T app node backup.mjs > "$file.part"
test -s "$file.part"
mv "$file.part" "$file"
echo "Sicherung unter $PWD/$file"
docker tag "$old" "$repo:previous-$stamp"
restart_app() {
  docker compose up -d --force-recreate --no-deps --pull never --wait --wait-timeout 150 app
}
if docker load -i "$tmp/image.tar.gz" && restart_app &&
  docker compose exec -T app node -e "fetch('http://127.0.0.1:8080/app.js').then(r=>r.text()).then(s=>process.exit(s.includes('Schülerhefte')?0:1))"; then
  echo "Notizwerk 0.10 ist bereit. Browser neu laden."
else
  echo "Fehler beim Update. Starte bisheriges Image."
  docker tag "$old" "$repo:latest"
  restart_app
  exit 1
fi
