# Notizwerk · Produkt- und Entwicklungsplan

**Stand 0.6.** Der native Mac-Editor arbeitet lokal. Für Kursaufgaben gibt es zusätzlich eine Browseroberfläche und einen selbst gehosteten Kursdienst. Abschnittsverteilung und manueller Abgleich sind im Pilot enthalten. Nächste Schritte sind der Test auf einem getrennten Docker-Host mit Testdaten, Last- und Wiederherstellungsprüfungen und der verlustfreie Abgleich editierbarer Dokumentobjekte. iPad und Android bleiben spätere Ausbaustufen. Die folgenden Szenarien beschreiben das Zielbild.

**Empfehlung:** Zwei native Editoren für iPadOS und macOS teilen sich ein Dokumentmodell in Swift und eine Zeichenfläche mit Metal. SwiftUI organisiert die App. Ein späterer Android-Viewer liest veröffentlichte Kopien. Die erste technische Probe muss drei Dinge gleichzeitig zeigen: gutes Schreiben, flüssiges Navigieren und maßhaltigen Druck.

## 1 · Eine Unterrichtsstunde als Abnahmetest

**Vorbereiten am Mac.** In „Chemie → Säuren und Basen“ ein zweiseitiges A4-Arbeitsblatt importieren. Die PDF-Seiten bleiben als gesperrte Originale erhalten. Ein Foto des Versuchs danebenlegen, eine Tabelle für Messwerte einfügen und die Lösung auf eine private Ebene schreiben. Eine leere Kopie für die Parallelklasse sichern. Vor dem Raumwechsel zeigt „Auf dem iPad verfügbar“ nur dann Erfolg an, wenn das iPad den vollständigen Empfang bestätigt hat.

**Unterrichten am iPad.** Ohne WLAN öffnen. Der Beamer zeigt die Aufgabe, auf dem iPad stehen zusätzlich Hinweise und Zeitplanung. Mit dem Pencil eine pH-Kurve zeichnen, mit zwei Fingern zur freien Fläche wechseln und einen Schülerbeitrag ergänzen. Mit dem Lasso die Kurve samt Beschriftung ins zweite Blatt kopieren. Eine Lösung bewusst für die Klasse freigeben. Mit einem Tipp zur vorherigen Ansicht zurückkehren.

**Nachbereiten.** Die beiden Arbeitsblätter und einen dritten Ausschnitt der Diskussion als PDF ausgeben. Vorschau zeigt Seitenfolge, Anschnitte und fehlende Medien. Das Schüler-PDF enthält keine privaten Hinweise. Über das Teilen-Menü im bestehenden Notion-Ablauf bei der jeweiligen Stunde ablegen. Die bearbeitbare Fassung bleibt im Notizbuch.

## 2 · Was ich in OneNote auf dem Mac geprüft habe

Geprüft wurden die sichtbare Navigation und die vier Menübänder der laufenden App. Das ist eine Bestandsaufnahme der Bedienelemente. Untermenüs, Kontofunktionen, Windows und iPad wurden nicht vollständig getestet. Die rechte Spalte beschreibt die geplante Umsetzung. P steht für den Unterrichtspiloten, V für die erste vollständige Version, A für spätere Erweiterungen.

| Bereich | Am Mac sichtbar | Übernahme und Ausbau |
|---|---|---|
| Navigation | Notizbücher, Abschnitte, Seiten, Sortieren, Suche, aktuelle Notizen, Listen ausblenden | P Hierarchie, Schnellnotiz, Sortieren, Suche, Favoriten, Verlauf. V Abschnittsgruppen, Unterseiten, interne Sprungziele, Rückverweise |
| Start | Schrift, Größe, fett, kursiv, unterstrichen, durchgestrichen, hoch/tief, Farbe, Hervorhebung, Listen, Einzüge, Ausrichtung, Format übertragen und löschen | P freie Textfelder, Grundformatierung inklusive H₂O und Ca²⁺. V vollständige Absatzformate, Überschriften 1–6, Zitat, Code, Rechtschreibung, Suchen und Ersetzen |
| Kategorien | Aufgaben, Wichtig, Frage, später, Definition, Diktieren | V eigene Tags, abhakbare Aufgaben, Filter über Hefte hinweg, Systemdiktat |
| Einfügen | Tabelle, Datei, Ausdruck, Bild, Screenshot, Link, Gleichung, Datum und Uhrzeit | P Bild, Zwischenablage, Link, PDF. V Anhänge, Tabellen mit Zeilen und Spalten, bearbeitbare Formeln mit Quelltext, Zeitstempel, Bildschirmfotos per Systemfunktion |
| Formen | Linien, Pfeile, Winkelverbinder, Polygone, Oval, Koordinatenachsen | P Grundformen und Pfeile. V magnetische Verbinder, veränderbare Achsen, Lineal, Winkelmesser, gestrichelte Linien |
| Weitere Inhalte | Audioaufnahme, Besprechungsdetails, Aufkleber | V Audio und eigene Stickerbibliothek. A Kalenderbezug nach Freigabe |
| Zeichnen | Textmodus, Lasso, Platz einfügen, Radierer, Stift, Marker, Textmarker, Farben und Breiten von 0,25 bis 1 mm im sichtbaren Bereich | P Lasso, Stifte, Strichradierer, frei wählbare Breite, Glättung. V Teilradierer, Platz schaffen, eigene Pinsel und Verläufe |
| Ansicht | Neues Fenster, Hintergrund, Zoom, Seitenbreite, Papierfarbe und -vorlage, Titel und Autoren ausblenden | P Zoom, Papier, Fokusmodus. V mehrere Fenster, geteilte Ansicht, Autoren und Druckvorschau |
| Verwaltung | Seitenversionen, gelöschte Notizen, Kennwortschutz, Freigeben, Rückgängig und Wiederholen | P Undo/Redo, Papierkorb, lokale Sicherung und Teilen. V Versionsvergleich und Wiederherstellung. A separate geschützte Bereiche und Zusammenarbeit |
| Lesen | Plastischer Reader, Übersetzen, Barrierefreiheit prüfen, Liveuntertitel | P Tastatur, Kontrast, VoiceOver für Werkzeuge und Objekte. V Vorlesen, Lesefokus, Alternativtexte, Lesereihenfolge. A Übersetzen und Liveuntertitel nach Geräteprüfung |

Microsoft dokumentiert den [PDF-Export der aktuellen Mac-Seite](https://support.microsoft.com/en-us/onenote/onenote-for-mac-help-and-learning/export-notes-as-a-pdf-file-in-onenote-for-mac). Die folgenden Druckrahmen, der Pinsel-Editor und die Unterrichtsansicht sind eigene Produktvorschläge.

## 3 · Leinwand und Papier

Beim Anlegen stehen **Freie Leinwand**, **DIN A4** und **PDF kommentieren** gleichwertig nebeneinander. Alle drei verwenden dieselben Objekte. Für eine Seite kann man später die Arbeitsweise wechseln.

- **Freie Leinwand.** In alle Richtungen wachsen, auch links und oberhalb des Ursprungs. Minikarte, benannte Lesezeichen, Zoom auf Auswahl, zurück zur letzten Position und „Alles zeigen“. Entfernte Einzelstriche in der Übersicht markieren.
- **A4-Heft.** 210 × 297 mm oder quer, Seiten untereinander oder nebeneinander. Blätter anfügen, einsortieren, duplizieren und drehen. Im strikten Modus begrenzt die Blattkante die Eingabe. Ein Randindikator und „Blatt anfügen“ verhindern unbemerkten Verlust. In der freien Ansicht bleibt der Außenbereich beschreibbar.
- **Druckrahmen.** Auf einer freien Tafel beliebig viele nummerierte A4-Rechtecke setzen. Ein Rahmen bestimmt Ausschnitt, Maßstab, Orientierung und Reihenfolge. Im Menü ausdrücklich zwischen „Ausschnitt verschieben“ und „Blatt mit Inhalt bewegen“ wählen. Überlappungen in der Vorschau kennzeichnen. Beim Wechsel in die Heftansicht bleiben externe Objekte erhalten und über einen Zähler erreichbar.
- **Papier.** Blanko, Linien, Punkte, Karos mit Abstand in mm, Millimeterpapier, Koordinatensystem, dunkle Tafel und eigene PDF-Vorlagen. Papier und Hilfslinien getrennt druckbar. Bildschirm-Dunkelmodus verändert keine gespeicherten Farben.
- **Platz schaffen.** Horizontale Trennlinie ziehen, Vorschau zeigt betroffene Objekte. Gruppen bleiben zusammen, gesperrte Hintergründe bleiben stehen. Bei einem Schnitt durch Inhalt vor dem Verschieben die Zuordnung wählen. Eine Aktion macht alles rückgängig.

### Bedienentwurf

    Mac      [Zurück] [Heft / Abschnitt / Seite]       [Präsentieren] [Teilen]
             [Abschnitte] [Seiten]  | Tafel mit A4-Rahmen | [Eigenschaften]
                                    | 01   02    Skizzen  | [Ebenen / Druck]

    iPad     [Bibliothek]  [Seitenname]         [Zurück] [Beamer] […]
             ┌───────────────────────────────────────────────────┐
             │       fast bildschirmfüllende Schreibfläche       │
             └───────────────────────────────────────────────────┘
             [Stift 1] [2] [3] [Marker] [Radierer] [Lasso] [+] [↶]

Auf dem iPad lässt sich die Leiste links, rechts oder oben andocken. Ein Tipp wählt den Stift, der zweite öffnet die Feinsteuerung mit Testfeld. Im linken Handmodus liegt die Palette außerhalb des Handballens. Zwei Finger verschieben und zoomen. Fingerzeichnen ist optional. Doppeltipp, Drücken und Hover werden auf unterstützter Hardware frei belegt. Alle Aktionen sind über sichtbare Schalter erreichbar.

Am Mac sind Menüleiste, Kontextmenüs, Drag-and-drop, Trackpad und Tastatur gleichwertig. Leertaste bewegt die Leinwand, B schreibt, E radiert, L wählt aus. Im Textfeld bleiben Buchstaben normale Texteingabe. Mehrere Fenster dürfen dasselbe Dokument zeigen. Ein Grafiktablett liefert, soweit verfügbar, Druck und Neigung. Maus und Trackpad nutzen feste oder geschwindigkeitsabhängige Breite. Pencil-Eingabe auf dem iPad und Tabletteingabe am Mac separat testen.

## 4 · Handschrift und Zeichnen

| Werkzeug | Verhalten |
|---|---|
| Fineliner, Kugelschreiber, Füller | konstante Breite, Druckkurve oder kalligrafische Spitze. Breite in mm speichern |
| Bleistift, Kreide, Pinsel | Neigung für Schraffur, Körnung, Deckkraft, Spitzenform, Abstände und Auslaufen. Texturen nur bei Bedarf laden |
| Marker und Textmarker | deckend oder transparent. Ein durchgehender Textmarkerstrich verdunkelt sich an Kreuzungen nicht selbst. Zweiter Strich darf abdunkeln |
| Radierer | ganze Striche, Teilstücke oder nur Textmarker. Optional nach dem Abheben zum letzten Stift zurück |
| Lasso und Rechteck | nach Objekttyp und Ebene filtern, verschieben, skalieren, drehen, duplizieren, umfärben, gruppieren, ausrichten, nach vorne/hinten, sperren |
| Geometrie | zum Begradigen halten, Vorschau bestätigen oder abbrechen. Kreise, Linien, Pfeile, Winkel und Polygone nachträglich an Griffen bearbeiten |
| Unterricht | flüchtiger Laserpointer, Spotlight, Abdeckungen, schrittweises Aufdecken, Timer und einblendbare Werkzeugfavoriten |

**Glättung.** Eigener Schalter pro Stift plus Stärke 0–100. Ausschalten bewahrt den zuletzt gewählten Wert. 0 umgeht die räumliche Filterung vollständig. Die Kantenglättung der Darstellung bleibt separat. Als Startwerte 15 für schnelle Mitschrift, 35 für ruhige Schrift und 70 für Diagramme testen. Diese Werte sind Vorschläge. In der erweiterten Ansicht lassen sich Druckglättung und maximale Nachlaufstrecke getrennt regeln.

**Verarbeitung.** Echte Messpunkte mit Zeit, Position, Druck und Neigung sammeln. Einen adaptiven Tiefpass als erste Variante gegen eine ungefilterte Spur testen. Bei schnellen Bewegungen weniger bremsen, scharfe Richtungswechsel, Punkte und Enden erhalten. Voraussagen nur als ersetzbare Vorschau zeichnen. Nachgelieferte Messwerte einarbeiten. Rohspur und fertige Kurve mit Verfahrensversion speichern. Späteres Glätten einer Auswahl erzeugt eine rückgängig machbare Änderung. Tests mit i-Punkten, Brüchen, Indizes, schnellen Schleifen und spitzen Dreiecken.

**Eigene Stifte.** Vorlagen duplizieren, benennen, ordnen, exportieren und zurücksetzen. Druckkurve, Mindest- und Maximalbreite, Winkel, Textur, Deckkraft, Glättung und Farbe im Testfeld ausprobieren. Gespeicherte Striche behalten ihre ursprüngliche Stilversion. Inspiration für die getrennten Regler liefern [Procreates Pinseleinstellungen](https://help.procreate.com/procreate/handbook/brushes/brush-studio-settings) und für die Werkzeuganordnung die [Goodnotes-Werkzeugleiste](https://support.goodnotes.com/hc/en-us/articles/14028970030351-Goodnotes-Updates-Upcoming-Improvements).

**Farbe.** Farbrad, Pipette, HEX/RGB, Transparenz, zuletzt benutzt und Paletten pro Fach. Verlauf mit beliebig verschiebbaren Farbstopps entlang der Strichlänge, linear über eine Auswahl oder radial in Formen. Beim Schreiben zunächst feste Wiederholungslänge, optional nach Abheben über die ganze Länge verteilen. Beim Teilradieren die ursprünglichen Verlaufspositionen erhalten. Druckvorschau in sRGB und Graustufen.

## 5 · Interaktive Inhalte

Jedes Objekt hat Position, Größe, Drehung, Ebene, Sichtbarkeit und eine stabile ID. Die Seite bietet zwei klare Zustände. Im Schreibmodus kann man über das Standbild eines Mediums zeichnen. Im Wiedergabemodus bedient man den Player. Ein Hinweis vor dem Start zeigt, wenn Anmerkungen dafür vorübergehend ausgeblendet werden.

| Inhalt | Einfügen und Bearbeiten | Offline und Weitergabe |
|---|---|---|
| Bilder | Fotos, Dateien, Kamera, Scan, Zwischenablage, Drag-and-drop. Beschneiden, drehen, freistellen, beschriften, als Hintergrund fixieren | Standardmäßig lokale Kopie. Für Schüler nur sichtbaren Ausschnitt ohne Original-Metadaten ausgeben |
| PDF | Original als Anhang oder Seiten als gesperrte Hintergründe. Miniaturen, Seitenwahl, Drehen, Textsuche, Markieren und Randnotizen | Original unverändert halten, Anmerkungen getrennt speichern. Kopplung an Seitenkoordinaten bleibt beim Bewegen erhalten |
| Audio | Datei importieren oder auf ausdrücklichen Start aufnehmen. Pause, sichtbare Aufnahmeanzeige, Wellenform, Zeitmarken, Geschwindigkeit, optional Striche zeitlich zuordnen | Lokal abspielbar. Aufnahme standardmäßig von Schülerexporten ausschließen. PDF erhält eine beschriftete Karte |
| Lokales Video | Datei mit Standbild, Startzeit, Untertiteln und Vollbild über AVFoundation/AVKit | Offline nach vollständigem Import. Für PDF Standbild und Titel, auf Wunsch freigegebener Link |
| YouTube | URL einfügen, ID und Startzeit übernehmen. Erst nach Tipp offiziellen Player in isolierter WKWebView laden. Keine verdeckenden Bedienelemente über dem laufenden Player | Offline neutrale Karte. Bei gesperrter Einbettung extern öffnen. PDF mit anklickbarem Link, optional QR-Code. Kein Videodownload |
| Text, Tabellen und Formeln | frei positionierbare Textblöcke mit automatischer Höhe, Spaltenbreiten, Zellformaten, Formelquelle, Symbolleiste für Reaktionspfeile und Indizes | Text möglichst durchsuchbar. Bei fehlenden Schriften Layoutwarnung und portable Vorschau |
| Dateien und Links | lokale Kopie oder ausdrücklich gewählte Referenz. Sprung zu Seite, Ausschnitt oder Objekt. Defekte Referenzen neu verbinden | Im Schülerpaket nur ausgewählte Anlagen. Interne Ziele außerhalb der Auswahl entfernen oder als Text ausgeben |

**YouTube-Entscheidung.** Die App selbst bleibt nativ. Eine eingebettete YouTube-Wiedergabe nutzt Webtechnik innerhalb des Players. Vor Freigabe die [Vorgaben für eingebettete Player](https://developers.google.com/youtube/terms/required-minimum-functionality) einschließlich Client-Identifikation, Referer und Mindestgröße auf beiden Systemen prüfen. Ein Schalter „Externe Inhalte nur im Browser öffnen“ verhindert auch das automatische Laden von Vorschaubildern. Falls jede Webansicht ausgeschlossen ist, bleibt diese Einstellung fest aktiv.

## 6 · Präsentation und Ausgabe

**Drei getrennte Ansichten** nutzen dieselben Inhalte. Die Lehrkraft sieht alle Ebenen. Eine separate Ausgabe für den externen Bildschirm zeigt ausschließlich freigegebene Inhalte, wahlweise mitlaufend oder auf einem Ausschnitt gehalten. Die Schülerfassung entsteht aus einer eigenen Auswahl. „Im Unterricht zeigen“ ändert die dauerhafte Freigabe für das Handout nicht. Bei reiner Bildschirmspiegelung kann die App private Inhalte nicht auf nur einem Display verstecken. Deshalb im sicheren Präsentationsmodus beide Ansichten bereinigen. Verbindung trennen, wiederherstellen und App-Wechsel testen.

**PDF-Dialog.** Auswahl, aktueller Ausschnitt, nummerierte Rahmen, einzelne Seiten, Abschnitt oder ganzes Heft. Freie Flächen wahlweise auf ein Blatt skalieren, in A4-Kacheln mit Überlappung aufteilen oder von Hand rahmen. Anzeige von Seitenzahl, Skalierung, Druckrand, überstehenden Objekten, leeren Blättern und sehr kleinen Beschriftungen. Vor dem Export Seiten verschieben und ausschließen. Kein stilles Abschneiden.

**Geometrie.** Intern in Millimetern rechnen. Für PDF mit 72 / 25,4 multiplizieren. Eine A4-MediaBox misst etwa 595,276 × 841,890 Punkte. Bei 10 mm Rand bleiben 190 × 277 mm. Eine 380 × 277 mm große Tafel belegt ohne Überlappung genau zwei Hochformatseiten im Maßstab 1:1. Koordinaten zunächst auf den jeweiligen Rahmen beziehen, dann skalieren, an der Druckfläche beschneiden und die Y-Achse passend zum Zielsystem ausrichten. Bei importierten PDFs Rotation und CropBox berücksichtigen.

**Qualität.** Normale Tinte als gefüllte Vektorpfade, Text als Text und Formen als Vektoren ausgeben. Für Körnung und komplexe Verläufe nur die betroffenen Bereiche in passender Auflösung rendern. Pro Seite arbeiten, Fortschritt und Abbruch anbieten. Statische PDF, PNG-Ausschnitt, bearbeitbares Archiv und interaktives Lesepaket getrennt benennen.

**Vertraulichkeit.** Schülerausgabe aus einer Positivliste neu aufbauen. Keine verborgenen Ebenen, Rohspuren, Versionsdaten, privaten Links, Suchindizes oder Originalanhänge übernehmen. Eine Abdeckung allein entfernt die Lösung im PDF nicht. Bei verdeckten Teilen des Original-PDFs den bereinigten sichtbaren Bereich als Bild ausgeben und die Einschränkung der Textsuche anzeigen. Vor Freigabe auf extrahierbaren Text, Bilder, Metadaten und Anhänge prüfen.

## 7 · Technische Entscheidung

| Ansatz | Vorteil | Aufwand und Entscheidung |
|---|---|---|
| SwiftUI mit PencilKit als Haupteditor | schneller Vergleich für natürliches Schreibgefühl, Systemwerkzeuge | Eine [eigene Werkzeugschaltfläche](https://developer.apple.com/documentation/pencilkit/pktoolpickercustomitem) löst die Berechnung eigener Strichformen und Verläufe noch nicht. Als Vergleich im Prototyp einsetzen |
| SwiftUI mit Swift und Metal | ein gemeinsamer Zeichenkern, Kontrolle über Daten, Glättung, Kacheln und Export | Mehr Aufwand für Radierer, Lasso, Text und Gesten. Empfohlener Produktweg |
| SwiftUI mit Rust-Kern | plattformübergreifende Geometrie und Dateiverarbeitung möglich | Zusätzliche Schnittstellen, Builds und Tests. Erst erwägen, wenn der Viewer dieselbe komplexe Geometrie braucht oder Messungen einen konkreten Engpass zeigen |

SwiftUI und Rust übernehmen unterschiedliche Aufgaben. Die Wahl der Oberfläche entscheidet nicht über die Sprache des Zeichenkerns. Für zwei Apple-Editoren lohnt zuerst eine gemeinsame Swift-Implementierung. Eine spätere Rust-Bibliothek könnte kompakte Punktpuffer stapelweise verarbeiten. Einen Sprachwechsel erst nach Vergleich mit optimiertem Swift auf identischen Testdaten beschließen.

### Bausteine und Grenzen

1. **Oberfläche.** Zwei App-Ziele mit gemeinsamen Swift Packages. SwiftUI für Navigation, Paletten, Einstellungen und Dialoge. UIKit auf dem iPad und AppKit auf dem Mac für Eingabe, Fokus, Textbearbeitung und Fenster. Die App-Oberfläche erhält Änderungen an Auswahl und Dokumentstatus, keine Aktualisierung pro Messpunkt.
2. **Eingabe.** iPad erfasst [gebündelte Messpunkte](https://developer.apple.com/documentation/uikit/getting-high-fidelity-input-with-coalesced-touches) und [vorhergesagte Positionen](https://developer.apple.com/documentation/uikit/minimizing-latency-with-predicted-touches) getrennt. Mac übersetzt [Tablett-Ereignisse](https://developer.apple.com/documentation/appkit/nsevent/tilt). Beide liefern dieselbe Punktstruktur. Fähigkeiten zur Laufzeit abfragen.
3. **Zeichenkern.** Unabhängig von der Oberfläche aus Punktfolgen Kurven, variable Konturen, Trefferflächen und Begrenzungsrechtecke erzeugen. Vorschau, Export und Lasso verwenden dieselbe finale Geometrie. Beim Radieren ursprüngliche Striche durch Teilstücke mit neuen IDs ersetzen und die Operation als Einheit speichern.
4. **Darstellung.** Gemeinsame [MetalKit-Ansicht](https://developer.apple.com/documentation/metal/using-metal-to-draw-a-view%27s-contents). Aktuelle Tinte separat über dem zwischengespeicherten Hintergrund zeichnen. Nur berührte Kacheln neu erzeugen. Während des Zoomens gröbere Vorschauen zeigen, danach nachschärfen. TextKit für aktive Textfelder, PDFKit für Import und Seitennavigation, Core Graphics für Druck.
5. **Große Flächen.** Weltpositionen als 64-Bit-Kachelindizes plus lokale Double-Koordinaten. Vor Übergabe an die GPU Kameraursprung abziehen. Räumlicher Index für sichtbare Elemente und Auswahl. Lange Striche segmentweise indizieren. Leere Flächen verbrauchen keine Bildkacheln. Begrenzter Cache mit Verdrängung nach Nutzung, Größenstufen für Bilder, Vorschauen für inaktive Player. Extremes Herauszoomen benutzt Übersichten.
6. **Speicherung.** Lokale SQLite-Datenbank je Bibliothek, Mediendateien separat nach Inhaltskennung. Objekte, Ebenen, Rahmen, Stile, Operationen und Versionsstände getrennt halten. Pro abgeschlossenem Befehl transaktional sichern, lange Striche zwischenspeichern. Datei zunächst temporär vollständig schreiben, dann referenzieren. Bei vollem Speicher sichtbar warnen. Index und Vorschaubilder müssen neu erzeugbar sein.
7. **Suche.** Titel, Text, Tags und Anhänge offline indizieren. Später Bilder und Scans lokal erkennen. Handschrifterkennung separat mit deutschen Fachbegriffen und Formeln testen. Treffer springen zur Stelle. Erkannter Text bleibt korrigierbar und ersetzt keine Handschrift.
8. **Austausch.** Versioniertes Archiv mit Manifest, Seitenobjekten, Stilen, Strichdaten, Medien und Vorschauen. Beim Import Version und Vollständigkeit prüfen, unbekannte Objekte erhalten. Migration auf einer Kopie testen. OneNote-Bestand zuerst über PDF plus Originalanhänge übernehmen. Dabei gehen bearbeitbare OneNote-Strukturen verloren. Direkte Migration separat mit einem repräsentativen Testheft prüfen.

### Gerätewechsel und Android

Die App startet ohne Konto. Zuerst manueller Archivtransfer über Dateien oder AirDrop. Für die erste vollständige Version optional privater iCloud-Abgleich über [CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-4b4w9). Lokale Änderungen in einer dauerhaften Warteschlange speichern. Pro Objekt synchronisieren, Medien separat laden. Unabhängige Striche zusammenführen. Gleichzeitige Textänderungen oder Löschen gegen Bearbeiten als wiederherstellbare Varianten zeigen. Löschmarken verhindern das Wiederauftauchen entfernter Objekte. Keine laufende SQLite-Datei zwischen Geräten ersetzen.

Ein Heft lässt sich vollständig offline vorhalten. „Lokal gespeichert“, „hochgeladen“ und „auf anderem Gerät vollständig angekommen“ getrennt anzeigen. Letzteres setzt eine Empfangsbestätigung der Gegenstelle voraus. Bei ausgeschaltetem iCloud-Zugang bleibt der manuelle Weg erhalten. Regelmäßige, getrennt wiederherstellbare Sicherungen vorsehen.

Android erhält später einen nativen Kotlin-/Compose-Viewer. Bereits ab dem Piloten ein versioniertes Lesepaket mit Inhaltsverzeichnis, Rahmen, Textpositionen, fertigen Pfaden oder Kacheln, PDF-Vorschau und freigegebenen Medien testen. Öffnen über Dateiauswahl, Blättern, Zoomen, Suchen, Links und Wiedergabe. Kein Bearbeiten, kein Apple-Konto erforderlich. Bei unbekanntem Format auf PDF zurückfallen. Eine schreibgeschützte Oberfläche verhindert keine Kopien.

## 8 · Umsetzung in überprüfbaren Etappen

Grobe Aufwandsspannen für eine erfahrene Vollzeitkraft mit Apple- und Grafikkenntnissen, vorhandenen Testgeräten und regelmäßigen Unterrichtstests. Es sind Planungsannahmen. Nach dem ersten Versuch neu schätzen. Die Zeiträume je Zeile kommen nacheinander hinzu.

| Etappe | Dauer | Freigabekriterium |
|---|---|---|
| 0 · Technischer Versuch | 2–4 Wochen | Dieselbe Testseite auf Mac und iPad öffnen, PencilKit und eigenen Stift vergleichen, große Leinwand bewegen und zwei A4-Rahmen korrekt exportieren |
| 1 · Unterrichtspilot | 10–16 Wochen | Eine komplette Stunde offline vorbereiten, schreiben, präsentieren, wieder öffnen und als bereinigtes PDF teilen. Manuelle Übertragung, Basispalette mit eigenem Stift und einfachem Verlauf, Bild, Text, PDF und Lasso |
| 2 · Medien und Werkzeuge | 8–14 Wochen | Audio, YouTube, lokale Videos, Tabellen, Gleichungen, Pinsel-Editor, Teilradierer, Ebenen, Vorlagen und alle für V geplanten Bearbeitungsfunktionen mit echten Materialien erprobt |
| 3 · Gerätewechsel und Freigabe | 8–14 Wochen | Konflikte, Offline-Medien, Wiederherstellung, Suche, Barrierefreiheit, große Hefte und mehrwöchiger Schultest bestanden |
| 4 · Android-Viewer | 4–8 Wochen | Exportierte Referenzhefte offline lesen, Medien abspielen, unbekannte Inhalte sicher anzeigen |

Damit ergeben sich **12–20 Wochen bis zum Piloten** und **28–48 Wochen bis zur ersten vollständigen Apple-Version**. Erweiterungen wie gleichzeitige Mehrbenutzerbearbeitung, direkte OneNote-Migration, Handschrift-zu-Formel, erweiterter Lesemodus und Kalenderanbindung separat schätzen. Ein vollständiges Malstudio mit komplexer Farbsimulation wäre ein eigenes Projekt.

### Erste zehn Entwicklungstage

- **Tag 1–2.** Testgeräte festlegen, je ein natives App-Ziel anlegen, gemeinsames Modell für Seite, Rahmen, Stift und Foto definieren. Ein synthetisches Arbeitsblatt und reproduzierbare Punktfolgen erstellen.
- **Tag 3–4.** PencilKit-Vergleich und eigenen Metal-Stift auf derselben Hardware ausführen. Stiftbewegung, Druck, Glättung 0/15/35/70, Vorschau und Endpunkte messen.
- **Tag 5–6.** Räumlichen Index, Kameraverschiebung und Kachelcache testen. Viele entfernte Striche und ein großes PDF einspielen. Testseite am Mac mit Maus und Grafiktablett bearbeiten.
- **Tag 7–8.** Zwei A4-Rahmen, Farbübergang, private Ebene, PDF-Ausgabe und Wiederöffnen umsetzen. Druck bei 100 % mit einer 100-mm-Referenzlinie prüfen.
- **Tag 9–10.** Unterrichtssituation aufzeichnen, Messwerte vergleichen, Fehler nach Schwere ordnen und Architekturentscheidung dokumentieren. Bei spürbarem Nachlauf zuerst Eingabepfad, Filter und GPU-Wartezeiten getrennt messen.

### Messbare Abnahmeziele

Diese Werte sind Zielvorgaben und noch keine erzielten Ergebnisse.

| Prüfung | Ziel |
|---|---|
| Schreiben | Auf dem ältesten unterstützten Test-iPad bei 60 Hz mindestens 95 % der aktiven Frames innerhalb 16,7 ms, bei 120 Hz auf passender Hardware 8,3 ms anstreben. Stift-zu-Bild-Latenz separat per Zeitlupe mit PencilKit vergleichen, höchstens ein Bild zusätzliche Verzögerung im Median bei leichter Glättung |
| Genauigkeit | Bei Glättung aus bleiben echte Punkte unverändert. Keine vorhergesagten Punkte im Archiv. Endpunkte und Einzelpunkte überleben Speichern, Zoomen und Export |
| Große Tafel | 100.000 verteilte Striche, 50 Fotos und 100 PDF-Seiten. Zusätzlich sehr dichten Ausschnitt testen. Nach zehn Navigationsrunden kein fortlaufendes Speicherwachstum. Bei ±10 km Abstand zum Ursprung keine sichtbaren Sprünge |
| PDF | A4-Maße digital innerhalb 0,1 mm. Test mit Hoch- und Querformat, Drehung, Grenzstrich, transparentem Marker und 100-mm-Linie. Unbeabsichtigte leere Seiten und unbemerkte Anschnitte verhindern |
| Schülerfassung | Eindeutiges Testwort in privatem Text, Bild, Dateiname und verdeckter PDF-Lösung. Im Export weder sichtbar noch durch Extraktion wiederherstellbar. Auch Beamer nach Neuverbindung prüfen |
| Zuverlässigkeit | 90 Minuten im Flugmodus. App während Speicherung beenden, Speicherplatz erschöpfen, erneut starten. Alle als gesichert bestätigten Änderungen erhalten, keine defekten Verweise |
| Synchronisation | Beide Geräte offline bearbeiten, dann in wechselnder Reihenfolge verbinden. Beide Strichmengen erhalten, parallele Textfassungen auffindbar, keine Duplikate nach erneutem Abgleich |

**Entscheidung nach dem Versuch.** Die eigene Zeichenengine geht in den Piloten, wenn Schreibgefühl, Speicherbedarf und Druckqualität überzeugen. Andernfalls den Pilotumfang bei Texturen und Spezialeffekten reduzieren und erneut messen. Vorrang haben verlässliche Handschrift, ein störungsfreier Unterricht und kontrollierbare Arbeitsblätter.
