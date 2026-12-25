# Oberfläche 0.16: mehr Schreibfläche, Farben, Sicherung, Seitenmenü

Auftrag des Nutzers (Lehrer, arbeitet auf iPad Pro 12,9″ mit Pencil und auf dem Mac). **Auf dem iPad hat die Schreibfläche Vorrang.**
Vier Pakete, parallel in getrennten Arbeitskopien. Prüfung und Zusammenführung macht der Auftraggeber.

## Regeln für alle Pakete

- Swift ohne neue Abhängigkeiten, gemeinsamer Quellcode für macOS und iPadOS. iPad-Besonderheiten mit `#if os(macOS)` … `#else`. `iPad/Kit.swift` bildet AppKit-Namen auf dem iPad nach: prüfen, ob es benutzte AppKit-Funktionen dort gibt.
- Kleinste vollständige Änderung. Vorhandene Funktionen, Schreibweise und Struktur nutzen. Kommentare nur für das Warum, einzeilig, englisch wie im übrigen Code. Oberflächentexte deutsch, geduzt, kurz.
- Bestehende Funktionen dürfen nicht verschwinden. Bestehende Tests nicht abschwächen oder löschen.
- Gespeicherte Bibliotheken bleiben lesbar. Neue Felder nur optional.
- Nur die im Paket genannten Dateien ändern. Ist mehr nötig, im Bericht begründen.
- Bedienelemente auf dem iPad mindestens 44 × 44 pt Trefferfläche, mit `accessibilityLabel`.
- Übersetzen: im Ordner `Notizwerk` `swiftc -swift-version 5 -typecheck Sources/Notizwerk/*.swift`. Tests: `./Tests/check.command`, `tree.command`, `course.command`, `interface.command <Bildordner>`. Neue Quelldateien in die Dateilisten der `.command`-Skripte aufnehmen, falls ein Test sie braucht. `iPad/project.yml` nimmt Quelldateien automatisch auf.
- Vor dem Einchecken `git checkout -- Testmaterial`. Am Ende ein Commit im eigenen Zweig (deutsche Nachricht, letzte Zeile `Co-Authored-By: Claude Sonnet <noreply@anthropic.com>`). Nicht pushen, nichts installieren, keine fremden Programme beenden, `/Applications` und `~/Library/Application Support/Tafelwerk` nicht anfassen.

## Schnittstellen (liegen schon als Gerüst im Zweig)

- `PaletteButton(title:hex:size:)` in `Palette.swift`: Farbpunkt, der die Palette öffnet. Paket A baut ihn aus, Paket D benutzt ihn.
- `Board.newPage(_ paper: Paper? = nil, in node: UUID? = nil)` in `Model.swift`. Paket C baut sie aus, Paket D benutzt sie.
- `Desk.pageMenu(_ page: Sheet)` liefert Paket C (aus dem heutigen Kontextmenü herausgelöst).
- `Board.backup()` und `Board.importBackup()` behalten ihre Namen. Paket B baut sie aus, Paket D ruft sie auf.

## Paket A · Farben (`Palette.swift`, Farbstellen in `UI.swift`, `BrushStudio.swift`, `TableEditor.swift`, `Word.swift`, `Usability.swift` nur `focusTools`, `Books.swift`, `Ribbon.swift` nur `viewTools`)

`PaletteButton` zeigt die gewählte Farbe als Kreis mit feinem Rand (auch Weiß bleibt sichtbar) und öffnet ein Popover:
1. Raster aller Farben mit Name als `help`/`accessibilityLabel`, gewählte markiert. Tippen wählt und schließt.
2. „Zuletzt benutzt“ (höchstens 8, `UserDefaults`), nur Farben außerhalb der festen Liste.
3. „Eigene Farbe …“ über `ColorPicker`.
4. Kleine Zeile: „Pantone-Farben sind für den Bildschirm angenähert.“

Feste Liste `Palette.colors` (Name, Hex): Schwarz „Pantone Black 6 C“ 101820 · Cool Gray 11 C 53565A · Cool Gray 7 C 97999B · Weiß FFFFFF · Classic Blue 19-4052 0F4C81 · 286 C 0033A0 · 300 C 005EB8 · Process Blue C 0085CA · 3272 C 00A499 · 348 C 00843D · 376 C 84BD00 · Yellow C FEDD00 · 123 C FFC72C · 151 C FF8200 · Warm Red C F9423A · 485 C DA291C · 199 C D50032 · Rhodamine Red C E10098 · 527 C 8031A7 · 2685 C 330072 · 469 C 693F23. Pastell für Marker und Flächen: 100 C F6EB61 · 365 C C2E189 · 290 C B9D9EB · 182 C FABBCB · 1345 C FDD086.

Alle `ColorPicker` der App laufen über `PaletteButton` (Stift, Verlauf, Heftfarbe, Blattfarbe, Tabelle, Text und Hervorhebung). Die fest eingebauten Farbpunktreihen (`options`, `focusTools`, Pinselstudio, Texthervorhebung) verwenden Farben aus `Palette`. Voreingestellte Stifte (`PenPreset`) und vorhandene Inhalte behalten ihre Farben. Beim Textwerkzeug darf das Popover die Textauswahl nicht verlieren.
Test: `Tests/Check.swift` prüft, dass jede Farbe sechsstelliges Hex ist, Namen und Werte eindeutig sind und „Zuletzt benutzt“ begrenzt und ohne Doppelte ist.

## Paket B · Sicherung (`Backup.swift` neu, `Import.swift`, `Lesson.swift`, Exportmenü in `UI.swift`, `Storage.swift` nur Knöpfe, `iPad/App.swift` nur Dateityp)

Alle Notizbücher in **eine Datei** `Notizwerk-JJJJ-MM-TT.notizwerk` sichern und wieder laden, ohne Passwort. Format: Apple Archive (Framework `AppleArchive`, LZFSE) mit `Bibliothek.json` und `Medien/`. Keine `Stand-vor-…`, `LetzterStart.json`, `Fenster.json`. Dateityp in beiden Info.plist-Angaben anmelden, damit die Datei in der Dateiauswahl wählbar ist.
- **Export** „Alle Notizbücher sichern …“: vorher `finishInline()` und speichern. Schlägt das Speichern fehl, abbrechen und melden. Packen im Hintergrund mit sichtbarem Hinweis, Oberfläche bleibt bedienbar. Danach auf dem iPad Teilen-Blatt bzw. Dateien, auf dem Mac Sichern-Dialog.
- **Import** „Sicherung laden …“: nimmt `.notizwerk`-Dateien und weiterhin alte Sicherungsordner. Erst in einen temporären Ordner entpacken und vollständig prüfen (JSON lesbar, alle benutzten Medien vorhanden, keine Pfade außerhalb, keine symbolischen Links). Dann Rückfrage über `m.question` bzw. einen Dialog mit Inhalt („12 Hefte, 340 Seiten, vom 25.12.2026“) und zwei Wegen: **Als Kopie hinzufügen** (heutiges `merge`) und **Alles ersetzen**.
- **Alles ersetzen**: vorher die jetzige `Bibliothek.json` als `Stand-vor-Import-JJJJMMTT-HHMMSS.json` ablegen, scheitert das, nichts ändern. Private Hefte, Seiten, Karten, Stifte, Vorlagen und Archiv kommen mit ihren Kennungen aus der Sicherung. Kursnotizbücher (`course != nil`) des Geräts bleiben unverändert, Kursinhalte der Sicherung kommen nur dann dazu, wenn es ihre Kennung auf dem Gerät nicht gibt, und zwar als private Kopie. Medien werden ergänzt, nie gelöscht. Ein Fehler lässt die Bibliothek unverändert. Rückgängig holt den alten Stand zurück oder ist sauber gesperrt.
Test: `Tests/Check.swift` oder neues `Tests/Backup.swift` mit `.command`: Export → Hinzufügen; Export → Änderungen → Ersetzen ergibt den alten Stand mit gleichen Kennungen; Medien stimmen bytegenau; beschädigte und abgeschnittene Datei, fehlendes Medium und Pfad mit `..` ändern nichts; Kursheft bleibt beim Ersetzen erhalten; alter Sicherungsordner geht noch.

## Paket C · Seiten (`TreeView.swift`, `Usability.swift`, `Model.swift`, `Tree.swift`, `Books.swift`, `Navigator.swift`, Knopf „Neue Seite“ in `UI.swift`, Menübefehl in `UI.swift` und `iPad/App.swift`)

1. **Wischen öffnet das Untermenü.** Auf dem iPad öffnet waagerechtes Wischen (nach links oder rechts) auf einer Seite, einem Abschnitt, Ordner oder Heft in der Seitenspalte sofort dasselbe Menü wie langes Drücken. Umsetzung: Inhalt der Kontextmenüs als `pageMenu(_:)` und `nodeMenu(_:)`, das Wischen öffnet ein Popover an der Zeile mit diesen Befehlen als gut tippbarer Liste (Zeilen mindestens 44 pt, Löschen rot, schließt nach Auswahl). Die Zeile folgt dem Finger ein Stück und federt zurück. Senkrechtes Blättern, Tippen, langes Drücken und Ziehen zum Umordnen müssen weiter gehen. Am Mac bleibt der Rechtsklick.
2. **Neue Seite dort und so wie zuvor.** `Board.place: UUID?` merkt sich den zuletzt in der Seitenspalte angetippten Abschnitt, Ordner oder das Heft. Öffnen einer Seite setzt den Platz auf deren Abschnitt. `newPage` legt die Seite in `place` (sonst beim Knoten der aktuellen Seite) an, bei Kursbereichen über `landing`, und übernimmt Papierformat, Raster und Blattfarbe der zuletzt benutzten Seite. Ist `place` leer oder gelöscht, gilt der Knoten der aktuellen Seite. Der gewählte Platz ist in der Seitenspalte dezent hervorgehoben. „Neue Seite“ ist ein einfacher Tipp ohne Menü, langes Drücken oder der Pfeil bietet andere Papierformate (`Menu(primaryAction:)`). ⌘N, Menübefehle, Knotenmenü und Schnellsuche benutzen `newPage`. Ausdrücklich gewählte Formate gelten weiter, das neue Format ist dann die Vorlage für die nächste Seite. Ein neues Heft oder ein neuer Abschnitt beginnt ebenfalls mit einer Seite im zuletzt benutzten Aussehen.
Test: `Tests/Tree.swift`: Platz nach Antippen eines leeren Ordners, nach Öffnen einer Seite, nach Löschen des Platzes; übernommenes Papier, Raster, Blattfarbe; Kursbereich ohne Schreibrecht.

## Paket D · Aufbau „Kompakt“ (`Compact.swift` neu, `UI.swift` nur `body` und kleine Haken, `Storage.swift` Liste der Designs, `Aqua.swift`, `iPad/App.swift`, `iPad/UITests`, `Tests/Interface.swift`)

Neues Design `"Kompakt"` in `visualStyles`, auf dem iPad Voreinstellung. Vorhandene iPad-Installationen werden einmalig umgestellt, danach gilt die Wahl des Nutzers. Auf dem Mac wählbar, Voreinstellung bleibt. Hell und dunkel nach `AquaTheme`.
Vorbild sind die Bilder in `Interfaceideen/` (anderes Programm, nur Anordnung übernehmen): dunkle schmale Leisten, eine Zeile oben, Werkzeuge an einer Kante, alles andere in Popovern.

- **Eine Leiste oben, 44 pt.** Links: Seitenspalte ein/aus, Alle Hefte. Mitte: Titelfeld mit Pfad und Seitenname in einer Zeile (Tippen: Umbenennen, Pfeil: angeheftete Tabs und Seite anheften). Rechts: Suche, Übersicht (Seiten des Hefts als Raster zum Springen, mit „Neue Seite“), Ansicht, Mehr. Keine Registerkarten Start/Einfügen/Zeichnen/Ansicht, keine zweite Zeile, keine Leiste unten.
- **Werkzeugleiste, 48 pt breit**, Kante wählbar: links, rechts, oben, unten (`@AppStorage("NWToolEdge")`, Voreinstellung links). Alle Knöpfe gleich groß. Reihenfolge: Auswahl, Lasso, Hand, Stift, Marker, Radierer, Text, Formen (ein Knopf mit Auswahl), Einfügen (+), Laser, Rückgängig, Wiederholen, Farbpunkt (`PaletteButton`). Reicht der Platz nicht, ist die Leiste blätterbar. Übrige Werkzeuge (Filzstift, Platz schaffen, Druckrahmen, Pinselstudio) erreichbar über das Stift- bzw. Einfügen-Popover.
- **Tippen auf das aktive Werkzeug** öffnet dessen Einstellungen als Popover: Stift mit Voreinstellungen (`PenPreset`), Breite, Glättung, Druck, Verlauf, gespeicherten Stiften und Pinselstudio, Radierer mit Arten, Text mit Schrift und Größe.
- **Einfügen**: Liste mit Symbol und Text für alles aus `insertTools` und dem Einfügen-Menü, dazu Seite.
- **Ansicht**: Werkzeugleisten-Position, Papier, Raster, Blattfarbe, Alles zeigen, Breite, Einrasten, Mit dem Finger zeichnen (iPad), Design, Hell/Dunkel, Klassenansicht, Fokus, Vollbild (Mac), Unterrichtstimer, Ebenen.
- **Mehr**: Kurse, Exportmenü, Sicherung, Vorlagen, Versionen, Archiv, Lernkarten, Tags, Favorit, Vorlesen, Texterkennung, Aufnahme, Kurzhilfe, Seite löschen.
- **Schwebende Anzeige** unten in der Ecke gegenüber der Werkzeugleiste, klein und halbdurchsichtig: Zoom in Prozent (Tippen: 100 %, langes Drücken: Alles zeigen) und Seite „2 / 3“ mit Pfeilen. Speicherzustand nur bei Fehler. Läuft Timer, Tonaufnahme oder Wiedergabe, erscheint sie dort.
- **Zusammenhangsleisten** (Auswahl, Tabelle, Textbearbeitung, Formel, Medien, eingehende PDF, Kursleiste, Beschriftung beenden) erscheinen nur bei Bedarf und schweben über der Zeichenfläche. Die Zeichenfläche darf dabei nicht springen oder die Ansicht verschieben. Die Kursleiste darf Platz beanspruchen.
- Seitenspalte schwebt auf dem iPad über dem Blatt, schließt nach Auswahl einer Seite im Hochformat, ist im Querformat anheftbar. Beim ersten Start im Design Kompakt ist sie zu. Die schmale Heftleiste (`bookRail`) entfällt in Kompakt, Hefte erreicht man über „Alle Hefte“.
- iPad: Der Bereich unter der Statusleiste und am unteren Rand gehört zur Zeichenfläche bzw. hat die Leistenfarbe, keine schwarzen Balken.
- Klassenansicht verbirgt weiter alles Private (Titel, Seitenspalte, Kurse, private Objekte).
- Andere Designs sehen unverändert aus.

Ziel, im UI-Test gemessen: Im Querformat auf dem iPad Pro nimmt die Zeichenfläche bei geschlossener Seitenspalte mindestens 88 % des Bildschirms ein (heute rund 55 %).
Tests: vorhandene UI-Tests auf Kompakt umstellen (gleicher Ablauf, gleiche Prüfungen), Fläche messen, je ein Bild der Popover, Hochformat, alle vier Kanten. `Tests/Interface.swift` um Bilder „Kompakt“ hell, dunkel und schmal ergänzen, die alten Designs weiter prüfen.
