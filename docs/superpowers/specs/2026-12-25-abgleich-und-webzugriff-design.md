# Abgleich der Notizbücher und Zugriff im Browser

Stand: 25.12.2026 · Vorgaben des Nutzers eingearbeitet, Umsetzung noch nicht freigegeben. Kommt nach der Oberfläche 0.16.

## Ziel

1. Private Notizbücher sind auf Mac und iPad gleich, abgeglichen über den eigenen Container.
2. Dieselben Notizbücher lassen sich im Browser ansehen: nach Anmeldung **oder** nur mit einem Passwort, ohne Konto.
3. Später bekommt der Browser eine Webapp, die aussieht und sich bedient wie die App. Der Abgleich ist so gebaut, dass sie ohne Umbau darauf aufsetzt.

Nicht Teil davon: gleichzeitiges Schreiben mehrerer Personen auf einer Seite, Freigaben mit Bearbeitungsrecht.
Kursnotizbücher bleiben, wie sie sind, und laufen weiter über ihren eigenen Weg.

## Wege, die in Frage kamen

| Weg | Vorteil | Nachteil |
|---|---|---|
| **Seitenweise über den Kursserver (gewählt)** | Server, Konten, Sicherung und Update gibt es schon. Nur Geändertes wird übertragen. Der Browser kann mitlesen. | Neue Tabellen und neuer Abgleich nötig. |
| Ganze Bibliothek als Datei hochladen | Sehr einfach, fast wie die Sicherung. | Das zuletzt sichernde Gerät überschreibt die Arbeit des anderen. |
| iCloud | Kein eigener Server. | Nicht über den Container, kein Zugriff im Browser, bezahltes Entwicklerkonto nötig. |

## Was abgeglichen wird

- **Einheit ist die Seite.** Übertragen wird sie vollständig mit allen Objekten. Damit bleibt sie anders als eine Kursseite auf jedem Gerät voll bearbeitbar.
- Dazu gehören die Gliederung des Hefts (Ordner, Abschnitte, Reihenfolge, Farbe), seine archivierten Seiten und seine Lernkarten.
- Medien liegen getrennt und werden nach ihrem Inhalt benannt (SHA-256). Jede Datei wird nur einmal übertragen.
- Nicht abgeglichen, weil sie zu keinem Heft gehören: Fensterzustand, offene Tabs, Werkzeugwahl, gespeicherte Stifte, Vorlagen, lokale Versionen.
- **Jedes Heft hat einen eigenen Schalter „Abgleichen“** (Vorgabe). Voreinstellung: aus, auch bei neuen Heften. Einen Schalter für alle gibt es nicht. Ohne eingeschalteten Schalter verlässt nichts das Gerät.
- Der Schalter gilt für das Heft mit allem darin. Wird eine Seite in ein Heft ohne Abgleich verschoben, bleibt sie auf diesem Gerät und verschwindet auf dem Server und den anderen Geräten. Die App fragt vorher nach.
- Ausschalten fragt: nur auf diesem Gerät beenden, oder überall beenden und vom Server löschen. Die Hefte auf den Geräten bleiben in beiden Fällen.
- Auf einem weiteren Gerät erscheinen die Hefte des Kontos zunächst nur als Liste. Auch dort wird jedes einzeln eingeschaltet.

## Ablauf in der App

1. Jede Seite merkt sich die Serverfassung, auf der sie beruht (`rev`), und eine Prüfsumme dieses Standes. Daraus ergibt sich ohne Vergleich mit dem Server, was lokal geändert ist.
2. Die App fragt: „Was ist neu seit Nummer N?“ Der Server zählt jede Änderung des Kontos fortlaufend hoch. So reicht eine kleine Anfrage, auch bei vielen Heften.
3. Neues wird geladen, eigene Änderungen werden mit der bekannten Fassung hochgeladen, zuerst fehlende Medien, dann Seiten, dann die Gliederung.
4. Zeitpunkt: beim Öffnen, wenige Sekunden nach einer Schreibpause, beim Wechsel in den Hintergrund und regelmäßig, solange die App offen ist. Nie während eines Strichs.
5. Die Anmeldung bleibt gespeichert (Schlüsselbund), mit eigenem Gerätezugang, der sich einzeln sperren lässt. Heute endet sie nach zwölf Stunden.

**Beide Geräte haben dieselbe Seite geändert:** Neue Objekte beider Seiten werden zusammengeführt, da jedes Objekt eine eigene Kennung hat. Wurde dasselbe Objekt an beiden Orten verändert oder an einem gelöscht, gilt der Stand des Servers, und der eigene bleibt als Seite „… · Stand vom iPad“ erhalten. Es geht nie etwas still verloren.

**Löschen** wandert als Archivierung mit, mit derselben Frist von 30 Tagen. Erst danach verschwindet der Inhalt auf dem Server. Ein Gerät, das länger offline war, kann Gelöschtes nicht unbemerkt wiederbringen. Seine Änderungen daran landen als Kopie.

**Erster Abgleich:** Beide Geräte haben schon Hefte. Gleiche Kennungen werden zusammengeführt, alles andere wird ergänzt. Hefte mit gleichem Namen, aber verschiedener Kennung bleiben beide stehen. Vorher legt die App eine Sicherung an.

## Server

Neue Tabellen neben den Kursen, dieselbe Datenbank, dieselbe Sicherung:

- `books(id, owner, title, seq, deleted, pass, link)`
- `entries(id, book, kind, rev, seq, deleted, body)` mit `kind` = Seite, Knoten, Karte und `body` = Inhalt der App
- `blobs(hash, owner, size)`, die Dateien liegen im Datenverzeichnis. `backup.mjs`, `update.sh` und Rückweg müssen sie mitsichern.
- `pictures(entry, rev, image)`: Bild jeder Seite für den Browser, von der App beim Hochladen miterzeugt

Aufrufe: `changes{since}`, `push{entries}` mit Fassungsprüfung je Eintrag, `blob` hoch und herunter in Teilen mit Prüfsumme, `devices`, `share{book, password}`. Grenzen: Speicherplatz je Konto und Größe je Datei einstellbar.
Der Server deutet Seiteninhalte nicht, er prüft nur Größe, Kennung und Eigentum. So muss er nicht mit jeder neuen App-Funktion geändert werden. Ältere Apps erhalten einen Hinweis, wenn eine Seite neuere Angaben enthält, statt diese beim Speichern zu verlieren.

## Zugriff im Browser

- **Nach Anmeldung:** Neben den Kursen erscheint „Meine Notizbücher“ mit derselben Gliederung.
- **Nur Lehrkräfte geben frei** (Vorgabe). Der Server prüft das bei jedem Aufruf, nicht nur die App. Lernende sehen den Schalter nicht. Verliert ein Konto die Lehrkraftrolle, enden seine Freigaben.
- **Nur mit Passwort, jedes Heft hat sein eigenes** (Vorgabe). Freigeben lässt sich ein Heft, das abgeglichen wird. In der App „Im Browser anzeigen“ einschalten und ein Passwort setzen. Die App zeigt Adresse und QR-Code. Wer die Adresse hat, sieht zunächst nur das Passwortfeld, nicht einmal den Titel. Nach Eingabe ist genau dieses Heft lesbar, für zwölf Stunden, ohne Konto.
- Adresse mit zufälliger, nicht erratbarer Kennung. Passwort nur als scrypt-Prüfwert gespeichert, Fehlversuche je Heft und Herkunft begrenzt. Ändern oder Ausschalten beendet bestehende Zugriffe sofort. Seiten sind für Suchmaschinen gesperrt.
- „Privat“ markierte Objekte fehlen in dieser Ansicht. Kursinhalte und Schülerarbeiten lassen sich so nicht freigeben.
- Erste Fassung: Ansehen, Blättern, Zoomen, Suchen, als PDF drucken.

Offen gesagt: Der Betreiber des Servers könnte die Inhalte lesen, da der Browser sie anzeigen soll. Namen und Leistungen von Lernenden gehören daher nicht in Hefte, die per Passwort freigegeben sind.

## Spätere Webapp

Sie lädt über dieselben Aufrufe den vollständigen Seiteninhalt statt der Bilder und zeichnet ihn selbst. Damit der Aufbau gleich aussieht, hält 0.16 Anordnung, Farben und Werkzeugreihenfolge an einer Stelle fest (Design „Kompakt“). Voraussetzung ist ein beschriebenes, mit Versionsnummer versehenes Seitenformat, das mit dem Abgleich eingeführt wird.

## Reihenfolge

1. Seitenformat mit Versionsnummer, Tabellen, Aufrufe und Sicherung auf dem Server
2. Abgleich in der App, zuerst mit einem einzelnen Heft zu erproben
3. Ansicht im Browser nach Anmeldung
4. Zugriff nur mit Passwort
5. Webapp (eigener Entwurf)

## Entscheidungen des Nutzers (25.12.2026)

1. Jedes Heft bekommt ein eigenes Passwort.
2. Nur Lehrkräfte dürfen freigeben.
3. Der Abgleich wird für jedes Heft einzeln mit einem Schalter eingerichtet.

Annahme: Lernende dürfen eigene Hefte zwischen ihren Geräten abgleichen, aber nicht freigeben.
