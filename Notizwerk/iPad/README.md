# Notizwerk auf dem eigenen iPad installieren

Für iPads ab iPadOS 17. Gebraucht werden ein Mac mit Xcode, ein USB-Kabel und eine Apple-ID. Ein bezahltes Entwicklerkonto ist nicht nötig.

## Einmalig vorbereiten

1. **Hilfsprogramm:** Im Terminal `brew install xcodegen` ausführen, falls es fehlt.
2. **Apple-ID in Xcode:** Xcode öffnen, **Xcode → Settings → Accounts**, über **+** mit der eigenen Apple-ID anmelden.
3. **iPad verbinden:** Per Kabel anschließen, entsperren und **Diesem Computer vertrauen** antippen.
4. **Entwicklermodus:** Auf dem iPad **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** einschalten. Das iPad startet neu und fragt danach noch einmal nach. Der Eintrag erscheint erst, nachdem das iPad mit Xcode verbunden war. Fehlt er, in Xcode **Window → Devices and Simulators** öffnen und kurz warten.

## Installieren

Im Finder **Notizwerk/iPad/installieren.command** doppelklicken. Das Skript baut die App und überträgt sie auf das angeschlossene iPad. Fragt der Mac nach dem Schlüsselbund, das Mac-Passwort eingeben und **Immer erlauben** wählen.

Beim ersten Start meldet das iPad eventuell einen nicht vertrauenswürdigen Entwickler. Dann unter **Einstellungen → Allgemein → VPN & Geräteverwaltung** die eigene Apple-ID antippen und **Vertrauen** wählen.

## Alternative direkt in Xcode

`./installieren.command --xcode` öffnet das Projekt. Unter **NotizwerkPad → Signing & Capabilities** bei **Team** den eigenen Namen wählen, oben das iPad als Ziel einstellen und auf ▶ klicken.

## Wie lange die App läuft

- **Kostenlose Apple-ID:** 7 Tage. Danach das iPad anschließen und das Skript erneut starten. Die Notizen bleiben erhalten.
- **Bezahltes Entwicklerkonto (99 € im Jahr):** ein Jahr.

Die App nicht löschen, um sie zu erneuern: Mit der App löscht iPadOS auch ihre Notizen.

## Hefte vom Mac übernehmen

Mac und iPad haben getrennte Bibliotheken und gleichen private Hefte **nicht** automatisch ab. Kursnotizbücher erscheinen nach der Anmeldung unter **Kurse** auf beiden Geräten.

1. Auf dem Mac **Ablage → Alle Notizbücher sichern …** und die Datei in iCloud Drive sichern.
2. Auf dem iPad **••• (oben rechts) → Sicherung laden …**, die Datei „Notizwerk-….notizwerk“ öffnen und „Als Kopie hinzufügen“ oder „Alles ersetzen“ wählen.

Der Weg zurück geht genauso. „Als Kopie hinzufügen“ überschreibt nichts. „Alles ersetzen“ tauscht die privaten Hefte aus und legt vorher eine Kopie des bisherigen Stands an. Beide Geräte brauchen mindestens Version 0.16. Die Datei ist nicht verschlüsselt.

## Bedienung

- **Aufbau „Kompakt“:** Oben eine schmale Leiste, die Werkzeuge an einem Rand, der Rest ist Schreibfläche. Den Rand (links, oben, rechts, unten) und das Design unter **Ansicht** wählen. Die bisherigen Designs sind dort weiter verfügbar.
- **Werkzeug noch einmal antippen** öffnet seine Einstellungen, zum Beispiel Strichbreite und gespeicherte Stifte.
- **Seitlich über eine Seite, einen Ordner oder ein Heft wischen** öffnet das Untermenü.
- **Neue Seite** entsteht im zuletzt angetippten Ordner oder Abschnitt und sieht aus wie die aktuelle Seite. In der Seitenspalte gibt es andere Papierformate über langes Drücken auf den Knopf.
- **Apple Pencil** schreibt mit Druckstärke. Doppeltipp wechselt zum Radierer und zurück.
- **Finger:** Sobald einmal ein Stift benutzt wurde, verschiebt ein Finger die Seite. Umstellen unter **Ansicht** (oben rechts) → **Mit dem Finger zeichnen**.
- **Zwei Finger** verschieben und zoomen.
- **Klassenansicht** blendet private Objekte aus. Für den Beamer die Bildschirmsynchronisierung des iPads verwenden; ein eigenes Präsentationsfenster gibt es nur auf dem Mac.
- Beim Verlassen der App wird gesichert, eine laufende Aufnahme endet dabei.

## Wenn etwas nicht klappt

- **Kein iPad gefunden:** Kabel prüfen, iPad entsperren, Vertrauen bestätigen.
- **Bau fehlgeschlagen:** In Xcode prüfen, ob die Apple-ID noch angemeldet ist, und dann `--xcode` verwenden. Dort steht die genaue Meldung.
- **Höchstzahl an Apps:** Mit kostenloser Apple-ID sind höchstens drei selbst installierte Apps gleichzeitig möglich.
