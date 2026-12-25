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
curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 https://github.com/makro5652/notizwerk/releases/download/server-e8440a51ac71/notizwerk-amd64.tar.gz -o "$tmp/image.tar.gz"
echo "11982752eac8c26781948fb7e84d8f93b4be5c55803fc3934ccf4317aeb13537  $tmp/image.tar.gz" | sha256sum -c -
mkdir -p backups
file="backups/kurse-$stamp.sqlite"
docker compose exec -T app node backup.mjs > "$file.part"
test -s "$file.part"
mv "$file.part" "$file"
echo "Sicherung unter $PWD/$file"
docker tag "$old" "$repo:previous-$stamp"
# Schemastand vor dem Update. 0.15 baut die Datenbank einmalig um.
schema=$(docker compose exec -T app node -e "const{DatabaseSync}=require('node:sqlite');console.log(new DatabaseSync(process.env.DATA_DIR+'/kurse.sqlite',{readOnly:true}).prepare('PRAGMA user_version').get().user_version)" 2>/dev/null)
[[ $schema =~ ^[0-9]+$ ]] || { echo "Datenbankstand nicht lesbar. Update abgebrochen."; exit 1; }
# Holt nach einem fehlgeschlagenen Update den Stand von vor dem Umbau zurück. Die umgebaute Datei bleibt liegen.
restore='const{DatabaseSync}=require("node:sqlite"),fs=require("node:fs"),dir=process.env.DATA_DIR+"/",file=dir+"kurse.sqlite";
const db=new DatabaseSync(file),version=db.prepare("PRAGMA user_version").get().user_version;db.exec("PRAGMA wal_checkpoint(TRUNCATE)");db.close();
const saved=fs.readdirSync(dir).filter(f=>f.startsWith("kurse-vor-0.15-")).sort((a,b)=>fs.statSync(dir+b).mtimeMs-fs.statSync(dir+a).mtimeMs)[0];
if(version===2&&saved){fs.copyFileSync(dir+saved,dir+"zurueck.part");fs.renameSync(file,dir+"kurse-nach-0.15-"+Date.now()+".sqlite");
for(const end of["-wal","-shm"])fs.rmSync(file+end,{force:true});fs.renameSync(dir+"zurueck.part",file);console.log("Datenstand von vor dem Update wiederhergestellt.")}'
restart_app() {
  docker compose up -d --force-recreate --no-deps --pull never --wait --wait-timeout 150 app
}
if docker load -i "$tmp/image.tar.gz" && restart_app &&
  docker compose exec -T app node -e "fetch('http://127.0.0.1:8080/app.js').then(r=>r.text()).then(s=>process.exit(s.includes('Inhaltsbibliothek')?0:1))"; then
  echo "Notizwerk 0.19 ist bereit. Browser neu laden und die Apps auf 0.19 aktualisieren."
else
  echo "Fehler beim Update. Starte bisheriges Image."
  docker compose stop app
  docker tag "$old" "$repo:latest"
  if [[ $schema == 0 ]]; then
    docker compose run --rm -T --no-deps --pull never app node -e "$restore"
  fi
  restart_app
  exit 1
fi
