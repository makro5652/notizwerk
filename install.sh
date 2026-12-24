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
mode=${1:-standalone}
case "$mode" in
  standalone)
    ports=$(ss -Hltn '( sport = :80 or sport = :443 )')
    [[ -z "$ports" ]] || fail "Port 80 oder 443 belegt. Für vorhandenes Traefik mit web, websecure und letsencrypt die Option --traefik verwenden."
    ;;
  --traefik)
    [[ -z "$(ss -Hltn 'sport = :18746')" ]] || fail "Lokaler Port 18746 bereits belegt."
    traefik=$(docker ps --format '{{.Names}} {{.Image}}' | awk '$2 ~ /(^|\/)traefik(:|@|$)/ {print $1}')
    [[ -n "$traefik" && "$traefik" != *$'\n'* ]] || fail "Genau ein laufender Traefik-Container erforderlich."
    [[ $(docker inspect --format '{{.HostConfig.NetworkMode}}' "$traefik") == host ]] || fail "Dieser Modus erwartet Traefik im Host-Netzwerk."
    args=$(docker inspect --format '{{range .Args}}{{println .}}{{end}}' "$traefik")
    for flag in '--providers.docker=true' '--entrypoints.web.address=:80' '--entrypoints.websecure.address=:443' '--certificatesresolvers.letsencrypt.acme.storage='; do
      grep -iFq -- "$flag" <<<"$args" || fail "Traefik-Einstellung nicht gefunden: $flag"
    done
    echo "Traefik erkannt. Notizwerk nutzt 127.0.0.1:18746. Die Ports 80 und 443 bleiben bei Traefik."
    ;;
  *) fail "Aufruf: bash install.sh [--traefik]" ;;
esac
domain=${2:-}
if [[ -z "$domain" ]]; then read -rp "Subdomain ohne https:// (z. B. kurse.meineschule.de) › " domain; fi
domain=${domain,,}
[[ ${#domain} -le 253 && $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]] || fail "Ungültige Subdomain."
if [[ $mode == --traefik ]]; then
  getent ahosts "$domain" >/dev/null || fail "Subdomain noch nicht auflösbar. Zuerst DNS auf den VPS richten."
  rules=$(docker ps -q | xargs -r docker inspect --format '{{range $k,$v := .Config.Labels}}{{println $k $v}}{{end}}' | awk 'tolower($1) ~ /^traefik[.]http[.]routers[.].*[.]rule$/')
  if grep -Fiq -- "\`$domain\`" <<<"$rules"; then fail "Diese Subdomain hat bereits eine Traefik-Route."; fi
fi
read -rsp "Neues Passwort für admin (12–128 Zeichen) › " secret
printf '\n'
read -rsp "Passwort wiederholen › " repeat
printf '\n'
[[ "$secret" == "$repeat" && ${#secret} -ge 12 && ${#secret} -le 128 && $secret != *CHANGE_ME* ]] || fail "Passwörter prüfen."
unset repeat
release=https://github.com/makro5652/notizwerk/releases/download/server-9563e6dd80eb
mkdir -p /opt
tmp=$(mktemp -d /opt/.notizwerk.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
for f in Caddyfile compose.yaml notizwerk-amd64.tar.gz; do
  printf 'Lade %s …\n' "$f"
  curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 "$release/$f" -o "$f"
done
sha256sum -c - <<'CHECK'
1bb48359d6e839b557ef307b00b04d419cbc49ee7e818941f998d64428c69e65  notizwerk-amd64.tar.gz
828867bde5d67c00b22b381333bfff87cf28b32ce83a81d6021a28c32ab939cd  Caddyfile
6e21b430278c88ed5821a86126b10eb1ced6ca25dc83942c6b6cf76a4dfa5333  compose.yaml
CHECK
unset COMPOSE_PROJECT_NAME COMPOSE_FILE ADMIN_PASSWORD ADMIN_LOGIN NOTIZWERK_TAG DOMAIN
printf 'DOMAIN=%s\nADMIN_LOGIN=admin\n' "$domain" > .env
if [[ $mode == --traefik ]]; then
  # Nur den verifizierten App-Dienst übernehmen. Kein zweiter Webserver.
  sed '/^  proxy:/,$d' compose.yaml > traefik.yaml
  cat >> traefik.yaml <<'COMPOSE'
    ports:
      - "127.0.0.1:18746:8080"
    labels:
      traefik.enable: "true"
      traefik.docker.network: notizwerk_default
      traefik.http.services.notizwerk-app.loadbalancer.server.port: "8080"
      traefik.http.routers.notizwerk-https.rule: 'Host(`${DOMAIN}`)'
      traefik.http.routers.notizwerk-https.entrypoints: websecure
      traefik.http.routers.notizwerk-https.service: notizwerk-app
      traefik.http.routers.notizwerk-https.tls: "true"
      traefik.http.routers.notizwerk-https.tls.certresolver: letsencrypt
      traefik.http.routers.notizwerk-http.rule: 'Host(`${DOMAIN}`)'
      traefik.http.routers.notizwerk-http.entrypoints: web
      traefik.http.routers.notizwerk-http.service: notizwerk-app
      traefik.http.routers.notizwerk-http.middlewares: notizwerk-redirect
      traefik.http.middlewares.notizwerk-redirect.redirectscheme.scheme: https
volumes:
  kurse: {}
COMPOSE
  mv traefik.yaml compose.yaml
  rm Caddyfile
fi
docker compose config --quiet
if [[ $mode == standalone ]]; then docker compose pull proxy; fi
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
if [[ $mode == --traefik ]]; then
  curl -fsS --max-time 8 http://127.0.0.1:18746/health | grep -q '"ok":true' || fail "Lokaler Notizwerk-Test fehlgeschlagen. Bitte docker compose logs app prüfen."
fi
if curl -fsS --max-time 8 --retry 3 --retry-all-errors "https://$domain/health" | grep -q '"ok":true'; then
  echo "HTTPS geprüft."
else
  echo "HTTPS noch nicht bestätigt. DNS, Firewall und Zertifikat prüfen."
  if [[ $mode == --traefik ]]; then echo "Proxy-Protokoll: docker logs --tail 50 $traefik"; else echo "Proxy-Protokoll: cd /opt/notizwerk && docker compose logs proxy"; fi
fi
