# Notizwerk

Native App für macOS und iPadOS in Swift und selbst gehosteter Kursserver mit Browsereditor. Die Apps sind auch ohne Server nutzbar.

- [Schnellstart](Schnellstart.md)
- [iPad-App installieren](Notizwerk/iPad/README.md)
- [Mac-Projekt und Tests](Notizwerk/README.md)
- [Kursserver, Sicherung und Unterrichtsablauf](Notizwerk-Server/README.md)
- [Funktionsumfang](Funktionsvergleich.md)

## Design wechseln

Auf dem Mac öffnet die Palette rechts neben den Registerkarten die Designauswahl. Auch unter **Einstellungen → Design** stehen [Aqua Modern](Vorschau/Navigation.png), [Aqua Klassik](Vorschau/Klassik.png), [Revu](Vorschau/Revu.png) und [Kompakt](Vorschau/Kompakt.png) bereit. Kompakt lässt am meisten Platz zum Schreiben und ist auf dem iPad voreingestellt. Werkzeugrand und Design stehen dort unter **Ansicht** oben rechts. Revu verwendet dunkle Leisten und ordnet die Zeichenwerkzeuge rechts an. Im Vollbild stehen sie wieder oben. Bei wenig Platz öffnet das Symbol mit drei Punkten weitere Werkzeuge.

Im Browser ist die Auswahl bereits auf der Anmeldeseite verfügbar. Auf breiten Bildschirmen zeigt Revu die Werkzeuge rechts am Blatt. Die Auswahl wird lokal gespeichert und verändert keine Dokumente.

## Bestehenden Kursserver aktualisieren

Für eine mit install.sh eingerichtete AMD64-Installation unter /opt/notizwerk mit Standard-Tag latest. Alle offenen Änderungen zuerst speichern. Das Update legt eine geprüfte Datenbankkopie ohne Sitzungen unter /opt/notizwerk/backups ab und ersetzt nur den App-Container. Bei einem fehlgeschlagenen Start versucht das Skript, das bisherige Image erneut zu starten. Das Update auf 0.15 baut die Datenbank einmalig um. Scheitert es danach, holt das Skript auch den Datenstand von vor dem Umbau zurück. Apps vor 0.15 verbinden sich nach dem Update nicht mehr, deshalb Mac und iPad am selben Tag aktualisieren. Von 0.15 auf 0.19 kommen nur Tabellen hinzu (private Hefte, Klassen, Codes, Aufgaben), die Apps ab 0.15 laufen weiter.

```bash
curl -fsSL https://raw.githubusercontent.com/makro5652/notizwerk/main/update.sh -o /root/notizwerk-update.sh && bash /root/notizwerk-update.sh
```

## Hostinger mit vorhandenem Traefik

Für Linux AMD64 mit Docker Compose, einem Traefik-Container im Host-Netzwerk, aktivem Docker-Provider, den Einstiegspunkten web und websecure sowie dem Zertifikatsresolver letsencrypt. Vorab eine eigene Subdomain auf die VPS-IP richten. Im Root-Terminal die Beispieldomain im folgenden Befehl ersetzen.

```bash
curl -fsSL https://raw.githubusercontent.com/makro5652/notizwerk/main/install.sh -o /root/notizwerk-install.sh && bash /root/notizwerk-install.sh --traefik kurse.example.org
```

Das Skript prüft die Traefik-Startparameter und startet ausschließlich den Kursserver. Die Router für die gewählte Subdomain werden über [Traefik-Labels](https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/docker/) bereitgestellt. HTTP wird auf HTTPS weitergeleitet. Der lokale Port 18746 ist an 127.0.0.1 gebunden. Es gibt keinen zweiten Proxy und keinen Neustart von Traefik.

Die Zugangsdaten bestehen aus dem Kontonamen admin und dem bei der Installation gewählten Passwort. Wenn HTTPS noch nicht bereit ist, zuerst die lokale Erreichbarkeit mit `curl -fsS http://127.0.0.1:18746/health` prüfen. Anschließend DNS, Zertifikat und Traefik-Protokoll kontrollieren. Die Installation nicht wiederholen, wenn bereits ein Datenvolume besteht. Für Sicherungen unter `/opt/notizwerk` die [Serveranleitung](Notizwerk-Server/README.md) verwenden.

## Hostinger ohne vorhandenen Proxy · Erstinstallation

Für einen Linux-VPS mit x86_64, Bash, curl, Docker und aktuellem Docker Compose. Vorher eine Subdomain per DNS auf den VPS richten und die Ports 80 und 443 freihalten. Im VPS-Terminal als root ausführen.

```bash
curl -fsSL https://raw.githubusercontent.com/makro5652/notizwerk/main/install.sh -o /root/notizwerk-install.sh && bash /root/notizwerk-install.sh
```

Der [Installer](install.sh) fragt nach der Subdomain ohne https:// und dem neuen Passwort für **admin**. Er lädt das [öffentliche Docker-Archiv](https://github.com/makro5652/notizwerk/releases/tag/server-e8440a51ac71), prüft die Dateien und startet den Kursserver und Caddy unter /opt/notizwerk. Keine GitHub-Anmeldung erforderlich. Bei bestehenden Installationen oder belegten Webports bricht er ab. Der Befehl dient ausschließlich der Erstinstallation. Für einen VPS mit laufendem Traefik oder Nginx den Dienst manuell in den vorhandenen Proxy einbinden.

Nach dem Start die HTTPS-Adresse im Browser öffnen. [Caddy](https://caddyserver.com/docs/automatic-https) übernimmt die Zertifikate. Für eine Statusabfrage im VPS-Terminal `cd /opt/notizwerk && docker compose ps` ausführen. Vor dem Schuleinsatz die [Hinweise zu Pilotbetrieb und Sicherung](Notizwerk-Server/README.md) beachten.

## Alternative mit Registry-Zugang

GitHub Actions testet den Server und baut auf main das Linux-Image für amd64. Das private Paket liegt unter `ghcr.io/makro5652/notizwerk`. Zum Abruf auf dem VPS mit einem GitHub-Konto mit Paketleserecht und einem klassischen Personal Access Token mit `read:packages` anmelden. [Dokumentation der GitHub Container Registry](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry).

Kopiere aus Notizwerk-Server die Dateien compose.registry.yaml, Caddyfile und .env.example in einen eigenen Ordner auf dem VPS. Lege beim ersten Start die .env wie in der [Serveranleitung](Notizwerk-Server/README.md) beschrieben an. Verwende eine eigene Subdomain und freie Ports 80 und 443. Das Token bei der Passwortabfrage eingeben und nicht in .env speichern.

```sh
docker login ghcr.io -u makro5652
docker compose -f compose.registry.yaml pull
docker compose -f compose.registry.yaml up -d
docker compose -f compose.registry.yaml ps
```

Bei weiteren Updates zuerst Daten sichern. Bei allen Befehlen der Serveranleitung für diesen Betrieb `docker compose -f compose.registry.yaml` verwenden. Der Image-Tag ist standardmäßig latest. Für einen festgelegten Stand in .env NOTIZWERK_TAG auf den vollständigen Commit-Hash eines erfolgreichen Container-Builds setzen. Das Projekt enthält keine Kontodaten oder lokalen Bibliotheken.

## Manueller Import aus dem öffentlichen Release

Im [Release-Bereich](https://github.com/makro5652/notizwerk/releases) gibt es zum Serverstand auch ein Docker-Archiv. Wer keine Registry-Anmeldung auf dem Zielrechner möchte, lädt die fünf Dateien notizwerk-amd64.tar.gz, SHA256SUMS, compose.yaml, Caddyfile und env.example über GitHub herunter und kopiert sie in ein eigenes Verzeichnis auf den Linux-AMD64-VPS. Die compose.yaml aus **dem Release** verwendet das fertige Image. Die gleichnamige Datei im Quellordner baut aus Quellcode.

```sh
sha256sum -c SHA256SUMS
docker load -i notizwerk-amd64.tar.gz
cp -n env.example .env
chmod 600 .env
nano .env
```

Eine eigene Domain setzen und das Startpasswort wie in der Serveranleitung ersetzen. Für das Archiv NOTIZWERK_TAG leer lassen. Dann nur den Proxy herunterladen und beide Dienste starten.

```sh
docker compose pull proxy
docker compose up -d --pull never
docker compose ps
```

## Vorschau

![Heftwechsel am Mac](Vorschau/Navigation.png)

![Notizwerk im Browser](Vorschau/Anmeldung.png)

## Lizenz

Copyright © 2026 Marvin Kronsbein. Alle Rechte vorbehalten (all rights reserved). Nutzung, Weitergabe und Veränderung nur mit vorheriger schriftlicher Zustimmung, siehe [LICENSE](LICENSE). Bestandteile Dritter wie PDF.js bleiben unter ihren eigenen Lizenzen.
