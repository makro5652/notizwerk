// For the operator of the server.
import { $, actions, api, check, day, esc, euro, featureNames, field, msg, navigate, ownPassword, run, select, size, stateNames } from "/gemeinsam.js";
const main = $("main");
const tabs = { start: "Übersicht", einrichtungen: "Einrichtungen", konten: "Konten", tarife: "Tarife", einstellungen: "Einstellungen", texte: "Rechtstexte", protokoll: "Protokoll" };
const GB = 1024 ** 3;
const btn = (label, action, id = "", css = "") => `<button type="button" data-do="${action}" data-id="${esc(id)}" class="${css}">${esc(label)}</button>`;
const form = (name, body, label, id = "") => `<form class="fields" data-form="${name}" data-id="${esc(id)}">${body}<button type="submit">${label}</button></form>`;
const number = (name, label, value, hint = "", more = "") => field(name, label, `type="number" min="0" step="any" value="${value ?? ""}" ${more}`, hint);
const amount = (d, name, factor = 1) => (d.get(name) === "" ? null : Math.round(Number(d.get(name)) * factor));
let tab = "start", query = "", plans = [], shown = [], after = null;

const licenseText = (l) =>
  `${esc(l.title)} · ${stateNames[l.state]}${l.until ? (l.state === "ended" ? " seit " : " bis ") + day(l.until) : ""}${l.subscription ? " · Abo" : ""}`;
function licenseForm(x, isOrg) {
  const l = x.license, c = l.custom, off = l.subscription ? "readonly" : "";
  return `<details><summary>Lizenz</summary>${l.subscription ? '<p class="muted">Tarif, Ende und Plätze kommen aus dem Abo bei Stripe.</p>' : ""}${form("license",
    (l.subscription ? `<input type="hidden" name="plan" value="${esc(l.assigned)}">` : select("plan", "Tarif", plans.map((p) => [p.id, p.title]), l.assigned ?? "frei")) +
    field("until", "Gilt bis einschließlich", `type="date" value="${l.until ? new Date((l.until - 1) * 1000).toLocaleDateString("sv") : ""}" ${off}`, "Leer: ohne Ende") +
    (isOrg ? number("seats", "Plätze", l.assigned ? l.seats : 30, "Leer: unbegrenzt", off) : "") +
    field("note", "Notiz", `maxlength="500" value="${esc(l.note)}" placeholder="zum Beispiel Rechnungsnummer"`) +
    `<fieldset><legend>Abweichend vom Tarif</legend>${check("ownBooks", "Eigene Anzahl Notizbücher", c.books !== undefined)}${number("books", "Notizbücher", c.books, "Leer: unbegrenzt")}${number("storage", "Speicher je Konto in GB", c.storage === undefined ? "" : c.storage / GB, "Leer: wie im Tarif")}
     ${check("ownFeatures", "Eigene Funktionen", !!c.features)}${Object.entries(featureNames).map(([k, t]) => check("features", t, (c.features ?? l.features).includes(k), k)).join("")}</fieldset>`,
    "Lizenz speichern", x.id)}</details>`;
}
const search = (label) => `<form class="row" data-form="search"><input type="search" name="query" value="${esc(query)}" aria-label="${label}" placeholder="${label}" class="grow"><button type="submit">Suchen</button></form>`;
const rows = {
  einrichtungen: (o) =>
    `<div class="entry"><div class="row"><span class="grow"><strong>${esc(o.title)}</strong>${o.handle ? " · @" + esc(o.handle) : ""}<br><small>${o.accounts} aktive Konten · ${licenseText(o.license)}${o.disabled ? " · gesperrt" : ""}</small></span>${btn(o.disabled ? "Entsperren" : "Sperren", "lockOrg", o.id)}</div>${licenseForm(o, true)}</div>`,
  konten: (u) =>
    `<div class="entry"><div class="row"><span class="grow"><strong>${esc(u.name)}</strong> · ${esc(u.login)}<br><small>${u.org ? esc(u.orgTitle) : "Privat · " + licenseText(u.license)}${u.disabled ? " · gesperrt" : ""}</small></span>${btn(u.disabled ? "Entsperren" : "Sperren", "lockUser", u.id)}</div>${u.org ? "" : licenseForm(u, false)}</div>`,
  protokoll: (x) =>
    `<div class="row line"><small>${new Date(x.at * 1000).toLocaleString("de-DE")}</small><span class="grow"><strong>${esc(x.action)}</strong> ${esc(x.target)} ${esc(x.detail)}</span><small>${esc(x.actor)}</small></div>`,
};
const ops = { einrichtungen: "operatorOrgs", konten: "operatorAccounts", protokoll: "operatorLog" };
async function more() {
  const r = await api(ops[tab], { query, after: after ?? undefined });
  after = r.after;
  shown.push(...r.list);
  $("#list").insertAdjacentHTML("beforeend", r.list.map(rows[tab]).join(""));
  if (!shown.length) $("#list").textContent = "Keine Einträge.";
  $("#more").hidden = !after;
}
const listed = (head) => `${head}<article><div id="list"></div><div class="row" id="more" hidden>${btn("Weitere laden", "more")}</div></article>`;
function planForm(p = {}) {
  return `<details><summary>${p.id ? `${esc(p.title)} · ${p.price === null ? "ohne Preis" : euro(p.price)}${p.public ? "" : " · nicht öffentlich"}` : "Neuer Tarif …"}</summary>${form("plan",
    (p.id ? "" : field("id", "Kennung", 'required maxlength="40" pattern="[a-z0-9\\-]+"', "Bleibt fest, zum Beispiel privat-plus")) +
    field("title", "Name", `required maxlength="60" value="${esc(p.title)}"`) +
    select("audience", "Für", [["private", "Privatpersonen"], ["org", "Einrichtungen, Preis je Konto"]], p.audience) +
    number("price", "Endpreis in Euro", p.price == null ? "" : p.price / 100, "Leer: auf Anfrage, nicht buchbar") +
    select("interval", "Abrechnung", [["month", "im Monat"], ["year", "im Jahr"]], p.interval) +
    number("books", "Notizbücher je Konto", p.books, "Leer: unbegrenzt") +
    number("storage", "Speicher je Konto in GB", p.storage == null ? "" : +(p.storage / GB).toFixed(3), "Leer: SYNC_QUOTA_MB des Servers") +
    `<fieldset><legend>Funktionen</legend>${Object.entries(featureNames).map(([k, t]) => check("features", t, p.features?.includes(k), k)).join("")}</fieldset>` +
    field("text", "Beschreibung", `maxlength="500" value="${esc(p.text)}"`) + check("public", "Öffentlich anbieten", p.public),
    "Tarif speichern", p.id)}</details>`;
}
const views = {
  async start() {
    const o = await api("operatorOverview"), n = (x) => x.toLocaleString("de-DE");
    return `${o.todo.length ? `<article class="todo"><h2>Noch zu erledigen</h2>${o.todo.map(([t, text]) => `<div class="row line"><span class="grow">${esc(text)}</span>${btn("Öffnen", "tab", t)}</div>`).join("")}</article>` : ""}
     <article><h2>Stand</h2>${[["Konten", n(o.accounts)], ["davon Privatpersonen", n(o.private)], ["Einrichtungen", n(o.orgs)], ["Medien auf dem Server", size(o.media)], ["Registrierung", o.signup ? "offen" : "geschlossen"]]
       .map(([k, v]) => `<div class="row line"><span class="grow">${k}</span><strong>${v}</strong></div>`).join("")}</article>
     <article><h2>Lizenzen</h2>${o.licenses.map((l) => `<div class="row line"><span class="grow">${esc(l.title)} · ${stateNames[l.state]}</span><strong>${n(l.count)}</strong></div>`).join("") || "Keine."}<p class="muted">Privatpersonen ohne eigene Lizenz nutzen den Tarif „Frei“.</p></article>`;
  },
  einrichtungen: () => listed(search("Name oder Kürzel") + `<details><summary>Einrichtung anlegen …</summary>${form("create",
    '<input type="hidden" name="kind" value="org">' + field("title", "Name der Einrichtung", 'required maxlength="150"') + field("handle", "Kürzel", 'required maxlength="30" pattern="[A-Za-z0-9\\-]{2,30}"', "Steht in allen Kontonamen: anna.mueller@kuerzel") +
    field("name", "Name der Administration", 'required maxlength="150"') + field("login", "Kontoname oder E-Mail-Adresse", 'required maxlength="150" autocapitalize="none"', "Kontonamen bekommen das Kürzel angehängt") + number("seats", "Plätze", 30, "", "required"), "Anlegen")}</details>`),
  konten: () => listed(search("Name, Kontoname oder E-Mail-Adresse") + `<details><summary>Privatperson anlegen …</summary>${form("create",
    '<input type="hidden" name="kind" value="private">' + field("name", "Name", 'required maxlength="150"') + field("login", "E-Mail-Adresse", 'type="email" required maxlength="150"'), "Anlegen")}</details>`),
  protokoll: () => listed(""),
  tarife: () => plans.map(planForm).join("") + planForm(),
  async einstellungen() {
    const s = await api("operatorSettings"), m = s.mail;
    return `<article><h2>Registrierung</h2>${s.missing.length ? `<p class="warn">Zum Einschalten fehlt noch: ${esc(s.missing.join(", "))}.</p>` : ""}${form("settings",
      check("signup", "Privatpersonen können sich selbst registrieren", s.signup) + check("signupOrg", "Auch Einrichtungen können sich selbst registrieren", s.signupOrg) +
      number("trialDays", "Testzeitraum für Einrichtungen in Tagen", s.trialDays, "", "required") + number("trialSeats", "Plätze im Testzeitraum", s.trialSeats, "", "required"), "Speichern")}</article>
     <article><h2>E-Mail-Versand</h2>${m.fixed ? "<p>Festgelegt über SMTP_URL und MAIL_FROM des Servers.</p>" : `<p class="muted">Die Verbindung ist immer verschlüsselt. Das Passwort wird verschlüsselt gespeichert und nicht wieder angezeigt.</p>` + form("mail",
      field("host", "Server", `required maxlength="200" value="${esc(m.host)}" placeholder="smtp.example.org" autocapitalize="none"`) + number("port", "Port", m.port, "", "required") +
      select("security", "Verschlüsselung", [["tls", "TLS (meist Port 465)"], ["starttls", "STARTTLS (meist Port 587)"]], m.security) +
      field("user", "Benutzer", `maxlength="200" value="${esc(m.user)}" autocomplete="off" autocapitalize="none"`) +
      field("password", "Passwort des Postfachs", `type="password" maxlength="500" autocomplete="new-password" placeholder="${m.password ? "hinterlegt" : ""}"`, m.password ? "Leer lassen, um das hinterlegte zu behalten" : "") +
      field("from", "Absender", `required maxlength="250" value="${esc(m.from)}" placeholder="Notizwerk &lt;post@example.org&gt;"`) + ownPassword("current", "Dein Betreiberpasswort"), "Speichern")}
      ${m.ready ? form("mailTest", field("to", "Testmail an", 'type="email" required maxlength="150"'), "Testmail senden") : ""}</article>
     <article><h2>Zahlung mit Stripe</h2>${s.stripe.fixed ? "<p>Schlüssel sind über die Umgebung des Servers festgelegt.</p>" : form("stripe",
      field("key", "Geheimer Schlüssel", `type="password" maxlength="300" autocomplete="off" placeholder="${s.stripe.key ? "hinterlegt" : "sk_…"}"`) +
      field("webhook", "Webhook-Geheimnis", `type="password" maxlength="300" autocomplete="off" placeholder="${s.stripe.webhook ? "hinterlegt" : "whsec_…"}"`) + ownPassword("current", "Dein Betreiberpasswort"), "Speichern")}
      <p class="muted">Webhook-Adresse bei Stripe: <code>${esc(location.origin)}/stripe</code><br>Ereignisse: checkout.session.completed, customer.subscription.created, customer.subscription.updated, customer.subscription.deleted, invoice.paid, invoice.payment_failed</p></article>`;
  },
  async texte() {
    const { pages } = await api("operatorLegal");
    return `<p class="warn">Vorlage, bitte rechtlich prüfen lassen. Angaben in [eckigen Klammern] ersetzen oder löschen. Vorher steht auf der Seite nur „folgt noch“.</p>` + pages.map((p) =>
      `<details><summary>${esc(p.title)} · ${p.gaps.length ? p.gaps.length + (p.gaps.length === 1 ? " Lücke" : " Lücken") : "vollständig"}</summary>${p.gaps.length ? `<ul class="gaps">${p.gaps.map((g) => `<li><mark>${esc(g)}</mark></li>`).join("")}</ul>` : ""}${form("legal", `<label>Text<textarea name="text" rows="24" maxlength="60000">${esc(p.text)}</textarea></label>`, "Speichern", p.id)}</details>`).join("");
  },
};
async function show(next = tab) {
  if (next !== tab) query = "";
  tab = next;
  shown = [];
  after = null;
  if (["tarife", "einrichtungen", "konten"].includes(tab)) ({ plans } = await api("operatorPlans"));
  const body = await views[tab]();
  main.innerHTML = `<h1>Verwaltung</h1><div class="tabs" role="group" aria-label="Bereiche">${Object.entries(tabs).map(([k, t]) => `<button type="button" data-do="tab" data-id="${k}" ${k === tab ? 'class="active" aria-current="page"' : ""}>${t}</button>`).join("")}</div><div class="admin">${body}</div>`;
  history.replaceState(null, "", "#" + tab);
  if (ops[tab]) await more();
}
const saved = async (text = "Gespeichert.") => {
  const y = scrollY;
  await show();
  scrollTo(0, y);
  msg(text);
};
async function lock(id, key) {
  const x = shown.find((e) => e.id === id), disabled = !x.disabled;
  if (disabled && !confirm(`„${x.title ?? x.name}“ sperren? ${key === "org" ? "Alle Konten der Einrichtung verlieren" : "Das Konto verliert"} sofort den Zugang. Die Daten bleiben erhalten.`)) return;
  await api("operatorLock", { [key]: id, disabled });
  await saved(disabled ? "Gesperrt." : "Entsperrt.");
}
actions(
  {
    async search(d) {
      query = d.get("query");
      await show();
    },
    async create(d) {
      const r = await api("operatorCreate", { ...Object.fromEntries(d), seats: d.has("seats") ? Number(d.get("seats")) : undefined });
      await show();
      $(".admin").insertAdjacentHTML("afterbegin", `<article><h2>Angelegt</h2><p>Benutzername <code>${esc(r.login)}</code><br>Startpasswort <code>${esc(r.password)}</code></p><p class="muted">Das Startpasswort erscheint nur jetzt. Bei der ersten Anmeldung wird es geändert.</p></article>`);
    },
    async license(d, f) {
      const custom = {};
      if (d.has("ownBooks")) custom.books = amount(d, "books");
      if (d.get("storage")) custom.storage = amount(d, "storage", GB);
      if (d.has("ownFeatures")) custom.features = d.getAll("features");
      const x = shown.find((e) => e.id === f.dataset.id);
      // The chosen day still counts.
      const until = x.license.subscription ? x.license.until : d.get("until") ? Math.floor(new Date(d.get("until") + "T23:59:59").getTime() / 1000) + 1 : 0;
      await api("operatorLicense", { [tab === "konten" ? "user" : "org"]: x.id, plan: d.get("plan"), until, seats: x.license.subscription ? x.license.seats : amount(d, "seats"), note: d.get("note"), custom });
      await saved();
    },
    async plan(d, f) {
      await api("operatorSavePlan", {
        id: f.dataset.id || d.get("id"), title: d.get("title"), audience: d.get("audience"), interval: d.get("interval"), text: d.get("text"),
        price: amount(d, "price", 100), books: amount(d, "books"), storage: amount(d, "storage", GB), features: d.getAll("features"), public: d.has("public"),
      });
      await saved();
    },
    async settings(d) {
      await api("operatorSaveSettings", { signup: d.has("signup"), signupOrg: d.has("signupOrg"), trialDays: amount(d, "trialDays"), trialSeats: amount(d, "trialSeats") });
      await saved();
    },
    async mail(d) {
      await api("operatorMail", { ...Object.fromEntries(d), port: Number(d.get("port")) });
      await saved("Gespeichert. Prüfe den Versand mit einer Testmail.");
    },
    async mailTest(d) {
      msg("Sende …");
      await api("operatorMailTest", { to: d.get("to") });
      msg("Testmail gesendet. Sieh im Postfach nach.");
    },
    async stripe(d) {
      await api("operatorStripe", Object.fromEntries(d));
      await saved();
    },
    async legal(d, f) {
      const { gaps } = await api("operatorSaveLegal", { page: f.dataset.id, text: d.get("text") });
      await saved(gaps.length ? `Gespeichert. Noch ${gaps.length} offen, die Seite bleibt verborgen.` : "Gespeichert und öffentlich.");
    },
  },
  { tab: show, more, lockOrg: (id) => lock(id, "org"), lockUser: (id) => lock(id, "user") },
);
run(async () => {
  const { user } = await api("me").catch(() => ({}));
  if (!user?.operator || user.reset) {
    main.innerHTML = '<article class="login"><h1>Verwaltung</h1><p>Nur für den Betreiber. Bitte mit dem Betreiberkonto anmelden.</p><p><a class="button primary" href="/">Zur Anmeldung</a></p></article>';
    return;
  }
  navigate(user);
  const wanted = location.hash.slice(1);
  await show(Object.hasOwn(tabs, wanted) ? wanted : "start");
});
