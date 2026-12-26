# OneNote und Goodnotes · Abgleich mit Notizwerk 0.19

Grundlage sind die in OneNote auf dem Mac sichtbaren Registerkarten, die drei Screenshots und die vom Nutzer bereitgestellte Goodnotes-Liste. „Enthalten“ beschreibt den implementierten Umfang. Das Prüfprotokoll steht im Schnellstart. Die offenen Punkte sind Entwicklungsarbeit und keine zugesicherten Funktionen.

| Bereich | Enthalten | Noch offen |
|---|---|---|
| Notizbuch und Whiteboard | Hefte, Ordner und Abschnitte beliebig verschachtelt, interne Links, Archiv, Seitenvorschau, Farben, Seiten, Schnellnotizen, A4, freie Tafel, Varianten, frei platzierbare Textblöcke, Tabs mit Sitzungsposition, Tags, Favoriten, Text- und PDF-Suche | Unterseiten, Multiwindow-Editor |
| Start | Inline-Textfelder mit gemischter Formatierung, Überschriften, Hervorhebung, Hoch-/Tiefstellung, Listen, Einzügen, Suche, Tabellen mit Zellformatierung, Zeitstempel | DOCX-Austausch, automatische Gliederung, interaktive Aufgaben, Scribble |
| Einfügen | Bild, objektgebundene Freihandnotizen, Zwischenablage für Screenshots, PDF-Objekt mit Blattwechsel oder PDF-Ausdruck, Datei, Link, YouTube-Player, Audioimport und Aufnahme, Tabellen, Formeln als Unicode-Text, Emoji-Sticker, eigene Sticker, Bildzuschnitt, Diagrammachsen | Formelsatz, Rechnen, Kalenderdetails, lokales Video und Animationen |
| Handschrift | Glättung je Stift, nachträgliche Glättung, Umwandeln in Text, lineare Zweifarbenverläufe, Favoriten, optionale Druckstärke und Formerkennung für Linien, Ellipsen und Drei- bis Sechsecke, Marker, Teilradierer und selektives Löschen | Texturspitzen, editierbare Druckkurve, Neigung, Handschrift-Reflow und Grundlinien, mehrere Farbstopps, echte Strichverlaufsfarben |
| Auswahl | Freihandlasso, Mehrfachwahl, skalieren, strecken, um Mittelpunkt drehen, spiegeln, Anordnung, Sperren, Rastereinrasten, Platz schaffen, Formen und Pfeile, dauerhafte Gruppen, Chemievorlagen | Drehpunkt frei setzen, magnetische Verbinder, automatische Flussdiagramme, Lineal, Winkelmesser |
| Ansicht | Zoom, Seitenbreite, Blattfarbe und Raster, Versionen, Papierkorb, Vorlagen, Ebenen, Vorlesen von Markierung, Auswahl, Bereich oder Seite, Fokus, Lehrer- und Klassenfenster, Laser mit Leuchtspur und Timer | Lesemodus mit Umbruch, Übersetzen, Untertitel, Barrierefreiheitsprüfung, Kennwortschutz, Autorenzuordnung |
| Medien und Lernen | Audioposition und Wiedergabe, Zeitmarken für neue Striche, manuelle Lernkarten, lokale Texterkennung und PDF-Text | Transkription, zeitgenaue Strichanimation, Sprechertrennung, automatische Quiz- und Lernsets, KI-Suche und Zusammenfassungen |
| Ausgabe und Austausch | Seite und Heft als PDF, Vektoren oder abgeflacht, mehrere A4-Rahmen, lokale Sicherung, Speicherortwechsel und PDF-Vorschau | Warnungen bei Anschnitt, frei konfigurierbare Kacheln, editierbare OneNote- und Goodnotes-Migration |
| Zusammenarbeit | selbst gehostete Kursnotizbücher mit Inhaltsbibliothek, Vorbereitung und Schülerheften, Gruppen, Verteilen von Seiten, Abschnitten und Ordnern mit Frist, Aufgabenübersicht, Anzeigen mit befristetem Code, Zufallswahl, Kursarchiv, Korrekturebene, Rückmeldung, automatischer Abgleich mit Versionsprüfung, Links innerhalb des Kurses, Abgleich privater Hefte, Leseansicht im Browser mit Passwort je Heft | Platz für Zusammenarbeit, iCloud, Echtzeit-Kollaboration, Kommentare, Linkfreigaben mit Bearbeitungsrecht, Notion-Automatik und Cloud-Konnektoren |
| Plattform | Browsereditor für Kursblätter und eigene Hefte, inkrementelle Speicherung und native Mac-App für Apple Silicon, SwiftUI, AppKit, Core Graphics, PDFKit, AVFoundation und Vision | Messungen mit sehr großen Tafeln, Kachelcache, Metal bei Bedarf, iPad-Editor und später Android-Viewer |

## Prioritäten nach dem Mac-Pilot

1. Reale Stunde mit eigenen PDFs und Grafiktablett durchführen. Eingabeverzögerung messen, Kopien und Exporte vergleichen, Absturz- und Speicherplatztests in einer Testbibliothek ausführen.
2. Große Hefte durch inkrementelle Speicherung und begrenzte Zeichencaches beschleunigen. Wiederherstellung der vollständigen Bibliothek und Druckvorschau ausbauen.
3. Editierbare Fachinhalte, Handschriftwerkzeuge, Präsentation und barrierearme Tastaturnavigation vervollständigen.
4. Apple-Pencil-Eingabe und iPad-Oberfläche über den gemeinsamen Dokumentkern ergänzen. Synchronisation mit Versionskonflikten gesondert testen. Für Android ein stabiles Lesepaket definieren.
5. Externe Integrationen und KI-Funktionen separat mit Datenfluss, Offline-Verhalten, Berechtigungen und Kosten planen. Tarifgrenzen der Referenzprodukte sind keine Vorgabe für Notizwerk.
