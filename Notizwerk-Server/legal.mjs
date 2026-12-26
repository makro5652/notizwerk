// Imprint, privacy and terms. The operator completes the templates; a page with gaps like [Name] is not shown.
const imprint = `Angaben nach § 5 DDG

[Name und Anschrift des Betreibers]

Kontakt
E-Mail: [E-Mail-Adresse]
Telefon oder ein anderer schneller Kontaktweg: [Telefonnummer]

Umsatzsteuer
[Umsatzsteuer-Identifikationsnummer, sonst diesen Abschnitt löschen]

Verantwortlich für den Inhalt
[Name, falls nach § 18 Abs. 2 MStV nötig, sonst diesen Abschnitt löschen]

Verbraucherschlichtung
[Angabe, ob du an einem Schlichtungsverfahren vor einer Verbraucherschlichtungsstelle teilnimmst]`;

const privacy = (payment) => `Verantwortlich
[Name und Anschrift des Betreibers]
E-Mail: [E-Mail-Adresse]

Was gespeichert wird
Konto: Name, Kontoname oder E-Mail-Adresse, Rolle, Zeitpunkt der Anlage und Tarif. Das Passwort wird nur als Prüfwert (scrypt) gespeichert, nicht im Klartext.
Konten von Einrichtungen: zusätzlich Einrichtung, Klasse, Kurse, Gruppen, abgegebene Arbeiten, Korrekturen und Rückmeldungen.
Hefte: Von Heften, deren Abgleich du einschaltest, liegt der vollständige Inhalt mit Bildern, PDFs und Aufnahmen auf dem Server. Der Betreiber kann ihn technisch lesen. Hefte ohne Abgleich bleiben auf deinem Gerät.
Geräte: Bleibst du in der App angemeldet, werden Name des Geräts, Zeitpunkt der Einrichtung und letzte Nutzung gespeichert.
Protokoll: Verwaltungsvorgänge wie Registrierung, Sperrung oder Änderung eines Tarifs werden mit Zeitpunkt und beteiligtem Konto festgehalten.

Cookies und Speicher im Browser
Notizwerk verwendet nur technisch nötige Cookies. „nw“ hält die Anmeldung (12 Stunden), „nwd“ erkennt einen bereits benutzten Browser beim Schutz vor Fehlversuchen (180 Tage), „nwg…“ hält den Zugang zu einem Heft mit Passwort (12 Stunden). Einstellungen zur Darstellung und noch nicht übertragene Seiten liegen im Speicher deines Browsers. Es gibt keine Werbung, keine Auswertung des Verhaltens und keine Inhalte fremder Anbieter.

IP-Adressen
Zum Schutz vor Fehlversuchen hält das Programm IP-Adressen kurz im Arbeitsspeicher, es schreibt sie nicht in die Datenbank. Beim Hosting können zusätzlich Zugriffsprotokolle entstehen: [Umfang und Speicherdauer der Protokolle von Hoster und Proxy]

Zwecke und Rechtsgrundlagen
Bereitstellung des Kontos und der Hefte: Vertrag, Art. 6 Abs. 1 Buchst. b DSGVO. Schutz vor Missbrauch und Protokoll: berechtigtes Interesse an einem sicheren Betrieb, Art. 6 Abs. 1 Buchst. f DSGVO. Bei Konten von Einrichtungen entscheidet die Einrichtung über Zwecke und Rechtsgrundlagen.

Empfänger
Hosting: [Name, Anschrift und Serverstandort des Hosters]
Versand von E-Mails (Bestätigung, neues Passwort, Hinweise zum Konto): [Name und Anschrift des Mailanbieters]
${payment ? `Zahlung: Bezahlte Tarife laufen über den Zahlungsdienst Stripe. Zahlungsdaten gibst du direkt dort ein. Notizwerk speichert die Kundennummer, die Nummer und den Stand des Abos. An Stripe gehen E-Mail-Adresse, Tarif und Anzahl der Konten. [Angaben zu Stripe, Vertrag und Übermittlung in Drittländer]
` : ""}
Speicherdauer
Private Konten kannst du unter „Konto“ selbst löschen. Konto, Hefte und Medien werden dann aus dem laufenden System entfernt. In Sicherungen bleiben sie bis zu [Dauer]. Protokolleinträge werden nach einem Jahr gelöscht.${payment ? " Rechnungen werden nach den gesetzlichen Fristen aufbewahrt: [Fristen]." : ""}

Deine Rechte
Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit und Widerspruch. Deine Daten kannst du unter „Konto“ herunterladen. Beschweren kannst du dich bei einer Datenschutz-Aufsichtsbehörde, zum Beispiel: [zuständige Aufsichtsbehörde]

Stand: [Datum]`;

const terms = (payment) => `Anbieter
[Name und Anschrift des Betreibers]

Leistung
Notizwerk speichert Notizbücher auf einem Server, gleicht sie zwischen Geräten ab und zeigt sie im Browser. Anzahl der Notizbücher, Speicherplatz und Funktionen hängen vom Tarif ab.
Verfügbarkeit und Unterstützung: [Zusagen oder Einschränkungen]

Konto
Für ein Konto ist eine gültige E-Mail-Adresse nötig. Zugangsdaten sind geheim zu halten.
Mindestalter oder Zustimmung der Eltern: [Regelung]

Inhalte
Deine Inhalte bleiben deine. Du darfst nur speichern und freigeben, wozu du berechtigt bist.

Laufzeit und Kündigung
Private Konten kannst du jederzeit unter „Konto“ löschen.
${payment ? "Bezahlte Tarife: [Preise mit Umsatzsteuer, Laufzeit, Verlängerung und Kündigung]\n" : ""}Nach dem Ende eines Tarifs gelten die Grenzen des Tarifs „Frei“. Vorhandene Hefte werden dadurch nicht gelöscht.

Widerruf
[Widerrufsbelehrung und Muster-Widerrufsformular]

Haftung
[Regelung zur Haftung]

Änderungen und anwendbares Recht
[Regelung]

Stand: [Datum]`;

export const pages = { impressum: "Impressum", datenschutz: "Datenschutz", agb: "AGB" };
export function legal({ org, payment }) {
  const text = (page) =>
    org.setting("legal:" + page) || (page === "impressum" ? imprint : (page === "agb" ? terms : privacy)(payment()));
  const gaps = (page) => text(page).match(/\[[^\]]+\]/g) ?? [];
  return { text, gaps, done: (page) => !gaps(page).length };
}
