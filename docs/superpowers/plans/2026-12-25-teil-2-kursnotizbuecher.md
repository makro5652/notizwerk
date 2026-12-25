# Kursnotizbücher (Teil 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Ein Kurs ist ein Notizbuch mit Inhaltsbibliothek, Vorbereitung und Schülerheften, gleich aufgebaut in App und Browser.

**Architecture:** Der Server führt einen Baum (`nodes`) mit Seiteninhalten (`leaves`, gemeinsame Bilder in `sheets`). Alle Rechte hängen an Bereich und Besitzer des Knotens. Browser und App zeigen dieselbe Knotenliste.

**Tech Stack:** Node 24 (`node:sqlite`), Browser ohne Framework, Swift.

**Spec:** docs/superpowers/specs/2026-12-25-ordner-und-kursnotizbuecher-design.md (Teil 2)

## Global Constraints

- Keine neuen Abhängigkeiten. Oberfläche deutsch, drei vorhandene Designs.
- Umstellung ganz oder gar nicht, vorher Sicherung der Datenbank, Kennungen bleiben gleich.
- Lernende erfahren nichts über Arbeiten, Namen oder Gruppen anderer.
- Schritte 1 bis 4 gehen zusammen nach `main`, vorher nur in den Arbeitszweig.
- Der laufende Schulserver wird nur vom Nutzer aktualisiert.

## Festlegungen zur Spec

- Jede Anfrage trägt `api: 2`. Sonst Antwort 426 mit Bitte um Aktualisierung.
- Einzelne Seiten landen im gewählten Zielabschnitt. Verteilte Abschnitte und Ordner stehen oben im Schülerheft, weil Abschnitte nur Seiten enthalten.
- Verteilen aus privaten Heften legt die Vorlage in „Vorbereitung“ ab. Die App sagt das vorher.
- Die Korrektur ist an `version` gebunden. Sie zählt nur echte Inhaltsänderungen, nicht Abgabe oder Rückmeldung.
- Lehrkräfte können in Schülerheften nichts löschen, umbenennen oder verschieben.

## Review Focus

- Verschieben eines Ordners aus „Vorbereitung“ in die Bibliothek: der ganze Zweig wird sichtbar, nichts daneben.
- Gelöschter Ordner: Seiten darin sind für Lernende auch über die direkte Adresse weg.
- Person in zwei Gruppen, später beigetreten oder gesperrt: genau eine oder keine Kopie.
- Vorlage nach dem Verteilen geändert: vorhandene Kopien bleiben, wie sie waren.
- Abbruch mitten in der Umstellung: alte Datenbank unverändert.

## Tasks

- [x] 1. Server: `notebook.mjs` (Tabellen, Umstellung, Rechte, Baum, Gruppen, Verteilen, Korrektur). Test: `test.mjs`, `migration.test.mjs`.
- [x] 2. Browser: Baum, Seiten, Gruppen, Verteilen, Korrektur, Adressen `/#Kennung`.
- [x] 3. App: Kursbaum in der Seitenleiste, automatische Übertragung, Schülerseiten, Umstellung der Kurshefte. Test: `Course.swift`.
- [x] 4. App: Verteilen, Gruppen, Korrekturebene, Kurslinks. Test: `Course.swift`, `Interface.swift`, PadTests.
- [x] 5. Release: Serverversion, `update.sh`, Anleitungen.
