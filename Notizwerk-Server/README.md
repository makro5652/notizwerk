# Notizwerk · Kursserver 0.6

Pilot mit lokalen Konten und einer SQLite-Datenbank. Für einen Test mit erfundenen Namen und Arbeitsblättern vorgesehen. Die Mac-App funktioniert auch ohne Server.

## Test auf dem Mac

1. Im Serverordner **Lokal-testen.command** öffnen. Erfordert Node.js ab 24 und npm. Fehlt PDF.js, lädt der erste Start die im Lockfile festgelegte Abhängigkeit. Beim ersten Start ein eigenes Passwort mit mindestens zwölf Zeichen für **admin** eingeben. Das Terminal zeigt die Eingabe nicht an.
2. Nach „Notizwerk bereit“ [den lokalen Kursserver öffnen](http://127.0.0.1:18746). Im Mac-Editor unter **Kurse** dieselbe Adresse eintragen. Der Testdienst ist nur auf diesem Mac erreichbar. Mit Ctrl+C beenden. Die Testdaten bleiben im Unterordner `data`. Den Ordner weder weitergeben noch auf den Server hochladen.
3. Für den Schülerzugang ein privates Browserfenster verwenden. Zwei normale Tabs desselben Browserprofils teilen eine Sitzung.

## Eine Stunde einrichten

1. **Nutzer** öffnet die Administration. Konten für Lehrkräfte und Lernende mit individuellem Startpasswort anlegen. Beim ersten Anmelden muss das Passwort im Browser geändert werden. Sperren und Zurücksetzen beenden die Sitzungen des Kontos.
2. Als Lehrkraft einen Kurs anlegen und unter **Klasse verwalten** Lernende hinzufügen. Die Administration kann auch weitere Lehrkräfte zuweisen. Ein Kurs ist das Kursnotizbuch. Eine wiederverwendbare, kursübergreifende Klassenliste ist noch offen.
3. **Abschnitt** anlegen. Unter **Arbeitsblatt erstellen** einen Auftrag schreiben und optional ein Bild oder ein PDF wählen. Das PDF wird im Browser seitenweise in Bilder umgewandelt. Ohne Datei entsteht ein leeres A4-Blatt. Alternativ im Mac-Editor eine Seite mit Rechtsklick einem Abschnitt zuweisen und unter **Kurse** eine Seite oder den gesamten lokalen Abschnitt als mehrseitiges Paket bereitstellen.
4. **Ansehen** prüft die Vorlage. **Verteilen** erzeugt pro Person eine unabhängige Kopie. Unter **Empfänger** einzelne Personen wählen oder mit leerer Auswahl die ganze Klasse adressieren. **Gesamten Abschnitt verteilen** erfasst alle derzeitigen Materialien. Nach einem Neuzugang erneut verteilen. Bestehende Kopien werden übersprungen. Eine geänderte Vorlage als neues Material veröffentlichen.
5. Lernende öffnen das Blatt, schreiben mit dem Stift, platzieren Text oder geben darunter eine Antwort ein. Ein Entwurf wird nach einer Schreibpause online gesichert. Der Radierer entfernt ganze Browserstriche und Text an der angetippten Stelle. **Drucken** betrifft das aktuelle Blatt. **Abgeben** sperrt die Arbeit bis zur Rückgabe.
6. Lehrkräfte sehen nach **Aktualisieren** auch bereits gespeicherte Entwürfe. Abgegebene Arbeiten mit Feedback zur Überarbeitung zurückgeben oder abschließend korrigieren. Beim Entfernen aus einem Kurs entfällt der Serverzugriff auf die Arbeit. Nach erneutem Hinzufügen ist die Arbeit wieder da. Heruntergeladene Kopien bleiben lokal.

## Synchronisation

Der Browser braucht eine Verbindung. Auf dem Mac unter **Kurse → Lokale Kopie laden** alle Blätter einer Arbeit laden. Die Kopie bleibt offline editierbar. Nach dem Wiederverbinden auf einer zugehörigen Seite **Kurse → Entwurf synchronisieren** oder **Abgeben** wählen. Die Antwort unter **Kurse** gehört zum jeweiligen Blatt. Rückmeldung und Serverstand kommen mit einer neuen Kopie. Keine automatische Zusammenführung. Bei einem Konflikt den alten Stand behalten und Änderungen in die neue Kopie übernehmen. Im Browser sichert „Kopie sichern“ eine JSON-Datei für manuelle Wiederherstellung. Ein automatischer Reimport fehlt.

Mac-Seiten werden als sichtbare Druckbilder übertragen. Ausgeblendete und private Objekte fehlen. Browserstriche und Text kommen als Objekte auf den Mac. Nach einem Mac-Upload sind sie im Browser Teil des Hintergrunds. A4-Format der geladenen Blätter beibehalten, keine Druckrahmen ergänzen. Außerhalb des Blatts liegende Inhalte, abspielbares Audio und Dateianhänge werden nicht als solche übertragen. Persönliche Hefte werden nicht vollständig synchronisiert. Höchstens 40 Seiten pro Paket, 32 MiB je Anfrage, maximal 6,5 Millionen Zeichen pro Bild einschließlich Base64. Große PDFs aufteilen.

## Hostinger-VPS mit Docker Compose

Vorausgesetzt werden ein VPS mit Docker und Compose, eine eigene Subdomain mit DNS-Eintrag auf den VPS sowie freie öffentliche Ports 80 und 443. Das Paket enthält Build-Dateien. Auf dem VPS wird das Image gebaut. Siehe [Hostinger Docker Manager](https://www.hostinger.com/support/12040789-hostinger-docker-manager-for-vps-simplify-your-container-deployments/) und [automatisches HTTPS mit Caddy](https://caddyserver.com/docs/automatic-https). Bei bereits vorhandenem Reverse Proxy die Portbelegung vorher klären. Diesen Stack in diesem Fall nicht unverändert parallel starten.

Das Server-ZIP entpacken, den ganzen Ordner inklusive versteckter Konfigurationsdateien auf den VPS übertragen und im Projektordner ausführen.

```sh
cp .env.example .env
chmod 600 .env
nano .env
```

Für DOMAIN nur den vollständigen Domainnamen ohne Schema, Pfad und abschließenden Schrägstrich einsetzen. ADMIN_LOGIN ist der erste Kontoname. ADMIN_PASSWORD durch ein langes zufälliges Initialpasswort ersetzen, am besten in einfachen Anführungszeichen. Keine echten Zugangsdaten ins ZIP oder Repository übernehmen.

```sh
docker compose config --quiet
docker compose up -d --build
docker compose ps
docker compose logs --tail 40 app proxy
```

Über die HTTPS-Adresse anmelden und das Passwort ändern. Danach ADMIN_PASSWORD aus .env entfernen und `docker compose up -d --force-recreate app` ausführen. Das Initialpasswort wird nur in einer leeren Datenbank verwendet. Der Proxy veröffentlicht den Webdienst. Die App selbst hat keinen veröffentlichten Port. Browser und Mac verwenden dieselbe HTTPS-Adresse.

## Sicherung und Betrieb

Ein Dienstprozess arbeitet mit dem benannten Volume **kurse** und [Node SQLite](https://nodejs.org/download/docs/v24.6.0/api/sqlite.html). Das Volume übersteht den Austausch des Containers. Kein `docker compose down -v` verwenden. Vor Updates eine Sicherung anlegen und separat geschützt aufbewahren.

```sh
umask 077
docker compose exec -T app node backup.mjs > "kurse-$(date +%Y%m%d-%H%M%S).sqlite"
```

Nur bei erfolgreichem Exit und nichtleerer Datei als gültig behandeln. Die Kopie wird auf Konsistenz geprüft und enthält keine aktiven Sitzungen. Für einen Wiederherstellungstest ein separates Compose-Projekt mit neuem Volume und eigener Testdomain anlegen. Vor dem ersten Start im Projektordner mit einer Kopie namens `restore.sqlite` ausführen.

```sh
docker compose -p nwrestore build app
docker compose -p nwrestore run --rm -T --no-deps app sh -c 'test ! -e /data/kurse.sqlite && cat > /data/kurse.sqlite' < restore.sqlite
```

Den Teststack nur bei freien Ports auf einem getrennten Testhost starten. Konten, Materialien und Rückmeldungen prüfen. Keine laufende Datenbank überschreiben.

## Grenzen des Piloten

Die Administration hat Einblick in alle Kurse. Lehrkräfte sehen für die Zuweisung das gesamte Schülerverzeichnis und die Arbeiten ihrer eigenen oder zugewiesenen Kurse. Mehrere Schulen sind nicht voneinander getrennt. Das System erlaubt weder Selbstregistrierung noch eine öffentliche Linkfreigabe. Lokale Kopien und die SQLite-Datei sind nicht anwendungsseitig verschlüsselt. Es gibt noch keine Mehrfaktor-Anmeldung, Löschfristen, vollständigen Prüfprotokolle oder automatischen Backups. Vor echten Schülerdaten Datenschutz, Zugriffskonzept, Löschung, Wiederherstellung und Last mit der Schule klären.

`npm ci --ignore-scripts --omit=optional` und `npm test` prüfen das Backend mit temporären Konten. PDF.js wird lokal ausgeliefert. Der Server wurde direkt mit Node getestet. Der Container-Build und die Installation hinter Traefik werden auf GitHub geprüft.

## Anmeldesperre

Nach 12 Fehlversuchen ist ein Konto für neue Geräte bis zu 5 Minuten gesperrt. Browser, in denen sich die Person in den letzten 180 Tagen bereits angemeldet hat, zählen getrennt. Fremde Fehlversuche sperren sie dort nicht aus. Die Gerätekennung ersetzt nie das Passwort. Passwortwechsel, Zurücksetzen und Deaktivieren löschen sie. Die Mac-App speichert keine Gerätekennung und verwendet nach einem Neustart den allgemeinen Zähler.
