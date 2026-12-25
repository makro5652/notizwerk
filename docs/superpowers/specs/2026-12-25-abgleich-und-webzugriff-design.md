# Abgleich der Notizbücher und Zugriff im Browser

Stand: 25.12.2026 · Entwurf, noch nicht freigegeben. Kommt nach der Oberfläche 0.16.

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
- Dazu Gliederung (Hefte, Ordner, Abschnitte mit Reihenfolge und Farbe), Archiv, Lernkarten, gespeicherte Stifte und Vorlagen.
- Medien liegen getrennt und werden nach ihrem Inhalt benannt (SHA-256). Jede Datei wird nur einmal übertragen.
- Nicht abgeglichen: Fensterzustand, offene Tabs, Werkzeugwahl, lokale Versionen.
- **Pro Heft einschaltbar.** Voreinstellung: aus. Ein Schalter „Alle Hefte abgleichen“ schaltet alles ein. Ohne Zustimmung verlässt nichts das Gerät.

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
- `entries(id, book, kind, rev, seq, deleted, body)` mit `kind` = Seite, Knoten, Karte, Einstellung und `body` = Inhalt der App
- `blobs(hash, owner, size)`, die Dateien liegen im Datenverzeichnis. `backup.mjs`, `update.sh` und Rückweg müssen sie mitsichern.
- `pictures(entry, rev, image)`: Bild jeder Seite für den Browser, von der App beim Hochladen miterzeugt

Aufrufe: `changes{since}`, `push{entries}` mit Fassungsprüfung je Eintrag, `blob` hoch und herunter in Teilen mit Prüfsumme, `devices`, `share{book, password}`. Grenzen: Speicherplatz je Konto und Größe je Datei einstellbar.
Der Server deutet Seiteninhalte nicht, er prüft nur Größe, Kennung und Eigentum. So muss er nicht mit jeder neuen App-Funktion geändert werden. Ältere Apps erhalten einen Hinweis, wenn eine Seite neuere Angaben enthält, statt diese beim Speichern zu verlieren.

## Zugriff im Browser

- **Nach Anmeldung:** Neben den Kursen erscheint „Meine Notizbücher“ mit derselben Gliederung.
- **Nur mit Passwort:** Für ein Heft lässt sich in der App „Im Browser anzeigen“ einschalten und ein Passwort setzen. Die App zeigt Adresse und QR-Code. Wer die Adresse hat, sieht zunächst nur das Passwortfeld, nicht einmal den Titel. Nach Eingabe ist genau dieses Heft lesbar, für zwölf Stunden, ohne Konto.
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

## Vom Nutzer zu entscheiden

1. Passwort je Heft (vorgeschlagen) oder ein gemeinsames Passwort für alle freigegebenen Hefte?
2. Abgleich je Heft einschalten (vorgeschlagen) oder immer für alles?
