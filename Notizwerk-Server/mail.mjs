// Sends mail over the SMTP server of the operator, always encrypted and with a checked certificate.
// SMTP_URL and MAIL_FROM of the environment come before the settings.
import nodemailer from "nodemailer";
import { bad } from "./checks.mjs";

const reasons = {
  EAUTH: "Benutzer oder Passwort stimmt nicht.",
  ENOAUTH: "Benutzer oder Passwort fehlt.",
  EDNS: "Der Mailserver wurde nicht gefunden. Name prüfen.",
  ENOTFOUND: "Der Mailserver wurde nicht gefunden. Name prüfen.",
  ECONNREFUSED: "Der Mailserver nimmt keine Verbindung an. Port prüfen.",
  ECONNECTION: "Keine Verbindung zum Mailserver. Port und Verschlüsselung prüfen.",
  ESOCKET: "Keine Verbindung zum Mailserver. Port, Verschlüsselung und Zertifikat prüfen.",
  ETIMEDOUT: "Der Mailserver antwortet nicht. Port und Verschlüsselung prüfen.",
  ETLS: "Der Mailserver bietet keine sichere Verschlüsselung an.",
  EENVELOPE: "Der Mailserver lehnt Absender oder Empfänger ab.",
  EMESSAGE: "Der Mailserver lehnt die Nachricht ab.",
};

export function mail({ org, url, from, connect = (options) => nodemailer.createTransport(options) }) {
  const fixed = !!(url && from);
  const saved = () => JSON.parse(org.setting("mail", "null"));
  function options() {
    if (fixed) return { url };
    const m = saved(), pass = org.secret("mail");
    if (!m || (m.user && !pass)) return null;
    return { host: m.host, port: m.port, secure: m.security === "tls", ...(m.user && { auth: { user: m.user, pass } }) };
  }
  const ready = () => !!options();
  let transport;
  async function send({ to, subject, text }) {
    if (!ready()) bad("E-Mail ist auf diesem Server nicht eingerichtet.", 409);
    transport ??= connect({ ...options(), requireTLS: true, connectionTimeout: 10000, greetingTimeout: 10000, socketTimeout: 20000 });
    try {
      // As an object the address is taken as it is and never read as a list.
      await transport.sendMail({ from: fixed ? from : saved().from, to: { name: "", address: to }, subject, text });
    } catch (e) {
      // Only the code: the message can contain addresses.
      console.error("E-Mail nicht gesendet", e.code ?? e.name);
      throw Object.assign(new Error("Die E-Mail konnte nicht gesendet werden. Bitte später erneut versuchen."), {
        status: 503, reason: reasons[e.code] ?? `Der Mailserver meldet einen Fehler (${e.responseCode ?? e.code ?? "unbekannt"}).`,
      });
    }
  }
  return { fixed, ready, saved, send, changed: () => (transport = null) };
}
