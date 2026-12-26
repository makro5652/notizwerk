// Sign up, confirm, new password, the own account and the legal pages. The address decides which one.
import { $, actions, api, check, day, esc, featureNames, field, msg, navigate, newPassword, ownPassword, planLine, priceOf, run, size, stateNames } from "/gemeinsam.js";
const main = $("main"), path = location.pathname;
const card = (title, body) => (main.innerHTML = `<article class="login"><h1>${title}</h1>${body}</article>`);
const form = (name, body, label) => `<form data-form="${name}">${body}<button type="submit">${label}</button></form>`;
let user, account;

function signup(site) {
  const org = site.signupOrg;
  card("Konto erstellen", !site.signup
    ? '<p>Die Registrierung ist zurzeit geschlossen.</p><p><a href="/">Zur Anmeldung</a></p>'
    : `<p>Kostenlos: ${esc(planLine(site.plans.find((p) => p.id === "frei") ?? site.plans[0]))}.</p>` +
      form("signup",
        (org ? `<label>Für wen?<select name="kind"><option value="private">Für mich</option><option value="org">Für eine Schule oder Einrichtung</option></select></label>
          <div id="org" hidden>${field("title", "Name der Einrichtung", 'maxlength="150"')}${field("handle", "Kürzel", 'maxlength="30" pattern="[A-Za-z0-9\\-]{2,30}"', "Steht in allen Kontonamen, zum Beispiel anna.mueller@kuerzel.")}</div>` : "") +
        field("name", "Name", 'required maxlength="150" autocomplete="name"') +
        field("email", "E-Mail-Adresse", 'type="email" required maxlength="150" autocomplete="email"') +
        newPassword("password", "Passwort") +
        check("terms", '<span>Ich stimme den <a href="/agb" target="_blank">AGB</a> zu und habe die <a href="/datenschutz" target="_blank">Datenschutzerklärung</a> gelesen.</span>').replace("<input", "<input required"),
        "Konto erstellen") +
      '<p><a href="/">Ich habe schon ein Konto</a></p>');
  const kind = $("[name=kind]");
  if (kind) kind.onchange = () => {
    $("#org").hidden = kind.value !== "org";
    for (const i of $("#org").querySelectorAll("input")) i.required = kind.value === "org";
  };
}
const forgot = () =>
  card("Neues Passwort anfordern", `<p>Du bekommst einen Link an deine E-Mail-Adresse. Passwörter von Schulkonten ohne E-Mail-Adresse setzt die Administration deiner Schule zurück.</p>` +
    form("forgot", field("email", "E-Mail-Adresse", 'type="email" required maxlength="150" autocomplete="email"'), "Link anfordern"));

const meter = (label, used, limit, show) =>
  `<div class="row line"><span class="grow">${label}</span><strong>${show(used)}${limit === null ? "" : " von " + show(limit)}</strong>${limit === null ? "" : `<progress max="${limit || 1}" value="${Math.min(used, limit)}" aria-label="${label}"></progress>`}</div>`;
async function overview() {
  ({ user } = await api("me"));
  if (user.reset) return (location.href = "/");
  const [own, site] = await Promise.all([api("account"), api("site")]);
  account = own;
  navigate(user);
  const l = account.license, may = account.billing.may;
  const plans = may ? site.plans.filter((p) => p.audience === (user.org ? "org" : "private")) : [];
  main.innerHTML = `<h1>Konto</h1>
   <article><h2>${esc(user.name)}</h2>
    <div class="row line"><span class="grow">Anmeldung mit</span><strong>${esc(user.login)}</strong></div>
    ${user.org ? `<div class="row line"><span class="grow">Einrichtung</span><strong>${esc(user.org.title)}</strong></div>` : ""}
    <div class="row line"><span class="grow">Tarif</span><strong>${esc(l.title)}</strong><span class="tag ${l.state === "active" ? "reviewed" : "returned"}">${stateNames[l.state]}${l.until ? (l.state === "ended" ? " seit " : " bis ") + day(l.until) : ""}</span></div>
    ${meter("Notizbücher auf dem Server", l.booksUsed, l.books, (n) => n.toLocaleString("de-DE"))}
    ${meter("Speicher", l.used, l.storage, size)}
    ${user.org && may ? meter("Konten der Einrichtung", l.seatsUsed, l.seats, (n) => n.toLocaleString("de-DE")) : ""}
    <p class="muted">Enthalten: ${l.features.map((f) => featureNames[f]).join(", ")}.</p>
    ${l.features.includes("webapp") ? '<a class="button primary" href="/app/">Notizwerk im Browser öffnen</a>' : ""}</article>
   ${plans.length || account.billing.portal ? `<article><h2>Tarife</h2><div class="plans">${plans.map((p) => {
     const mine = p.id === l.plan;
     return `<section><h3>${esc(p.title)}</h3><p class="price">${priceOf(p)}</p><p>${esc(planLine(p))}</p><ul>${p.features.map((f) => `<li>${featureNames[f]}</li>`).join("")}</ul><p class="muted">${esc(p.text)}</p>${
       mine ? '<span class="tag">Dein Tarif</span>' : p.price > 0 && account.billing.payment
         ? form("checkout", `<input type="hidden" name="plan" value="${esc(p.id)}">${user.org ? field("seats", "Anzahl Konten", `type="number" min="${l.seatsUsed}" max="10000" value="${l.seatsUsed}" required`) : ""}`, "Buchen")
         : ""}</section>`;
   }).join("")}</div>${account.billing.portal ? '<div class="row"><button type="button" data-do="portal">Zahlung und Rechnungen</button></div>' : ""}</article>` : ""}
   <details><summary>Passwort ändern</summary>${form("password", ownPassword("current", "Aktuelles Passwort") + newPassword(), "Passwort speichern")}<p class="muted">Alle Geräte melden sich danach neu an.</p></details>
   ${account.mail ? `<details><summary>E-Mail-Adresse ändern</summary>${form("changeEmail", field("email", "Neue E-Mail-Adresse", 'type="email" required maxlength="150"') + ownPassword(), "Bestätigung senden")}</details>` : ""}
   <details><summary>Meine Daten herunterladen</summary><p>Kontodaten und der Inhalt der abgeglichenen Hefte als eine Datei. Bilder, PDFs und Aufnahmen exportierst du in der App.</p><button type="button" data-do="export">Herunterladen</button></details>
   <details><summary>Konto löschen</summary>${account.deletable
     ? `<p>Das Konto, alle Hefte und Medien auf dem Server und ein laufendes Abo enden sofort. Das lässt sich nicht rückgängig machen. Hefte in der App bleiben auf deinen Geräten.</p>` + form("deleteAccount", ownPassword(), "Endgültig löschen")
     : `<p>${user.org ? "Dieses Konto verwaltet deine Einrichtung." : "Das Konto des Betreibers lässt sich hier nicht löschen."}</p>`}</details>`;
}
async function exportAll() {
  const data = await api("exportAccount");
  for (const b of data.books) {
    b.entries = [];
    for (let since = 0, more = true; more; ) {
      const r = await api("pull", { books: [{ id: b.id, born: b.born, since }] }), got = r.books[0];
      if (got?.gone) break;
      b.entries.push(...(got?.entries ?? []));
      since = got?.since ?? since;
      more = r.more;
    }
  }
  const link = document.createElement("a");
  link.href = URL.createObjectURL(new Blob([JSON.stringify(data)], { type: "application/json" }));
  link.download = "Notizwerk-Daten.json";
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 3000);
}
const done = (title, text) => card(title, `<p>${text}</p><p><a class="button primary" href="/">Zur Anmeldung</a></p>`);
actions(
  {
    async signup(d) {
      await api("signup", { ...Object.fromEntries(d), kind: d.get("kind") ?? "private", terms: d.has("terms") });
      card("Fast fertig", `<p>Wir haben eine Nachricht an <strong>${esc(d.get("email"))}</strong> geschickt. Öffne den Link darin, um das Konto zu bestätigen. Er gilt 48 Stunden.</p><p>Nichts angekommen? Sieh im Spam-Ordner nach.</p>`);
    },
    async forgot(d) {
      await api("forgot", { email: d.get("email") });
      card("Nachricht unterwegs", "<p>Falls es ein Konto mit dieser Adresse gibt, ist ein Link unterwegs. Er gilt eine Stunde.</p>");
    },
    async confirm(d) {
      const { login } = await api("confirm", { token: location.hash.slice(1), password: d.get("password") });
      history.replaceState(null, "", path);
      done("Adresse bestätigt", `Melde dich mit <strong>${esc(login)}</strong> und deinem Passwort an.`);
    },
    async recover(d) {
      await api("recover", { token: location.hash.split("/")[1], password: d.get("password") });
      history.replaceState(null, "", "/konto");
      done("Passwort gespeichert", "Melde dich jetzt mit dem neuen Passwort an.");
    },
    async password(d) {
      await api("password", Object.fromEntries(d));
      await overview();
      msg("Passwort geändert.");
    },
    async changeEmail(d, f) {
      await api("changeEmail", Object.fromEntries(d));
      f.reset();
      msg("Öffne den Link in der Nachricht an die neue Adresse. Bis dahin gilt die alte.");
    },
    async checkout(d) {
      location.href = (await api("checkout", { plan: d.get("plan"), seats: d.has("seats") ? Number(d.get("seats")) : undefined })).url;
    },
    async deleteAccount(d) {
      if (!confirm("Konto und alle Hefte auf dem Server endgültig löschen?")) return;
      await api("deleteAccount", { password: d.get("password") });
      $("nav").innerHTML = "";
      card("Konto gelöscht", "<p>Alle Daten dieses Kontos wurden vom Server entfernt.</p>");
    },
  },
  { portal: async () => (location.href = (await api("portal")).url), export: exportAll },
);
async function start() {
  const hash = location.hash.slice(1);
  if (["/impressum", "/datenschutz", "/agb"].includes(path)) {
    const { title, text } = await api("legal", { page: path.slice(1) });
    document.title = "Notizwerk · " + title;
    main.innerHTML = `<article class="legalText"><h1>${title}</h1><div class="body">${text === null ? "Diese Seite folgt noch." : esc(text)}</div></article>`;
  } else if (path === "/registrieren") {
    if (!hash) return signup(await api("site"));
    card("Adresse bestätigen", "<p>Gib das Passwort deines Notizwerk-Kontos ein. Bei einem neuen Konto ist es das, das du eben gewählt hast.</p>" + form("confirm", ownPassword(), "Bestätigen"));
  } else if (hash === "vergessen") forgot();
  else if (hash.startsWith("neu/")) card("Neues Passwort", form("recover", newPassword(), "Passwort speichern"));
  else {
    try {
      await overview();
    } catch (e) {
      if (e.status !== 401) throw e;
      return card("Konto", '<p>Bitte zuerst anmelden.</p><p><a class="button primary" href="/">Zur Anmeldung</a></p>');
    }
    if (hash === "bezahlt") {
      history.replaceState(null, "", path);
      msg("Danke. Der neue Tarif gilt, sobald die Zahlung bestätigt ist, meist nach wenigen Sekunden.");
    }
  }
}
window.onhashchange = () => run(start);
run(start);
