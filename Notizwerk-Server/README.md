# Notizwerk · Server 1.0

Ein Dienst mit einer SQLite-Datenbank für Privatpersonen und Einrichtungen. Die Mac-App funktioniert auch ohne Server.

## Test auf dem Mac

1. Im Serverordner **Lokal-testen.command** öffnen. Erfordert Node.js ab 24 und npm. Fehlt PDF.js, lädt der erste Start die im Lockfile festgelegte Abhängigkeit. Beim ersten Start ein eigenes Passwort mit mindestens zwölf Zeichen für **admin** eingeben. Das Terminal zeigt die Eingabe nicht an.
2. Nach „Notizwerk bereit“ [den lokalen Kursserver öffnen](http://127.0.0.1:18746). In der App unter **Kurse** dieselbe Adresse eintragen. Der Testdienst ist nur auf diesem Mac erreichbar. Mit Ctrl+C beenden. Die Testdaten bleiben im Unterordner `data`. Den Ordner weder weitergeben noch auf den Server hochladen.
3. Für den Schülerzugang ein privates Browserfenster verwenden. Zwei normale Tabs desselben Browserprofils teilen eine Sitzung.

## Eine Stunde einrichten

1. **Nutzer** öffnet die Administration. Konten für Lehrkräfte und Lernende mit individuellem Startpasswort anlegen. Lehrkräfte sehen unter **Nutzer** alle Lernenden ihrer Einrichtung und legen Schülerkonten an, einzeln oder mit **Liste einfügen …** aus Excel (Name und Klasse). Benutzername und Startpasswort entstehen automatisch und lassen sich einmalig als Tabelle speichern. Vorhandene Namen werden nicht doppelt angelegt. Zum Schuljahreswechsel fügt die Administration die neue Liste ein und wählt **Klasse vorhandener Konten auf den Stand der Liste bringen**. Mit **Löschen …** entfernt die Administration ein Konto endgültig, samt privaten Heften und Medien, bei Lernenden auch Kurshefte und Abgaben. Kurse einer gelöschten Lehrkraft gehen mit allen Arbeiten an die löschende Administration über. Konten für Lehrkräfte, Klasse ändern, Sperren und Löschen bleiben der Administration vorbehalten. Vergessene Passwörter von Lernenden setzen Lehrkräfte in ihren eigenen Kursen zurück, alle anderen die Administration. Im Kurs findet die Suche nach Name oder Klasse alle Lernenden, auch eine ganze Klasse auf einmal. Beim ersten Anmelden muss das Passwort im Browser geändert werden. Sperren und Zurücksetzen beenden die Sitzungen des Kontos.
2. Als Lehrkraft einen Kurs anlegen und unter **Schülerinnen und Schüler** Lernende hinzufügen. Die Administration kann auch weitere Lehrkräfte zuweisen. Ein Kurs ist das Kursnotizbuch. Eine wiederverwendbare, kursübergreifende Klassenliste ist noch offen.
3. In der **Inhaltsbibliothek** liegt, was alle im Kurs lesen dürfen. In **Vorbereitung** liegt, was nur Lehrkräfte sehen. In beiden lassen sich Ordner beliebig verschachteln. Eine Seite entsteht aus einem Bild, einem PDF oder als leeres A4-Blatt.
4. **Verteilen** erzeugt pro Person eine unabhängige Kopie im Schülerheft, für alle, für Gruppen oder für einzelne Personen. Vor dem Absenden erscheint die Namensliste. Nach einem Neuzugang erneut verteilen, bestehende Kopien werden übersprungen.
5. Lernende schreiben mit dem Stift, platzieren Text oder geben darunter eine Antwort ein. Nach einer Schreibpause wird gespeichert. In ihrem Heft können sie eigene Abschnitte und Seiten anlegen. **Abgeben** sperrt die Seite bis zur Rückgabe.
6. Lehrkräfte sehen unter **Aufgaben** und bei jeder Vorlage, wer abgegeben hat, und korrigieren auf einer eigenen Ebene. Gelöschtes aus Bibliothek und Vorbereitung liegt im Kurspapierkorb. Beim Entfernen aus einem Kurs entfällt der Zugriff auf das Heft. Nach erneutem Hinzufügen ist es wieder da.

## Betreiber, Einrichtungen und Privatpersonen

**Betreiber** ist das erste Administrationskonto der Installation. Unter **Verwaltung** (`/verwaltung`) sieht es Konten, Einrichtungen, Tarife, Lizenzen und Protokoll, aber keine Heftinhalte. Oben steht, was noch zu erledigen ist.

**Einrichtungen** haben eine eigene Administration und sind voneinander getrennt. Neue Konten heißen `anna.mueller@kuerzel`. Der Betreiber legt Einrichtungen von Hand an und gibt das Startpasswort weiter. Konten aus früheren Versionen liegen in „Meine Einrichtung“ mit dem Tarif „Bestand“, behalten ihre Namen und alle Funktionen.

**Privatpersonen** melden sich mit ihrer E-Mail-Adresse an und sehen niemanden sonst. Unter `/konto` stehen Tarif, Speicher, Passwort, E-Mail-Adresse, Datenexport und Löschen.

Vorgegebene Tarife: **Frei** (3 Notizbücher, 500 MB), **Privat** (unbegrenzt, 20 GB, Freigabe mit Passwort), **Schule** (je Konto 5 GB, alle Funktionen), **Bestand**. Alle Werte sind unter **Tarife** änderbar, je Konto oder Einrichtung unter **Lizenz** einzeln. Ohne Preis ist ein Tarif nicht buchbar. Läuft eine Lizenz ab, gelten die Grenzen von „Frei“. Gelöscht wird nichts, vorhandene Hefte werden weiter abgeglichen.

### Registrierung einschalten

1. **Einstellungen › E-Mail-Versand**: Server, Port, Verschlüsselung, Benutzer, Passwort und Absender eintragen, dann eine Testmail senden. Ohne TLS oder mit ungültigem Zertifikat wird nichts gesendet. Alternativ `SMTP_URL` und `MAIL_FROM` in .env.
2. **Rechtstexte**: Impressum, Datenschutz und AGB sind als Vorlage angelegt. Alle Angaben in [eckigen Klammern] ersetzen oder löschen und die Texte rechtlich prüfen lassen. Vorher zeigt die Seite nur „folgt noch“.
3. **Einstellungen › Registrierung**: Privatpersonen freigeben. Einrichtungen haben einen eigenen Schalter und starten mit einem Testzeitraum.

### Zahlung mit Stripe

Geheimen Schlüssel und Webhook-Geheimnis unter **Einstellungen** eintragen oder als `STRIPE_SECRET_KEY` und `STRIPE_WEBHOOK_SECRET` in .env. Webhook-Adresse ist `https://DOMAIN/stripe`, die nötigen Ereignisse stehen dort. Das Kundenportal in Stripe einschalten. Preise sind Endpreise, Umsatzsteuer weist Notizwerk nicht aus.

Zugangsdaten für E-Mail und Stripe liegen verschlüsselt in der Datenbank. Der Schlüssel dazu ist die Datei `schluessel` im Datenverzeichnis. Die Datenbanksicherung enthält sie nicht. Fehlt sie nach einer Wiederherstellung, die Zugangsdaten neu eintragen.

### Last

`node load.mjs` legt eine Wegwerfdatenbank mit 5000 Konten an und lässt 300 Personen eine Minute lang abgleichen, lesen und schreiben.

## Aufgaben, Neues und Schuljahreswechsel

Beim **Verteilen** lässt sich eine Frist setzen (ohne Uhrzeitangabe 23:59). Abgeben bleibt nach der Frist möglich, die Abgabe gilt dann als verspätet. Lernende sehen neue Seiten, Rückgaben und Korrekturen mit einem Punkt, Lehrkräfte neue Abgaben.

**Lernende** sehen oben auf der Kursseite **Meine Aufgaben**: Überfälliges zuerst, dann nach Frist, Zurückgegebenes hervorgehoben, älteres Erledigtes eingeklappt. Auf einer abgegebenen Seite holt **Abgabe zurückziehen** die Arbeit zurück, solange die Korrektur nicht begonnen hat.

**Lehrkräfte** sehen unter **Aufgaben** je Vorlage den Stand („18 von 27 abgegeben, 3 überfällig“) und unter **Namen** jede Person. **Frist …** ändert oder entfernt die Frist aller Kopien, auf einer Schülerseite nur dieser. **Korrigieren** öffnet die erste offene Abgabe. **Vorige/Nächste Abgabe** blättert in der Reihenfolge der Namensliste, die Korrektur wird dabei gesichert. Nach **Korrektur abschließen** oder **Überarbeiten lassen** folgt die nächste. Unter dem Rückmeldefeld lassen sich eigene Textbausteine speichern, einfügen und löschen. Sie liegen nur in diesem Browser.

Unter **Kurs verwalten** benennen Eigentümer und Administration den Kurs um, archivieren ihn und nehmen weitere Lehrkräfte auf. Ein archivierter Kurs ist für Lernende gesperrt, seine Codes enden. Die Lehrkräfte des Kurses finden ihn in der Seitenleiste unter **Archiv**, dort lässt er sich zurückholen. **Für neues Schuljahr kopieren …** steht allen Lehrkräften des Kurses offen und übernimmt Inhaltsbibliothek, Vorbereitung und Standardabschnitte in einen neuen Kurs, ohne Personen, Gruppen, Schülerhefte, Codes und Fristen. **Passwort zurücksetzen** steht in der Liste der Lernenden eines Kurses. Das neue Startpasswort erscheint nur einmal.

## Seiten mit Code zeigen

**Mit Code zeigen …** gibt es für Lehrkräfte bei jeder Seite, jedem Abschnitt und jedem Ordner der Inhaltsbibliothek und der Vorbereitung, im Browser und in den Apps. Den Code selbst wählen (ab 8 Buchstaben oder Ziffern) oder vorschlagen lassen und festlegen, bis wann er gilt, höchstens ein Jahr. Wer ihn unter **/code** eingibt, sieht genau diesen Teil ohne Konto. Schülerhefte lassen sich nicht freigeben. Der Code endet zur gewählten Zeit, mit **Code beenden**, beim Löschen der Seite und wenn die Lehrkraft den Kurs verlässt oder gesperrt wird. Offene Seiten schließen sich danach binnen 20 Sekunden. Was jemand vorher gesehen hat, kann als Bildschirmfoto bleiben.

## Umstellung von früheren Versionen

Beim ersten Start mit 0.15 legt der Server neben der Datenbank eine Sicherung `kurse-vor-0.15-….sqlite` an und stellt dann alles in einem Schritt um. Schlägt etwas fehl, bleibt der alte Stand unverändert und der Server startet nicht. Freigegebene Materialien stehen danach in der Inhaltsbibliothek, nicht freigegebene in der Vorbereitung, Arbeiten in den Schülerheften. Apps vor 0.15 werden zur Aktualisierung aufgefordert.

## Synchronisation

Der Browser braucht eine Verbindung. Die Apps gleichen Kurse automatisch ab, solange man angemeldet ist, und zeigen geladene Seiten auch offline. Bei gleichzeitigen Änderungen gilt der Stand des Servers, die App behält den eigenen als private Kopie.

Seiten aus der App werden als sichtbare Druckbilder übertragen. Ausgeblendete und private Objekte fehlen, ebenso abspielbares Audio und Dateianhänge. Private Hefte bleiben auf dem Gerät, solange ihr Abgleich nicht eingeschaltet ist. Höchstens 40 Blätter pro Seite, 32 MiB je Anfrage, maximal 6,5 Millionen Zeichen pro Bild einschließlich Base64. Große PDFs aufteilen.

## Private Hefte abgleichen und im Browser zeigen

In der App unter **Abgleich** hat jedes Heft einen eigenen Schalter, voreingestellt ist aus. Eingeschaltete Hefte sind auf allen Geräten desselben Kontos gleich. Der Server speichert dafür den vollständigen Inhalt samt Medien. Wer ihn betreibt, kann ihn technisch lesen.

**Im Browser anzeigen** ist je Heft ein zweiter Schalter. Die App lädt dann von jeder Seite ein PDF hoch, ohne private und ausgeblendete Objekte. Nach der Anmeldung stehen diese Hefte unter **Meine Notizbücher**. Dort kann die Besitzerin oder der Besitzer sie auch beschreiben, dafür bekommt der eigene Browser den vollständigen Seiteninhalt. Das braucht Apps ab 0.23. Lehrkräfte können ein Heft zusätzlich mit einem eigenen Passwort freigeben. Wer Adresse und Passwort hat, liest genau dieses Heft zwölf Stunden lang ohne Konto. Ein neues Passwort oder das Ende der Freigabe beendet alle Zugriffe sofort. Ein gesperrtes Konto gibt nichts mehr frei. Namen und Leistungen von Lernenden gehören nicht in freigegebene Hefte.

Den Speicher je Konto bestimmt der Tarif. Beim Tarif „Bestand“ sind es 5 GB, `SYNC_QUOTA_MB` in .env ändert das. Bei Installationen vor 0.17 zusätzlich in compose.yaml unter environment die Zeile `SYNC_QUOTA_MB: ${SYNC_QUOTA_MB:-}` ergänzen. Die Medien liegen im Volume unter `medien`, der freie Platz des Servers muss für alle Konten reichen.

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

Diese Datei enthält Kurse, Konten und die Texte der privaten Hefte, aber nicht deren Bilder, PDFs und Aufnahmen. Sie getrennt sichern, nach der Datenbank. Ein Update rührt sie nicht an.

```sh
docker compose exec -T app sh -c 'mkdir -p /data/medien && tar -C /data -cf - medien' > "medien-$(date +%Y%m%d-%H%M%S).tar"
```

Zurückspielen mit `docker compose exec -T app tar -C /data -xf - < medien-….tar`.

Nur bei erfolgreichem Exit und nichtleerer Datei als gültig behandeln. Die Kopie wird auf Konsistenz geprüft und enthält keine aktiven Sitzungen. Für einen Wiederherstellungstest ein separates Compose-Projekt mit neuem Volume und eigener Testdomain anlegen. Vor dem ersten Start im Projektordner mit einer Kopie namens `restore.sqlite` ausführen.

```sh
docker compose -p nwrestore build app
docker compose -p nwrestore run --rm -T --no-deps app sh -c 'test ! -e /data/kurse.sqlite && cat > /data/kurse.sqlite' < restore.sqlite
```

Den Teststack nur bei freien Ports auf einem getrennten Testhost starten. Konten, Materialien und Rückmeldungen prüfen. Keine laufende Datenbank überschreiben.

## Grenzen

Die Administration hat Einblick in alle Kurse ihrer Einrichtung. Lehrkräfte sehen für die Zuweisung das Schülerverzeichnis ihrer Einrichtung und die Arbeiten ihrer eigenen oder zugewiesenen Kurse. Eine Linkfreigabe ohne Passwort gibt es nicht. Einzelne Konten lassen sich löschen, ganze Einrichtungen bisher nur sperren. Lokale Kopien und die SQLite-Datei sind nicht anwendungsseitig verschlüsselt. Es gibt noch keine Mehrfaktor-Anmeldung, Löschfristen, vollständigen Prüfprotokolle oder automatischen Backups. Vor echten Schülerdaten Datenschutz, Zugriffskonzept, Löschung, Wiederherstellung und Last mit der Schule klären.

`npm ci --ignore-scripts --omit=optional` und `npm test` prüfen das Backend mit temporären Konten. PDF.js wird lokal ausgeliefert. Der Server wurde direkt mit Node getestet. Der Container-Build und die Installation hinter Traefik werden auf GitHub geprüft.

## Anmeldesperre

Nach 12 Fehlversuchen ist ein Konto für neue Geräte bis zu 5 Minuten gesperrt. Browser, in denen sich die Person in den letzten 180 Tagen bereits angemeldet hat, zählen getrennt. Fremde Fehlversuche sperren sie dort nicht aus. Die Gerätekennung ersetzt nie das Passwort. Passwortwechsel, Zurücksetzen und Deaktivieren löschen sie. Die Apps behalten auf Wunsch einen eigenen Gerätezugang im Schlüsselbund. Abmelden, Passwortwechsel, Zurücksetzen und Sperren des Kontos machen ihn ungültig.
