# Notizwerk 1.0 · Mac-Unterrichtspilot

Die App ist lokal für diesen Apple-Silicon-Mac kompiliert und signiert. Starte Notizwerk.app per Doppelklick. Für lokale Hefte ist kein Konto nötig. Öffne links **Probestunde · Licht → 01 Licht und Farbe**. Fehlt das Heft, wähle **Probestunde laden**. Jeder Klick darauf fügt ein weiteres Seitenpaar hinzu.

## Malen mit dem Pinselstudio

In **Zeichnen → Pinsel** oder über **⇧B** bei aktiver Leinwand öffnest du das [Pinselstudio](Vorschau/Pinselstudio.png). Über **Tafel → Pinselstudio** erreichst du es auch mit **⇧⌘B**. Die Heftnavigation weicht vorübergehend der Pinselbibliothek. Schließe das Studio mit Escape, um zum vorherigen Stift zurückzukehren.

- Unter **Malen** und **Muster** gibt es [16 Stricharten](Vorschau/Pinsel.png). Wähle eine Vorschau und passe Größe und Deckkraft an. **Einstellungen** enthält je nach Pinsel Abstand, Verjüngung, Glättung, Stiftdruck, Körnung und Verlauf. Unter einem eindeutigen Namen gespeicherte Pinsel erscheinen unter **Eigene**.
- Kreide, Kohle und Bleistift tragen die Farbe wie auf rauem Papier auf, Airbrush und Licht laufen weich aus. Der Mauszeiger zeigt bei breiten Pinseln und beim Radierer die wirkliche Größe.
- **Pipette** übernimmt eine Farbe von der sichtbaren Leinwand. **Fläche füllen** färbt ein geschlossenes Zeichenobjekt. Mit ⌥ und Klick lässt sich dessen Füllung entfernen. **Verformen** verschiebt Strichpunkte auf der aktiven Ebene. Es mischt keine Bildpixel. **⌘Z** nimmt den letzten Arbeitsschritt zurück.
- **Spiegeln** erzeugt bei jedem Pinselzug zwei oder vier eigenständig bearbeitbare Striche. Die Achsen liegen bei A4 in der Blattmitte und auf der endlosen Leinwand in der sichtbaren Mitte. Beim direkten Annotieren von Medien ist die Spiegelung aus.
- **⇧** während des Ziehens richtet auch Pinsel und Textmarker auf eine Gerade im 45°-Raster aus. Die mittlere Maustaste halten und ziehen, um die Ansicht zu verschieben. Das Mausrad zoomt um den Zeiger. Auf dem Trackpad mit zwei Fingern verschieben und zum Zoomen zwei Finger spreizen oder zusammenziehen. Das Papierformat bleibt unverändert.

Die neuen Werkzeuge sind in der nativen Mac-App verfügbar. Der Kursserver zeigt Kursseiten als Druckbilder.

## Zeichnen und Formeln am Mac

In **Aqua Modern** und **Aqua Klassik** stehen Heft, Reiter und Befehle in einer Zeile, darunter die Werkzeuge. Ein weiterer Klick auf den gewählten Reiter blendet die Werkzeugzeile aus. Die Seitenspalte klappt samt Heftleiste mit **⌃⌘S** weg. Ein Klick auf das aktive Werkzeug öffnet seine Einstellungen. Kurse, Export und Sicherung liegen unter **Mehr**, Design und Ebenen unter **Ansicht**.

Die Leiste unter **Zeichnen** bietet Füller, Kugelschreiber, Bleistift, Pinsel, Korrekturstift, Filzstift und Textmarker. Halte den Mauszeiger über ein Symbol, um den Namen zu sehen. Unter **Favoriten** kannst du eigene Varianten speichern. Bei einem schmalen Fenster lässt sich die Werkzeugleiste seitlich scrollen.

- Stift, Filzstift und Textmarker merken sich Farbe und Breite jeweils selbst, auch nach einem Neustart.
- Der **Laser** (L) zieht eine Leuchtspur, solange du drückst. Nach dem Loslassen verblasst sie. Sie wird nicht gespeichert und ist auch im Klassenfenster zu sehen.
- Beim Ziehen einer Linie oder eines Pfeils **⇧** gedrückt halten. Die Richtung rastet in 45°-Schritten ein.
- Zum Drehen ein Objekt auswählen und den Drehgriff mit **⇧** ziehen. Einzelobjekte rasten auf absolute 15°-Winkel ein, Gruppen drehen sich gemeinsam um Vielfache von 15°. Loslassen der Taste ermöglicht wieder freie Winkel.
- Mit **Einfügen → Formel** oder **⌃⌘M** einen Term eingeben, anhand der Vorschau prüfen und mit Return setzen. Ein Doppelklick im Auswahlmodus öffnet den ursprünglichen Term. Die Vorlagen hängen Beispiele an den aktuellen Ausdruck an.

| Ausdruck | Eingabe |
| --- | --- |
| Bruch | `{a + b} over {c + d}` |
| Wurzel | `sqrt {a^2 + b^2}` |
| Summe | `sum from {i=1} to n i^2` |
| Matrix | `( matrix {a # b ## c # d} )` |
| Chemie | `2 H_2 + O_2 rightarrow 2 H_2 O` |

Die Eingabe unterstützt einen Teil der StarMath-Schreibweise. Geschweifte Klammern gruppieren Ausdrücke, `newline` beginnt eine neue Zeile. Die App setzt mathematische Ausdrücke ohne Berechnung. Die [PDF-Beispiele](Vorschau/Formeln.png) zeigen die Ausgabe. Im Browser werden die gesetzten Formeln als Teil des geteilten Blatts angezeigt.

## Ordner, Abschnitte und Links

- **Gliedern** in der Seitenspalte oder ein Rechtsklick legt Abschnitte, Ordner und Hefte an. Der Name wird direkt in der neuen Zeile getippt: Return übernimmt, Esc oder ein leerer Name bricht ab. Umbenennen geht genauso. Hefte und Ordner lassen sich beliebig ineinander legen, Abschnitte enthalten nur Seiten. Ein Klick klappt einen Eintrag auf oder zu.
- Verschieben per Ziehen oder über **Verschieben nach …** im Rechtsklickmenü. Eine Seite auf eine andere ziehen sortiert sie davor ein.
- **Link kopieren** im Rechtsklickmenü und auf einer Seite einfügen. Alternativ **⌘K** und das Ziel suchen. Ein Doppelklick mit der Auswahl öffnet das Ziel. Links überstehen Umbenennen und Verschieben.
- Gelöschte Hefte, Ordner und Abschnitte liegen im **Archiv** unter der Heftauswahl. Hefte werden dort nach 30 Tagen automatisch endgültig gelöscht. Vorher lassen sie sich zurückholen oder selbst löschen.
- Beim ersten Start mit 0.13 wird die bisherige Bibliothek als **Stand-vor-0.13.json** gesichert. Diese Datei enthält auch später gelöschte Inhalte und lässt sich bei Bedarf von Hand entfernen.

## Mit oder ohne Konto

Notizwerk läuft vollständig ohne Konto und nimmt dann keine Verbindung zum Server auf. Bei einer neuen Bibliothek fragt die App einmal: **Nur auf diesem Gerät** oder **Anmelden …**. Später geht beides unter **Konto …** (Kompakt: **Mehr**, sonst **Ansicht**, oder über die Suche).

- Anmelden mit E-Mail-Adresse oder Benutzername, in Einrichtungen auch `name@kuerzel`. Ein Startpasswort zuerst im Browser ändern.
- **Konto erstellen** öffnet die Registrierung im Browser, sobald sie geöffnet ist.
- Voreingestellt ist https://notizwerk.clawclaw.cloud. Einen eigenen Server unter **Anderer Server …** eintragen. Eine schon gespeicherte Adresse bleibt.
- **Konto** zeigt Tarif, Hefte und Speicher. Dort auch **Abmelden**. Was der Tarif nicht enthält, ist gesperrt und beschriftet. Hefte auf dem Gerät bleiben davon unberührt.
- Ist der Speicher auf dem Server voll, warten nur Seiten mit neuen Medien. Nach dem Freiräumen unter **Abgleich …** auf **Jetzt abgleichen** tippen.

## Eigene Hefte auf Mac und iPad abgleichen

Braucht den Kursserver ab 0.17 und auf allen Geräten dasselbe Konto.

1. Unter **Konto** oder **Kurse** anmelden. **Auf diesem Gerät angemeldet bleiben** erspart die Anmeldung beim nächsten Start.
2. In der Heftauswahl **Abgleich …** öffnen und den Schalter beim gewünschten Heft einschalten. Jedes Heft wird einzeln eingeschaltet, alle anderen bleiben nur auf diesem Gerät.
3. Auf dem anderen Gerät **Abgleich …** öffnen. Unter **Nur auf dem Server** steht das Heft bereit. Mit **Auf dieses Gerät holen** laden.

Danach gleicht die App von selbst ab, wenige Sekunden nach einer Schreibpause und etwa alle 20 Sekunden. Ohne Verbindung einfach weiterarbeiten.

- Schreiben zwei Geräte auf derselben Seite, bleiben alle Striche erhalten. Wurde genau dasselbe Objekt an beiden Orten geändert, liegt der eigene Stand als Seite **… · Stand vom iPad** daneben.
- Gelöschtes wandert auch auf den anderen Geräten ins Archiv.
- Beim Ausschalten fragt die App, ob der Abgleich nur hier endet oder das Heft auch vom Server gelöscht wird. Auf den Geräten bleibt es.
- Vor dem ersten Einschalten am Tag entsteht eine Kopie der Bibliothek als **Stand-vor-Abgleich-….json**.

**Im Browser ansehen und schreiben** · Neben einem abgeglichenen Heft auf **Browser …** tippen und **Im Browser anzeigen** einschalten. Nach der Anmeldung steht es auf dem Server unter **Meine Notizbücher**. Lehrkräfte können dort ein Passwort für dieses Heft setzen. Die App zeigt dann Adresse und QR-Code. Private Objekte und ausgeblendete Ebenen fehlen in dieser Ansicht.

Angemeldet kannst du in deinen eigenen Heften auch im Browser schreiben: mit Stift, Textmarker, Text und Radierer, dazu Rückgängig und Wiederholen. **+ Neue Seite** legt eine Seite hinter der geöffneten an. Gesichert wird von selbst, Mac und iPad holen die Änderungen beim nächsten Abgleich. Wurde dieselbe Seite inzwischen auf einem Gerät geändert, bleiben beide Änderungen. Bilder, Tabellen, Formeln und in der App formatierte Texte änderst du weiter in der App. Wer nur das Passwort eines Hefts hat, kann lesen, nicht schreiben. Voraussetzung sind Server und App ab 0.23.

## Kursnotizbuch

Ab Version 0.15 brauchen App und Kursserver denselben Stand. Zuerst den [Server aktualisieren](README.md#bestehenden-kursserver-aktualisieren), dann die Apps. Ein älterer Server verändert nichts in der Bibliothek, die App zeigt nur einen Hinweis.

Jeder Kurs steht nach der Anmeldung unter **Kurse** als eigenes Heft in der Heftliste. Der Aufbau ist auf Mac, iPad und im Browser gleich.

| Bereich | Lernende | Lehrkräfte |
|---|---|---|
| Inhaltsbibliothek | lesen | lesen und bearbeiten |
| Vorbereitung | sehen nichts davon | lesen und bearbeiten |
| Schülerhefte | nur das eigene Heft, dort schreiben | alle Hefte lesen und korrigieren |

1. **Vorbereiten** · Seiten, Abschnitte und Ordner unter **Vorbereitung** anlegen. Sie werden automatisch übertragen, sichtbar sind sie nur für Lehrkräfte des Kurses.
2. **Veröffentlichen** · In die **Inhaltsbibliothek** verschieben. Die App fragt vorher nach. Zurückverschieben nimmt die Freigabe zurück.
3. **Teilen** · Lehrkräfte sehen oben die Schaltfläche **Teilen** (Mac und iPad, auch in privaten Heften). Erst wählen, was geteilt wird: diese Seite, ihr Abschnitt, ein Ordner darüber, bei eigenen Heften das ganze Heft, oder etwas anderes aus dem Baum. Dann einen von zwei Wegen:
   **An Lernende verteilen** · Empfänger sind alle, Gruppen oder einzelne Personen, auf Wunsch mit **Frist**. Vor dem Absenden erscheint die Namensliste. Jede Person erhält eine eigene Kopie. Wer schon eine hat, bekommt nur mit **Als neue Fassung** eine weitere.
   **Mit Code zeigen** · Eigener oder zufälliger Code, Anzeigedauer, QR-Code, ohne Konto nur bis zur gewählten Zeit. Schülerhefte sind ausgeschlossen. Laufende Codes stehen unter **Kurs verwalten** mit Restzeit, **Verlängern** und **Beenden**.
   Aus einem privaten Heft entsteht zuerst eine Vorlage in **Vorbereitung**. Dieselben Befehle stehen weiter im Rechtsklickmenü.
4. **Gruppen** und die **Standardabschnitte** der Schülerhefte unter **Kurs verwalten** festlegen. Lernende sehen die Gruppen nicht.
5. **Korrigieren** · Eine Seite im Schülerheft öffnen und darauf schreiben. Die Korrektur liegt auf einer eigenen Ebene, die Arbeit darunter bleibt unverändert. Hat die Person danach weitergeschrieben, erscheint ein Hinweis auf den älteren Stand. Abgegebene Seiten mit **Rückmeldung …** zurückgeben oder abschließen.
6. **Links** · Verweise auf Seiten, Abschnitte und Ordner funktionieren auch in Kursseiten und im Browser. Beim Verteilen nennt die App Links, deren Ziel Lernende nicht öffnen können.

7. **Aufgaben** · Oben **Aufgaben** wählen. Lernende sehen, was überfällig, fällig oder zurückgegeben ist, und können eine Abgabe bis zum Beginn der Korrektur zurückziehen. Lehrkräfte sehen je Aufgabe den Stand (etwa „18 von 27 abgegeben, 3 überfällig“), die Namen und die Frist. **Korrigieren** öffnet die erste Abgabe, dann geht es mit **Vorige/Nächste Abgabe** weiter. Häufige Sätze lassen sich als **Textbausteine** speichern (nur auf diesem Gerät). Ein roter Punkt markiert Neues.
8. **Zufallswahl** · Unter **Kurs verwalten** oder in der Seitenspalte eine Person ziehen (niemand doppelt, bis alle dran waren) oder Gruppen bilden und als Kursgruppen speichern.
9. **Kurs** · Unter **Kurs verwalten** umbenennen, für ein neues Schuljahr kopieren, weitere Lehrkräfte aufnehmen, archivieren und zurückholen. Archivierte Hefte bleiben auf den Geräten und werden nicht abgeglichen. **Neues Passwort …** neben einem Namen zeigt das Startpasswort einmal.

Fristen, Zurückziehen, Neu-Punkte, Passwort und Kursverwaltung brauchen den Kursserver ab 0.19. Mit 0.18 funktionieren Verteilen und Codes weiter.

Solange du angemeldet bist, gleicht die App ungefähr alle zwölf Sekunden ab. Geladene Seiten bleiben ohne Verbindung lesbar. Wurde eine Seite an zwei Orten geändert, gilt der Stand des Servers. Der eigene bleibt als private Kopie **… · eigener Stand** erhalten.

Bearbeitbare Objekte liegen nur auf dem Gerät, auf dem eine Seite entstanden ist. Andere Geräte zeigen sie als Bild. Mit **Kopie anlegen** entsteht dort eine eigene Fassung zum Weiterschreiben.

Bisherige Kurshefte aus 0.14 werden beim ersten Abgleich übernommen. Geteilte Seiten stehen danach in der Inhaltsbibliothek. Nicht geteilte Seiten bleiben in einem Heft mit dem Zusatz **(privat)** auf dem Gerät.

## Design wechseln

Auf dem Mac öffnet die Palette rechts neben den Registerkarten die Designauswahl. Auch unter **Einstellungen → Design** stehen [Aqua Modern](Vorschau/Navigation.png), [Aqua Klassik](Vorschau/Klassik.png), [Revu](Vorschau/Revu.png) und [Kompakt](Vorschau/Kompakt.png) bereit. Kompakt lässt am meisten Platz zum Schreiben und ist auf dem iPad voreingestellt. Werkzeugrand und Design stehen dort unter **Ansicht** oben rechts. Revu verwendet dunkle Leisten und ordnet die Zeichenwerkzeuge rechts an. Im Vollbild stehen sie wieder oben. Bei wenig Platz öffnet das Symbol mit drei Punkten weitere Werkzeuge.

Im Browser ist die Auswahl bereits auf der Anmeldeseite verfügbar. Auf breiten Bildschirmen zeigt Revu die Werkzeuge rechts am Blatt. Die Auswahl wird lokal gespeichert und verändert keine Dokumente.

## Heftwechsel und Vollbild

- **Hefte** oder **⇧⌘O** öffnet die durchsuchbare Übersicht. Die Stecknadel hält häufig verwendete Hefte oben. Darunter stehen die zuletzt genutzten Hefte. Ein Klick führt zur zuletzt geöffneten Seite des jeweiligen Hefts.
- In **Kompakt** wählst du oben von links nach rechts **Notizbuch**, **Abschnitt** und **Seite**. Ordner öffnen sich als Untermenü. Dort legst du auch Neues an und benennst die Seite um.
- **Liste** ersetzt die großen Vorschauen durch eine kompakte Ansicht. **Vorschau** schaltet zurück. Ein Klick auf das aktive Heft oder **⌃⌘S** klappt die Seitenspalte ein und aus. Die Suche und der Stern neben der Suche berücksichtigen alle Hefte.
- Über die diagonalen Pfeile oben links, **Ansicht → Vollbild** oder die grüne Fenstertaste öffnest du das native Vollbild ohne Heft- und Seitenspalte. Beim Verlassen wird der vorherige Zustand wiederhergestellt. Der zusätzliche Fokusmodus mit ⇧⌘F reduziert die Werkzeugleiste.

[Heftansicht](Vorschau/Navigation.png) · [Vollbild](Vorschau/Vollbild.png)

## Navigation

**Mac** · Über die Suche im dunklen Kopfbereich oder mit ⇧⌘K findest du Seiten, Chemiesymbole, Werkzeuge und Aktionen. Die Pfeiltasten bewegen die Auswahl. Return führt den Eintrag aus, Esc schließt die Suche. ⌘K bleibt für Links reserviert. „Start“, „Einfügen“, „Zeichnen“ und „Ansicht“ sind als beschriftete Register erreichbar.

**Browser** · Oben rechts wechselt das Sonnen- oder Mondsymbol zwischen heller und dunkler Ansicht. Der Browser merkt sich die Wahl. Mit ⌘K oder Strg+K springst du in die Suche für Arbeitsstände oder Konten. [Desktop-Vorschau](Vorschau/Anmeldung.png) und [mobile Vorschau](Vorschau/Mobil.png).

## Neu in 0.6

**Speichern** · Beim Arbeiten schreibt Notizwerk nur, was sich geändert hat, in die Datei `Aenderungen.jsonl` neben `Bibliothek.json`. Beim Beenden und mit ⌘S entsteht wieder eine vollständige `Bibliothek.json`. Nach einem Absturz werden die Änderungen beim nächsten Start übernommen. Wer den Ordner von Hand kopiert, nimmt beide Dateien mit oder beendet Notizwerk vorher.

**Speicherort** · Mit ⌘, die Einstellungen öffnen. „Speicherordner wählen“ legt im gewählten Ziel einen neuen Unterordner **Notizwerk-Bibliothek** an. Notizwerk kopiert Hefte, Medien und gespeicherte Stände im Hintergrund und prüft die Kopien. Bis zum Abschluss bleibt der vorige Speicherort aktiv. Warten, bis „Kopie geprüft“ erscheint. Bestehende Bibliotheken werden nicht überschrieben. Die alte Kopie bleibt stehen. Beim Einsatz eines externen Laufwerks dieses vor dem Start verbinden. Die bisherigen Daten unter Application Support/Tafelwerk werden bei der Umbenennung weiterverwendet.

**Kursnotizbücher** · Die [Serveranleitung](Notizwerk-Server/README.md) beschreibt den lokalen Test und Docker. Nach dem Start des Servers zuerst im Browser Konten und Kurs einrichten. In der App oben **Kurse** wählen und die gleiche Adresse eintragen. Der Ablauf steht unter [Kursnotizbuch](#kursnotizbuch).

**Unterricht** · Seitenvorschau und Favoriten erleichtern den Wechsel. Notizwerk merkt sich beim Speichern auch Tabs, Ausschnitt und Zoom. Mehrfachauswahl mit ⌘G gruppieren, mit ⇧⌘G lösen. Das Menü Chemie fügt unter anderem Benzolringe und Gleichgewichtspfeile ein. Unter Export zeigt die PDF-Vorschau die Druckblätter der aktuellen Seite. Im Präsentationsbetrieb blendet „Abdunkeln“ den Inhalt im separaten Klassenfenster aus. Der Fokusmodus behält eine kompakte Werkzeugleiste.

## Direkt im Dokument arbeiten

**Seitenüberschrift.** Neue Seiten beginnen mit einem Titel und dem heutigen Datum. Auf dem Mac steht der Cursor gleich im Titel, Return beendet ihn. Auf dem iPad den Titel mit dem Finger antippen. Die Seite heißt danach wie ihr Titel, bis dahin wie das Datum. Umbenennen in der Seitenspalte ändert auch den Titel. Seiten öffnen mit 150 %, in schmalen Fenstern passend zur Breite. Danach merkt sich jede Seite ihren Ausschnitt. Abschalten: Ansicht → Papier (klassisch) oder im Menü Ansicht (Kompakt) „Überschrift mit Datum auf neuen Seiten“.

**Text.** Unter Zeichnen das Textwerkzeug wählen, auf die Seite klicken oder tippen und schreiben. Jeder Text ist ein Block. Mit dem Textwerkzeug beginnt der nächste Klick an freier Stelle gleich den nächsten Block, Esc oder „Fertig“ beendet das Schreiben. Leere Blöcke verschwinden. Änderungen werden bereits beim Tippen gesichert.

- Beim Schreiben (am Mac auch beim Überfahren) hat der Block einen feinen Rahmen. Die Leiste oben verschiebt ihn, der Griff rechts stellt die Breite ein, der Text bricht sofort neu um. Ein ausgewählter Block hat dafür den mittleren rechten Anfasser.
- Zum Formatieren Text markieren. Neben der Markierung erscheint eine kleine Leiste mit Größe, Fett, Kursiv, Unter- und Durchstreichen, Schriftfarbe, Textmarker, Aufzählung, Weblink, Format übertragen und Vorlesen, unter „…“ Absatzstil, Schriftart, Hoch- und Tiefstellen, „Formatierung löschen“ und „Block hier teilen“. Dieselben Befehle stehen oben im Menüband. Ohne Markierung gilt das Format für die nächste Eingabe. Für H₂O die 2 markieren und „Tiefgestellt“ wählen.
- In das Größenfeld lässt sich jede Größe schreiben. A− und A+ (⇧⌘, und ⇧⌘.) verkleinern oder vergrößern jeden Teil der Markierung im Verhältnis. Ein leeres Feld oder ein Strich bedeutet: gemischt.
- Ist nur ein Block ausgewählt, ohne darin zu schreiben, wirkt die Leiste auf den ganzen Block. Mehrere ausgewählte Textblöcke lassen sich dort auch zusammenführen.
- Absatzstile (Titel, Überschrift 1 bis 3, Standard, Code, Zitat) gelten für ganze Absätze. „- “ oder „1. “ am Zeilenanfang wird zur Liste, ein ⌘Z gibt die getippten Zeichen zurück. Return führt die Liste fort, auf einem leeren Punkt beendet es sie. Tab und ⇧Tab ändern den Einzug. Aufgabenkästchen lassen sich anklicken.
- Weblinks (http, https, E-Mail) auf markierten Text legen. Geöffnet werden sie mit ⌘-Klick, mit dem Hand-Werkzeug, über das Kontextmenü beim Schreiben oder „Öffnen“ im Link-Fenster. In PDF-Exporten sind Links im Text nicht anklickbar.
- Aus anderen Programmen Eingefügtes übernimmt Fett, Kursiv, Unterstreichungen und Links, aber nicht Schriftgrößen, Farben, Hintergründe oder Bilder. „Ohne Formatierung einfügen“ (⇧⌘V) übernimmt nur den Text.
- Absatz ausrichten und Zeilenabstand einstellen. „Suchen & ersetzen“ arbeitet im aktiven Textblock. Es gibt keinen automatischen seitenübergreifenden Umbruch und keinen DOCX-Editor.

**Tabellen.** „Einfügen → Tabelle“ setzt ein 3 × 3-Raster in die aktuelle Ansicht. Der Cursor steht in A1. Zum Weiterarbeiten mit dem Auswahlpfeil in eine Zelle klicken. Über „Format für“ zwischen Zelle, Zeile, Spalte und Tabelle wechseln. Schrift, Größe, Ausrichtung, Farbe, Hintergrund und Spaltenbreite im Menüband einstellen.

| Taste | Wirkung in der Tabelle |
|---|---|
| Tab | Nach rechts, am Zeilenende in die nächste Zeile, nach der letzten Zelle eine neue Zeile |
| ⇧Tab | Eine Zelle zurück |
| ⌥Tab | Rechts eine neue Spalte einfügen |
| Return | Eine Zelle tiefer, bei Bedarf neue Zeile |

„Tab am Ende → Spalte“ ergänzt in der letzten Spalte direkt eine weitere Spalte. „+ Zeile“ und „+ Spalte“ ergänzen unter bzw. rechts der aktuellen Zelle. Über „Entfernen“ löschst du die aktuelle Zeile oder Spalte. Zum Verschieben die Bearbeitung beenden und den äußeren Rand ziehen. Bei gedrehten Inhalten erscheint die direkte Bearbeitung vorübergehend aufrecht.

**Bild und PDF.** Nach der Dateiauswahl oder nach Drag-and-drop erscheint bei PDFs eine Leiste über der Tafel. „Als neue Seiten“ legt pro Blatt eine feste A4-Seite an. „Als Objekt“ fügt ein einziges verschiebbares PDF ein. Die Pfeile am ausgewählten Objekt wechseln das Blatt. Im PDF-Export erscheint nur das aktuell angezeigte Blatt dieses Objekts.

Ein Bild oder PDF-Objekt auswählen und „Beschriften“ drücken oder doppelklicken. Plus und Minus verändern die Ansicht. Stift, Marker und Radierer arbeiten auf dem Medium. Die Markierungen sind pro Blatt gespeichert und bewegen sich mit dem Objekt. „Fertig“ führt zur Auswahl zurück. Die Lupen am ausgewählten Objekt verändern seine tatsächliche Größe. Normale Tafelstriche außerhalb des Beschriftungsmodus bleiben unabhängig vom Bild. Anmerkungen teilen die Sichtbarkeit des jeweiligen Objekts.

**Bild zuschneiden** (Mac und iPad). Bild auswählen und „Zuschneiden“ drücken. An den acht Griffen den Ausschnitt wählen oder ihn als Ganzes verschieben, dann „Fertig“. Der sichtbare Teil bleibt an seiner Stelle, Beschriftungen bleiben an ihrer Stelle im Bild. Das Original bleibt erhalten: Über „Zuschneiden → Zurücksetzen → Fertig“ ist wieder das ganze Bild da. „Abbrechen“ oder Esc ändert nichts. Im PDF steht nur der Ausschnitt. Ältere Versionen von Notizwerk zeigen das ganze Bild.

**Chemie und Geometrie.** Unter „Zeichnen“ das Sechseck direkt wählen oder unter „Formen“ Dreieck, Quadrat, Fünfeck oder Sechseck auswählen. Vom Mittelpunkt nach außen ziehen. Die Richtung bestimmt die Drehung in 15°-Schritten. Ein Klick setzt eine Standardgröße. Für frei gezeichnete Vielecke „Formen → Freihand erkennen“ aktivieren und mit dem normalen Stift einen geschlossenen Umriss in einem Zug zeichnen. Die Erkennung versucht auch unregelmäßige Vierecke und gedrehte Formen nachzuvollziehen.

**Eigene Sticker.** Etwas auswählen (Striche, Formen, Text, Tabelle, Formel, Bild), dann im Menü „Sticker“ (unter Einfügen) „Auswahl als Sticker speichern …“ und einen Namen vergeben. „Eigene Sticker …“ zeigt alle mit Vorschau und Suchfeld: Antippen setzt den Sticker als Gruppe in die Mitte der Ansicht, über „…“ lässt er sich umbenennen oder löschen. Sticker liegen in Sticker.json neben der Bibliothek. Sie sind in der Sicherung enthalten, werden aber nicht zwischen Geräten abgeglichen. „Alles ersetzen“ tauscht sie gegen die der Sicherung und hebt den bisherigen Stand als Sticker-vor-Import-….json auf.

**Handschrift in Text** (Mac und iPad). Handschrift mit Lasso oder Auswahlpfeil auswählen und „In Text umwandeln“ drücken. Die Erkennung läuft auf dem Gerät (Deutsch und Englisch). Den Vorschlag prüfen und verbessern, dann „Ersetzen“ (Text in Größe und Farbe der Striche an derselben Stelle) oder „Daneben einfügen“. Ein ⌘Z macht alles rückgängig. Textmarkerstriche, gesperrte Objekte und ausgeblendete Ebenen bleiben unberührt.

## In fünf Minuten ausprobieren

1. **Bild drehen.** Klicke unter Zeichnen auf den Auswahlpfeil und dann auf das kleine Bild über dem Testton. Ziehe den blauen Kreis am oberen Rand. Halte ⇧ für Schritte von 15°. Unter „Transformieren“ kannst du eine relative Gradzahl eingeben, spiegeln oder die ursprüngliche Größe und Drehung wiederherstellen.
2. **Zeichnung verändern.** Zeichne einige Striche und umrande sie mit dem Lasso. Alternativ mit dem Pfeil von einer freien Stelle aus einen Rahmen ziehen oder mit ⇧ einzelne Objekte anklicken. Ziehe innen zum Verschieben und an einer Ecke zum proportionalen Skalieren. Bei einem einzelnen Objekt strecken die mittleren Griffe nur eine Achse. Die Mehrfachauswahl bleibt bis zum nächsten Abwählen zusammen. ⌘Z nimmt eine Änderung zurück.
3. **Audio testen.** Mit dem Auswahlpfeil auf ▶ der Audiokarte klicken. Unten erscheinen Pause, Abspielposition und Stopp. Der mitgelieferte Testton dauert zwei Sekunden. Eigene Dateien über „Einfügen → Audio“ oder per Drag-and-drop laden. „Aufnahme“ fragt beim ersten Mal nach Mikrofonzugriff. Mit der roten Stopptaste abschließen. „Verlauf“ blendet während der Aufnahme neu gezeichnete Striche zeitversetzt bei der Wiedergabe ein. Für den ersten Versuch auf einer Seite bleiben.
4. **Arbeitsblatt bearbeiten.** ⌘O öffnet den PDF-Import. „Als neue Seiten“ wählen, um jedes Originalblatt als gesperrten A4-Hintergrund einzupassen. Mit dem Stift darüber schreiben, mit dem Textwerkzeug klicken oder eine Tabelle einfügen. Mit dem Auswahlpfeil Text doppelt anklicken oder direkt in eine Tabellenzelle klicken.
5. **Ausgeben.** Oben rechts unter Export die Seite oder das ganze Heft wählen. Das normale PDF erhält soweit möglich Text und Vektorpfade. „Abgeflachtes PDF“ gibt das sichtbare Ergebnis als Bild je Seite aus. Beide Varianten lassen explizit private Objekte und ausgeblendete Ebenen weg. Audio und Anhänge sind im PDF beschriftete Karten. Weblinks sind im normalen PDF anklickbar.

## Unterricht

- **Klassenansicht** blendet private Objekte und die Navigation im Hauptfenster aus. Markiere eine Auswahl mit dem durchgestrichenen Auge als privat. Auf der Lehrkraftansicht kennzeichnet ein orangefarbener Rahmen solche Objekte. Bei der Probestunde ist die Lösung privat.
- **Ansicht → Präsentieren** oder ⇧⌘P öffnet ein separates Klassenfenster. Nur dieses Fenster auf den erweiterten Bildschirm legen oder in der Konferenz teilen. Prüfe vor der Stunde, welches Fenster tatsächlich zu sehen ist. Bei Spiegelung des ganzen Bildschirms kann auch die Lehrkraftansicht erscheinen. Der Timer bleibt im Hauptfenster.
- **Ebenen** erreichst du über „Notizen“ rechts neben den Registerkarten. Wähle die aktive Ebene oder verschiebe eine Auswahl. Ein gefüllter Punkt kennzeichnet sichtbare Ebenen. Die Ebene „Lösungen“ ist nicht automatisch privat. Vertrauliche Informationen immer explizit privat markieren. Gesperrte Elemente über das Ebenenmenü wieder entsperren.
- **Datenschutz.** Das Übermalen eines Textes entfernt diesen im normalen PDF nicht. Für solche Fälle eine abgeflachte Kopie erzeugen und jede Seite prüfen. Kommentare, Titel, Mediennamen und versehentlich öffentlich gezeichnete Inhalte ebenfalls kontrollieren. Eine Bibliothekssicherung enthält private Inhalte und alle Medien. Sie ist kein Schülerhandout.
- **Vor der nächsten Klasse** die Seite per Rechtsklick duplizieren oder über Ansicht eine Vorlage speichern. Unter Radierer lassen sich bestimmte Inhaltstypen pro Seite oder Heft entfernen. „Rückgängig“ im Hinweis oder ⌘Z stellt sie wieder her.
- **Vorlesen** (⌥⌘L) liest nur, was du wählst: markierten Text, das Textfeld oder die Tabellenzelle, die du gerade bearbeitest, ausgewählte Objekte oder, ohne Auswahl, einen aufgezogenen Bereich, auch aus PDF, Bild und Handschrift. Die ganze Seite nur über **Ganze Seite vorlesen**. Pause, Stopp und Tempo stehen in der kleinen Leiste; Formeln werden übersprungen, in der Klassenansicht auch Privates.
- **Texterkennung** steht unter Ansicht. Die lokale Erkennung verarbeitet die Auswahl oder die Seite und öffnet einen Korrekturdialog. Handschrift und Formeln bitte prüfen. Lernkarten werden pro Heft von Hand erstellt.
- **Links und Video.** Unter Einfügen eine vollständige Adresse hinterlegen. Ein Doppelklick mit dem Auswahlpfeil öffnet YouTube in einer separaten, temporären WebKit-Ansicht. Erst dabei wird eine Verbindung zu YouTube hergestellt. Bei gesperrter Einbettung die Browser-Schaltfläche verwenden. Andere Weblinks öffnen extern. Die App-Oberfläche und die Leinwand sind nativ.

## Stift, Papier und Navigation

- „Stift“ neben der Palette öffnet Glättung, Breiten in mm, Farbübergang, optionale Formerkennung und Grafiktablettdruck. Unter Favoriten eigene Kombinationen sichern. Der Druck wirkt bei unterstützten Tablett-Ereignissen auf den normalen einfarbigen Stift. Der Schalter „Formen erkennen“ versucht Linien, Rechtecke und Ellipsen nach dem Abheben zu erkennen.
- Zum nachträglichen Glätten erst den Stift einstellen, dann die Striche auswählen und „Anordnen → Nur Glättung anwenden“ nutzen. Beim Teilradieren entstehen eigenständige Strichsegmente. Druck, Körnung, Muster und Verjüngung bleiben erhalten. Farbverläufe beginnen je Segment neu.
- Die freie Tafel wächst in alle Richtungen. Mit der Hand oder Leertaste und Ziehen bewegen. Trackpad-Geste oder ⌘ und Scrollen ändern den Zoom. Über ⌘0 findest du den gesamten Inhalt wieder. Der Knopf **Ansicht zentrieren** unten rechts führt zur Standardansicht zurück. Von dort geht es nach oben oder links erst weiter, wenn du zweimal in diese Richtung wischst oder ziehst. Beim Verschieben von Objekten läuft die Ansicht von selbst mit. Mit „Platz einfügen“ senkrecht ziehen. Objekte unterhalb des Startpunkts wandern mit.
- Auf der freien Tafel erzeugt das Druckersymbol per Klick A4-Hochformatrahmen. Mit dem Pfeil am Rand verschieben. Sobald Rahmen vorhanden sind, werden nur deren Ausschnitte exportiert. Ohne Rahmen wird die freie Tafel auf ein Blatt eingepasst. Bei sehr großen Tafeln zusätzliche Rahmen setzen.
- Auf festen A4-Seiten können Objekte am Rand abgeschnitten werden. Mit „Endlos“ findest du den Außenbereich wieder. Ein Wechsel des Papierformats ordnet die Inhalte nicht automatisch neu an.
- Die Stecknadel legt Seitentabs für die laufende Sitzung an. Vorige und nächste Seite behalten Zoom und Position. Im Kontextmenü der Seite findest du Verschieben, Umbenennen, Duplizieren und Löschen. Gelöschte Seiten unter Ansicht → Papierkorb wiederherstellen. Seitenversionen sind manuelle Schnappschüsse und werden als Kopie geöffnet.

| Taste | Funktion |
|---|---|
| V / B / M / E | Auswahl, Stift, Textmarker, Radierer |
| T / H / L | Text, Hand, Laser |
| ⌘C / ⌘X / ⌘V | Objekte innerhalb der App kopieren, ausschneiden, einsetzen |
| ⌘D / Rücktaste | Auswahl duplizieren oder löschen |
| ⌘Z / ⇧⌘Z | Rückgängig oder Wiederholen |
| ⌘N / ⌘O / ⌘I / ⌘E | Neue Seite, PDF laden, Bild laden, PDF ausgeben |
| ⌥⌘← / ⌥⌘→ | Seitenwechsel im Heft |

Für die Werkzeugtasten zuerst auf die Zeichenfläche klicken. Bei schmalem Fenster ist das Menüband seitlich scrollbar.

## Speichern und Grenzen

Notizwerk speichert standardmäßig unter ~/Library/Application Support/Tafelwerk. Beim ersten Öffnen einer bestehenden Bibliothek mit dieser Version wird der bisherige Datenstand einmal als Stand-vor-0.6.json im selben Ordner kopiert. Die Bibliothek liegt in Bibliothek.json, die Originaldateien im Unterordner Medien. ⌘S speichert sofort. Warte vor dem Beenden auf „Gesichert“. Über Export → Alle Notizbücher sichern entsteht eine Datei „Notizwerk-Datum.notizwerk“ (ohne Passwort). „Sicherung laden“ öffnet sie oder einen alten Sicherungsordner und fragt: „Als Kopie hinzufügen“ ergänzt die aktiven Seiten und Lernkarten, „Alles ersetzen“ holt deine privaten Notizbücher samt Vorlagen, Versionen und Archiv zurück. Kursnotizbücher bleiben dabei, der bisherige Stand liegt als Stand-vor-Import-….json im Speicherordner. Medien können auch nach Entfernen einer Seite im lokalen Ordner verbleiben.

Die vorliegende Version ist für einen begleiteten Pilotversuch gedacht. Für wichtige Stunden Originalunterlagen und ein zusätzliches PDF bereithalten. Es gibt keine verschlüsselte Bibliothek und keinen garantierten Schutz vor Bildschirmspiegelung. Die App ist lokal signiert und nicht für die öffentliche Verteilung notarisiert.

### Was geprüft ist

- 0.6 wurde mit temporären Bibliotheken und Testkonten geprüft. Die Tests decken den Wechsel des Speicherorts während einer Änderung, Swift-Server-Austausch, Rollentrennung, Abgabe, Rückgabe, Versionskonflikte, Neustart, Webformulare im simulierten Browser und eine Datenbanksicherung ab. Der Docker-Start und die Installation mit lokaler Testdomain wurden auf GitHub geprüft. Der Navigationstest umfasst 100 Hefte und 1.000 Seiten. Die Vollbildumschaltung wurde im Testfenster mit simulierten macOS-Fensterereignissen geprüft. Ein Praxistest mit einem Stift im Browser steht noch aus.

- 0.5 wurde mit einer getrennten Testbibliothek geprüft. Im Fenster wurden Tab, ⌥Tab, Zellformatierung, Tiefstellung, Nummerierung, Listenfortsetzung, erneutes Bearbeiten und PDF-Blattwechsel getestet. Automatische Tests prüfen zusätzlich Speicherung, Export, am Objekt befestigte Striche und 80 synthetische Vielecke mit unterschiedlichen Winkeln und leichtem Zittern. Die Erkennung echter Handschrift kann abweichen.

- Automatische Tests mit PNG, WAV, zwei PDF-Seiten, Hoch- und Querformat, Textsuche im Export, ausgeblendeten Inhalten, abgeflachtem PDF, Link, Wiederöffnen und Sicherungskopie.
- Modelltests für Gruppenrotation, Skalierung, Treffererkennung, geteilten Strich, Ebenen, Versionen und Papierkorb. Die gemeinsame Drehung um 37° wurde im gerenderten PDF zusätzlich visuell geprüft.
- Im laufenden Fenster wurden Werkzeugleisten, Probestunde, Bildauswahl, Drehbefehl, Griffinteraktion, Undo, Wiedergabestatus, Klassenansicht und Neustart geprüft. Die App meldete Wiedergabe. Die Tonausgabe wurde nicht akustisch abgehört.
- Noch offen sind Tests mit echtem Grafiktablett, Mikrofon, externem Beamer, Onlinevideo, OCR-Qualität, großen Unterrichtsbibliotheken und längerem Dauereinsatz.
