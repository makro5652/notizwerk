#!/usr/bin/env bash
# Notizwerk 0.6 – Erstinstallation auf einem Linux-AMD64-VPS
set -euo pipefail
umask 077
fail(){ printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || fail "Linux auf x86_64 erforderlich."
[[ $EUID == 0 ]] || fail "Bitte als root auf dem VPS ausführen."
for command in curl docker sha256sum ss; do
  command -v "$command" >/dev/null || fail "$command fehlt. Bitte zuerst installieren."
done
docker info >/dev/null || fail "Docker ist nicht erreichbar."
docker compose version >/dev/null || fail "Docker Compose fehlt."
help=$(docker compose up --help)
[[ $help == *--wait-timeout* ]] || fail "Docker Compose mit --wait-timeout erforderlich."
directory=/opt/notizwerk
[[ ! -e "$directory" ]] || fail "Vorhandene Installation unter $directory bleibt unverändert."
active=$(docker ps -aq --filter label=com.docker.compose.project=notizwerk)
volumes=$(docker volume ls -q --filter label=com.docker.compose.project=notizwerk)
[[ -z "$active$volumes" ]] || fail "Notizwerk-Container oder Datenvolume vorhanden. Abbruch zum Schutz der Daten."
ports=$(ss -Hltn '( sport = :80 or sport = :443 )')
[[ -z "$ports" ]] || fail "Port 80 oder 443 belegt. Bestehenden Reverse Proxy prüfen."
read -rp "Subdomain ohne https:// (z. B. kurse.meineschule.de) › " domain
domain=${domain,,}
[[ ${#domain} -le 253 && $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] || fail "Ungültige Subdomain."
read -rsp "Neues Passwort für admin (12–128 Zeichen) › " secret
printf '\n'
read -rsp "Passwort wiederholen › " repeat
printf '\n'
[[ "$secret" == "$repeat" && ${#secret} -ge 12 && ${#secret} -le 128 && $secret != *CHANGE_ME* ]] || fail "Passwörter prüfen."
unset repeat
release=https://github.com/makro5652/notizwerk/releases/download/server-b9d5e5fa34d6
mkdir -p /opt
tmp=$(mktemp -d /opt/.notizwerk.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
for f in Caddyfile compose.yaml notizwerk-amd64.tar.gz; do
  printf 'Lade %s …\n' "$f"
  curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 "$release/$f" -o "$f"
done
sha256sum -c - <<'CHECK'
4b5947ef3a994e79bbca3aedfa96a9e280f041ed009cceb5f4a559f3e97ea18c  notizwerk-amd64.tar.gz
828867bde5d67c00b22b381333bfff87cf28b32ce83a81d6021a28c32ab939cd  Caddyfile
6e21b430278c88ed5821a86126b10eb1ced6ca25dc83942c6b6cf76a4dfa5333  compose.yaml
CHECK
unset COMPOSE_PROJECT_NAME COMPOSE_FILE ADMIN_PASSWORD ADMIN_LOGIN NOTIZWERK_TAG DOMAIN
printf 'DOMAIN=%s\nADMIN_LOGIN=admin\n' "$domain" > .env
docker compose config --quiet
docker compose pull proxy
docker load -i notizwerk-amd64.tar.gz
rm notizwerk-amd64.tar.gz
mv -Tn "$tmp" "$directory"
[[ ! -e "$tmp" ]] || fail "Zielordner bereits belegt."
trap - EXIT
cd "$directory"
ADMIN_PASSWORD="$secret" docker compose up -d --pull never --wait --wait-timeout 150 app
unset secret
# Nach Erstanlage den Container ohne Passwort in der Umgebung neu erstellen.
docker compose up -d --force-recreate --pull never --wait --wait-timeout 180
docker compose ps
printf '\nNotizwerk gestartet · https://%s · Konto admin\n' "$domain"
if ! curl -fsS --max-time 8 --retry 3 --retry-all-errors "https://$domain/health" >/dev/null; then
  echo "HTTPS noch nicht bestätigt. DNS und Firewall prüfen. Protokoll mit cd /opt/notizwerk && docker compose logs proxy"
fi
