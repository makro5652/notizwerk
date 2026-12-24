# Notizwerk

Native macOS-App in Swift und selbst gehosteter Kursserver mit Browsereditor. Die Mac-App ist auch ohne Server nutzbar.

- [Schnellstart](Schnellstart.md)
- [Mac-Projekt und Tests](Notizwerk/README.md)
- [Kursserver, Sicherung und Unterrichtsablauf](Notizwerk-Server/README.md)
- [Funktionsumfang](Funktionsvergleich.md)

## Hostinger · fertiges Image verwenden

GitHub Actions testet den Server und baut auf main das Linux-Image für amd64. Das private Paket liegt unter `ghcr.io/makro5652/notizwerk`. Zum Abruf auf dem VPS mit einem GitHub-Konto mit Paketleserecht und einem klassischen Personal Access Token mit `read:packages` anmelden. [Dokumentation der GitHub Container Registry](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry).

Kopiere aus Notizwerk-Server die Dateien compose.registry.yaml, Caddyfile und .env.example in einen eigenen Ordner auf dem VPS. Lege beim ersten Start die .env wie in der [Serveranleitung](Notizwerk-Server/README.md) beschrieben an. Verwende eine eigene Subdomain und freie Ports 80 und 443. Das Token bei der Passwortabfrage eingeben und nicht in .env speichern.

```sh
docker login ghcr.io -u makro5652
docker compose -f compose.registry.yaml pull
docker compose -f compose.registry.yaml up -d
docker compose -f compose.registry.yaml ps
```

Bei weiteren Updates zuerst Daten sichern. Bei allen Befehlen der Serveranleitung für diesen Betrieb `docker compose -f compose.registry.yaml` verwenden. Der Image-Tag ist standardmäßig latest. Für einen festgelegten Stand in .env NOTIZWERK_TAG auf den vollständigen Commit-Hash eines erfolgreichen Container-Builds setzen. Das Projekt enthält keine Kontodaten oder lokalen Bibliotheken.

## Import aus einem privaten Release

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

![Notizwerk im Browser](Vorschau/Anmeldung.png)
