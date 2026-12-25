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

1. Auf dem Mac **Export → Alle Notizbücher sichern …** und die Datei in iCloud Drive sichern.
2. Auf dem iPad **Export → Sicherung laden …**, die Datei „Notizwerk-….notizwerk“ öffnen und „Als Kopie hinzufügen“ oder „Alles ersetzen“ wählen.

Der Weg zurück geht genauso. Es wird immer eine Kopie hinzugefügt, nichts wird überschrieben. Der Mac braucht dafür Version 0.14, sonst erscheinen Texte vom iPad in einer anderen Schrift.

## Bedienung

- **Apple Pencil** schreibt mit Druckstärke. Doppeltipp wechselt zum Radierer und zurück.
- **Finger:** Sobald einmal ein Stift benutzt wurde, verschiebt ein Finger die Seite. Umstellen über die Farbpalette oben rechts → **Mit dem Finger zeichnen**.
- **Zwei Finger** verschieben und zoomen.
- **Klassenansicht** blendet private Objekte aus. Für den Beamer die Bildschirmsynchronisierung des iPads verwenden; ein eigenes Präsentationsfenster gibt es nur auf dem Mac.
- Beim Verlassen der App wird gesichert, eine laufende Aufnahme endet dabei.

## Wenn etwas nicht klappt

- **Kein iPad gefunden:** Kabel prüfen, iPad entsperren, Vertrauen bestätigen.
- **Bau fehlgeschlagen:** In Xcode prüfen, ob die Apple-ID noch angemeldet ist, und dann `--xcode` verwenden. Dort steht die genaue Meldung.
- **Höchstzahl an Apps:** Mit kostenloser Apple-ID sind höchstens drei selbst installierte Apps gleichzeitig möglich.
