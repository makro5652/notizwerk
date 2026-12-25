# Ordner, Links und Kursnotizbücher

Stand 25.12.2026. Vom Nutzer am 25.12.2026 mit zwei Änderungen freigegeben: Inhaltsbibliothek immer für alle sichtbar, eigener Vorbereitungsordner für Lehrkräfte.
Kennzeichnung: **(N)** = vom Nutzer so gewünscht, **(V)** = Vorschlag, durch Freigabe dieses Dokuments bestätigt.

## Absicht

Hefte lassen sich gliedern und verlinken. Ein Kurs wird an einem Ort geführt wie das Kursnotizbuch in OneNote, ohne Einzelfreigaben und ohne Extrafenster für Schülerarbeiten.

## Ziele

- Hefte und Ordner beliebig verschachteln (N).
- Links auf Hefte, Ordner, Abschnitte und Seiten (N).
- Kursnotizbuch mit Inhaltsbibliothek, Bereich „Vorbereitung“ und Schülerheften (N).
- Seiten an alle, an Gruppen oder an Einzelne verteilen (N).
- Gleicher Aufbau im Browser (N).

## Nicht enthalten

- Platz zur Zusammenarbeit (N, vorerst weggelassen). Der Aufbau darf ihn später zulassen, bereitet ihn aber nicht vor.
- Gleichzeitiges Bearbeiten, bearbeitbare Mac-Objekte im Browser, private Hefte im Browser, Import aus OneNote.

## Darf nicht passieren

- Verlust von Seiten oder Schülerarbeiten bei Umstellung, Verschieben oder Löschen.
- Bisher private Seiten werden durch die Umstellung für irgendwen sichtbar.
- Lernende sehen Arbeiten, Namen oder Gruppen anderer.

## Wege

1. **Pfad als Text an jeder Seite.** Wenig Arbeit. Links brechen beim Umbenennen, leere Ordner sind nicht möglich.
2. **Baum mit festen Kennungen auf Mac und Server.** Links bleiben gültig, Mac und Browser zeigen denselben Aufbau. Kostet eine einmalige Umstellung der Bibliothek und der Datenbank. **Gewählt.**
3. **Echte Ordner im Dateisystem.** Im Finder sichtbar, aber Speicherung, Sicherung und Rückgängig wären neu zu bauen.

Der Nutzer beschreibt Ergebnisse, nicht die Technik. Die Wahl hat Claude getroffen und begründet.

## Teil 1 · Ordner und Links am Mac

### Aufbau

- Arten: Heft, Ordner, Abschnitt, Seite.
- Hefte und Ordner dürfen Hefte, Ordner, Abschnitte und Seiten enthalten, ohne feste Tiefengrenze. Abschnitte enthalten nur Seiten (V, wie OneNote).
- Jeder Knoten hat eine feste Kennung, Eltern, Titel und Position. Gleiche Titel sind erlaubt. Ein Knoten kann nicht in sich selbst oder seine Nachfahren verschoben werden.
- Leere Hefte, Ordner und Abschnitte bleiben bestehen.

### Bedienung

- Die Seitenleiste zeigt den Baum des aktuellen Hefts zum Auf- und Zuklappen. Der Aufklappzustand bleibt gespeichert. Die Heftauswahl zeigt Hefte innerhalb ihrer Ordner.
- Rechtsklick: neue Seite, neuer Abschnitt, neuer Ordner, neues Heft, umbenennen, verschieben nach, Link kopieren, löschen. Ziehen verschiebt und sortiert.
- „Neue Seite“ legt sie im Abschnitt oder Ordner der aktuellen Seite an.
- Suche, Favoriten, angeheftete und zuletzt benutzte Hefte arbeiten weiter und zeigen den Ort eines Treffers.
- PDF-Export wahlweise für Seite, Abschnitt, Ordner oder Heft, jeweils samt Inhalt in Baumreihenfolge.
- Hefte lassen sich löschen (N). Gelöschte Hefte, Ordner und Abschnitte kommen als Ganzes ins Archiv.
- Hefte im Archiv, auch solche in gelöschten Ordnern, werden nach 30 Tagen automatisch endgültig gelöscht, samt nicht anderweitig genutzter Medien (N). Das Archiv zeigt die verbleibenden Tage und lässt sich vorher einzeln oder ganz leeren (N). Einzelne Seiten sowie Abschnitte und Ordner ohne Hefte haben keine Frist (V).
- Zurückholen stellt ihn am alten Ort her. Fehlt der Ort, landet er auf der obersten Ebene. Alles ist rückgängig zu machen. Die letzte Seite der Bibliothek bleibt wie heute unlöschbar.

### Links

- „Link kopieren“ an jedem Knoten. Einfügen auf der Seite erzeugt ein Linkfeld mit Titel und Art. Der Dialog „Link einfügen“ bietet zusätzlich eine Suche über alle Ziele.
- Doppelklick öffnet das Ziel wie bei heutigen Weblinks. Heft, Ordner und Abschnitt öffnen die zuletzt benutzte, sonst die erste Seite. Leere Ziele werden im Baum markiert.
- Links gelten über die Kennung und überstehen Umbenennen und Verschieben. Der angezeigte Titel ist der aktuelle.
- Gelöschtes Ziel: Hinweis mit Angebot, es aus dem Papierkorb zu holen. Endgültig fehlendes Ziel: Hinweis.
- Beim Duplizieren eines Zweigs zeigen Links innerhalb des Zweigs auf die Kopien, alle anderen auf das bisherige Ziel (V).
- In exportierten PDFs funktionieren interne Links nur, wenn das Ziel mit exportiert ist (V).

### Umstellung der Bibliothek

- Beim ersten Start wird vorher eine Kopie der Bibliotheksdatei angelegt.
- Jeder Heftname wird ein Heft, jedes Abschnittsetikett ein Abschnitt darin. Seiten ohne Abschnitt liegen direkt im Heft. Reihenfolge, Farben, Karteikarten, angeheftete Hefte, Papierkorb und Versionen bleiben erhalten.
- Alte Sicherungen bleiben importierbar und durchlaufen dieselbe Umstellung.

## Teil 2 · Kursnotizbücher

### Aufbau

```
Kurs · Chemie 9b
├─ Inhaltsbibliothek      immer für alle im Kurs sichtbar, Lehrkräfte schreiben
├─ Vorbereitung           nur für Lehrkräfte des Kurses sichtbar
└─ Schülerhefte
   ├─ Anna                Anna schreibt, Lehrkräfte lesen und korrigieren
   └─ Ben
```

- Das Kursnotizbuch steht in derselben Seitenleiste wie andere Hefte. Lernende sehen nur Inhaltsbibliothek und eigenes Heft.
- Die drei Bereiche sind fest. Darunter gelten Verschachtelung, Bedienung und Links aus Teil 1.
- Ein Kursnotizbuch kann am Mac in eigene Ordner einsortiert werden. Das ändert nur die eigene Ansicht.
- Der Server setzt alle Rechte durch, nicht nur die Oberfläche.

### Inhaltsbibliothek und Vorbereitung

- Die Inhaltsbibliothek ist in jedem Kursnotizbuch vorhanden und für alle Mitglieder immer sichtbar (N). Es gibt keine Einzelfreigabe und kein Ausblenden einzelner Inhalte.
- „Vorbereitung“ ist der eigene Ordner der Lehrkräfte (N). Alle Lehrkräfte des Kurses teilen ihn sich (V). Verschieben von dort in die Inhaltsbibliothek veröffentlicht.
- Seiten werden nach Änderungen automatisch übertragen, wie heute geteilte Seiten. Das bearbeitbare Original bleibt auf dem Mac, auf dem die Seite entstand. Browser, weitere Lehrkräfte und andere Macs sehen das Seitenbild und können eine Kopie anlegen.
- Verschieben oder Kopieren in die Inhaltsbibliothek macht Inhalte sichtbar. Beim Verschieben aus einem privaten Heft oder aus „Vorbereitung“ kommt deshalb eine Rückfrage (V).
- Ausgeblendete und private Objekte werden wie heute nicht übertragen.

### Schülerhefte

- Die Lehrkraft legt Standardabschnitte fest, z. B. Hausaufgaben und Mitschrift. Jedes Schülerheft bekommt sie, auch bei späterem Beitritt. Vorgabe: „Allgemein“ (V).
- Lernende dürfen im eigenen Heft eigene Ordner, Abschnitte und Seiten anlegen. Standardabschnitte und verteilte Seiten können sie weder löschen noch umbenennen (V).
- Die Lehrkraft öffnet Schülerseiten direkt aus der Seitenleiste.
- **Korrektur als eigene Ebene:** Die Lehrkraft schreibt mit Stift und Text auf die Schülerseite, am Mac und im Browser. Die Ebene wird getrennt gespeichert, überschreibt nie Schülerinhalte und ist für Lernende sichtbar, aber nicht änderbar. Sie ist an die Fassung der Schülerseite gebunden. Ändert sich die Seite danach, bleibt die Ebene mit dem Hinweis „bezieht sich auf älteren Stand“ sichtbar.
- Abgeben, Überarbeiten lassen, Korrektur abschließen und schriftliche Rückmeldung bleiben.

### Gruppen und Verteilen

- Gruppen gehören zu einem Kurs, haben einen Namen und beliebige Mitglieder. Eine Person kann in mehreren Gruppen sein. Lehrkräfte verwalten sie am Mac und im Browser. Lernende sehen Gruppen nicht (V).
- Rechtsklick auf Seite, Abschnitt oder Ordner → „Verteilen …“. Empfänger: alle, eine oder mehrere Gruppen, einzelne Personen oder eine Mischung. Wer mehrfach erfasst ist, bekommt eine Kopie. Danach den Zielabschnitt wählen. Vor dem Senden steht die Liste der Empfänger da.
- Verteilen funktioniert aus der Inhaltsbibliothek, aus „Vorbereitung“ und aus privaten Heften.
- Jede Person erhält eine unabhängige Kopie. Fehlt der Zielabschnitt in einem Heft, wird er angelegt. Bei Abschnitten und Ordnern wird die Gliederung mitkopiert.
- Erneutes Verteilen derselben Vorlage überspringt vorhandene Kopien und versorgt nur neue Empfänger. „Als neue Fassung verteilen“ legt bewusst eine weitere Kopie an.
- Die Lehrkraft sieht je verteilter Seite, filterbar nach Gruppe: offen, abgegeben, zurückgegeben, korrigiert.

### Links im Kurs

- Links funktionieren im Mac und im Browser. Weil Mac-Seiten als Bild ankommen, werden Linkfelder mit Position und Ziel zusätzlich übertragen.
- Jeder Knoten hat im Browser eine eigene Adresse, die nach der Anmeldung direkt dorthin führt.
- Links zwischen gemeinsam verteilten Seiten zeigen in der Kopie auf die Kopien derselben Person.
- Zeigt ein Link auf etwas Privates oder nicht Freigegebenes, meldet er „nicht freigegeben“ ohne Titel. Vor dem Verteilen nennt die App solche Links (V).

### Browser

- Links derselbe Baum mit gleichen Bereichen, Namen und gleicher Reihenfolge, rechts die Seite. Auf schmalen Bildschirmen klappt der Baum ein.
- Lehrkräfte können dort Struktur, Gruppen, Verteilen und Korrektur bedienen. Lernende arbeiten im eigenen Heft wie bisher mit Stift, Text, Radierer und automatischer Sicherung.

### Offline und Konflikte

- Private Hefte funktionieren vollständig ohne Verbindung.
- Kursseiten bleiben am Mac offline bearbeitbar und werden später übertragen. Änderungen an der Kursgliederung brauchen eine Verbindung (V).
- Bei gleichzeitigen Änderungen gilt die heutige Versionsprüfung. Nichts wird still überschrieben.

### Löschen

- Gelöschte Kursinhalte kommen in einen Kurspapierkorb, aus dem Lehrkräfte sie zurückholen. Es gibt keine automatische endgültige Löschung (V).
- Verteilte Kopien bleiben erhalten, wenn die Vorlage gelöscht wird. Verlässt jemand den Kurs, bleibt das Heft gespeichert und ist nach erneutem Beitritt wieder da, wie heute.

### Umstellung bestehender Kurse

| Heute | Danach |
|---|---|
| Fortlaufend geteilte Seite | Inhaltsbibliothek, gleichnamiger Abschnitt |
| Zum Lesen geteiltes Material | Inhaltsbibliothek, gleichnamiger Abschnitt |
| Nicht geteiltes Material auf dem Server | Vorbereitung, gleichnamiger Abschnitt |
| Schülerarbeit oder eigene Schülerseite | Heft der Person, gleichnamiger Abschnitt, mit Status und Rückmeldung |
| Nicht geteilte Seite im Kursheft auf dem Mac | bleibt privat in einem lokalen Heft „Kurs · … (privat)“ |

Die letzte Zeile weicht vom ersten Vorschlag ab: „Vorbereitung“ hätte diese bisher rein lokalen Seiten für weitere Lehrkräfte und die Administration sichtbar gemacht.

- Die Datenbank wird vor der Umstellung automatisch gesichert. Die Umstellung läuft ganz oder gar nicht.
- Eine ältere Mac-App erhält vom neuen Server die Aufforderung zum Aktualisieren. Eine neue App an einem alten Server lässt private Hefte unberührt und meldet den nötigen Serverstand.
- update.sh verweist auf ein festes Archiv 0.10 und muss auf den neuen Release zeigen. Das Aktualisieren des laufenden Servers löst der Nutzer selbst aus.

## Prüfung

- Bestehende Tests laufen weiter. Neu: Umstellung einer 0.12-Bibliothek und einer 0.10/0.12-Datenbank mit Zählung aller Seiten und Arbeiten, Kreisverbot beim Verschieben, Löschen und Zurückholen eines Zweigs, Links nach Umbenennen, Verschieben und Verteilen.
- Rechte für jede Serveraktion aus Sicht von Lehrkraft, fremder Lehrkraft, Schüler und fremdem Schüler.
- Verteilen an überlappende Gruppen, spätere Mitglieder, Wiederholung und neue Fassung.
- Korrekturebene ändert keine Schülerdaten.
- Test zuerst auf einem lokalen Server mit erfundenen Namen. Der Mausradtest wird unabhängig von gedrückten Tasten gemacht.

## Reihenfolge

1. Teil 1 als eigene App-Version, ohne Serveränderung nutzbar.
2. Server: Baum, Umstellung, Rechte, Gruppen, Verteilen.
3. Browser.
4. Mac-Anbindung, Korrekturebene, Kurslinks.
5. Server-Release, update.sh und Anleitungen.

Schritte 2 bis 4 werden zusammen ausgeliefert.

## Dem Umsetzenden überlassen

Speicherformat, Namen der Serveraktionen, genaue Darstellung im Rahmen der drei vorhandenen Designs, Aufteilung der Dateien. Keine neuen Abhängigkeiten.
