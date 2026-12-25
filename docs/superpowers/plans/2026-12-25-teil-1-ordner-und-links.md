# Teil 1 · Ordner und Links, Umsetzungsplan

> Ausführung direkt in der Sitzung (superpowers:executing-plans), Teil 2 bekommt einen eigenen Plan.

**Ziel:** Hefte, Ordner und Abschnitte beliebig gliedern und verlinken, ohne Serveränderung (App 0.13).

**Aufbau:** `Library.nodes` hält den Baum, `Sheet.node` den Ort jeder Seite. `Sheet.book` bleibt als feste Heftkennung bestehen und wird samt `section` aus dem Baum abgeleitet (`Library.adopt()`). Dadurch laufen Farben, Karteikarten, Anheften und Kursbindung unverändert weiter und überstehen Umbenennen.

**Technik:** Swift, SwiftUI/AppKit, keine neuen Abhängigkeiten. **Entwurf:** ../specs/2026-12-25-ordner-und-kursnotizbuecher-design.md

## Vorgaben

- Abschnitte enthalten nur Seiten. Hefte und Ordner enthalten alles.
- Reihenfolge = Reihenfolge in den Listen. In einem Behälter stehen Seiten vor Unterknoten.
- `Sheet.book` = äußerstes Heft auf dem Weg nach unten, sonst der oberste Ordner.
- Verweise: `notizwerk://<Kennung>` als `Item.value`, Titel in `Item.label`.

## Worauf zu achten ist

- Bibliothek 0.12 ohne Baum: Sicherung `Stand-vor-0.13.json`, keine Seite geht verloren.
- Umbenanntes Heft, danach neues Heft mit altem Namen: zwei getrennte Hefte.
- Knoten in den eigenen Nachfahren verschieben: abgelehnt.
- Zweig mit allen Seiten löschen: abgelehnt.
- Zurückholen, wenn der Elternknoten fehlt: oberste Ebene.

## Aufgaben

- [x] 1. Baum, Umstellung, Verschieben, Löschen, Duplizieren, Sicherungsimport: `Tree.swift`, `Model.swift`, Test `Tests/TreeTest.swift`
- [x] 2. Verweise: Einfügen, Öffnen, Umbenennen, PDF-Sprungziele: `Tree.swift`, `Import.swift`, `Canvas.swift`, `Render.swift`
- [x] 3. Oberfläche: Baum, Heftauswahl, Zielsuche, Papierkorb: `Books.swift`, `Usability.swift`, `UI.swift`, `Ribbon.swift`, `Navigator.swift`
- [x] 4. Kurscode an Baum anpassen: `School.swift`, `CourseBooks.swift`
- [x] 5. Mausradtest von gedrückten Tasten lösen, Version 0.13, Anleitung, alle Tests, Installation
