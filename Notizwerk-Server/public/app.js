const $ = (s) => document.querySelector(s),
  main = $("main"),
  nav = $("nav");
const esc = (x) =>
  String(x ?? "").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ],
  );
const roles = {
    admin: "Administration",
    teacher: "Lehrkraft",
    student: "Schüler/in",
  },
  states = {
    open: "In Arbeit",
    submitted: "Abgegeben",
    returned: "Zur Überarbeitung",
    reviewed: "Korrigiert",
  };
const paths = {
  user: "M20 21v-2a5 5 0 0 0-5-5H9a5 5 0 0 0-5 5v2 M16 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0",
  key: "M5 10h14v11H5z M8 10V7a4 4 0 0 1 8 0v3M12 15v2",
  eye: "M2 12Q12-3 22 12Q12 27 2 12M15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0",
  hide: "M3 3l18 18M2 12q2-4 5-5m4-2q7-1 11 7l-3 4M5 15q5 6 11 3",
  next: "M4 12h16m-7-7 7 7-7 7",
  home: "M4 4h16v16H4zM9 4v16m4-11h3",
  users:
    "M3 20v-1a5 5 0 0 1 5-5h3a5 5 0 0 1 5 5v1M13 7a3.5 3.5 0 1 1-7 0 3.5 3.5 0 1 1 7 0M17 4q6 3 0 7m1 4q4 1 3 5",
  logout: "M11 4H4v16h7M10 12h11m-5-5 5 5-5 5",
  password: "M5 10h14v11H5z M8 10V7a4 4 0 0 1 8 0v3",
  search: "M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0m-2 5 6 6",
  course: "M6 3h13v18H6a2 2 0 0 1 0-4h13M4 19V5a2 2 0 0 1 2-2m3 5h6",
  section: "M8 3 5 21M18 3l-3 18M3 9h18M2 15h18",
  pen: "M4 16 16 4q2-2 4 0t0 4L8 20l-5 1zM14 6l4 4",
  text: "M4 8V4h16v4M12 4v16M8 20h8",
  erase: "M10 20 3 13 14 2l7 7-11 11h11M7 9l7 7",
  undo: "M9 4 3 10l6 6M3 10h10q8 0 8 10",
  print: "M6 9V3h12v6m-12 9H3V9h18v9h-3M6 14h12v7H6z",
  save: "M4 3h13l4 4v14H3V3zM8 3v6h8V3M8 21v-7h8v7",
  refresh: "M20 10a8 8 0 1 0 0 5M20 4v6h-6",
  sun: "M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0M12 1v2m0 18v2M1 12h2m18 0h2M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2",
  moon: "M21 14A9 9 0 0 1 10 3a9 9 0 1 0 11 11",
};
const icons = {
  home: "home",
  users: "users",
  user: "users",
  key: "key",
  password: "key",
  section: "section",
  course: "course",
  pen: "pen",
  text: "text",
  erase: "erase",
  undo: "undo",
  print: "print",
  save: "save",
  backup: "save",
  submit: "export",
  distribute: "export",
  material: "course",
  job: "course",
};
Object.assign(paths, {
  job: paths.course,
  material: paths.course,
  submit: paths.next,
  distribute: paths.next,
  backup: paths.save,
});
const line = (n) =>
  paths[n]
    ? `<svg class="outline" aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[n]}"/></svg>`
    : "";
const ico = (n) =>
  icons[n]
    ? `<img class="glyph" src="/aqua/${icons[n]}.svg" alt="">${line(n)}`
    : paths[n]
      ? `<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[n]}"/></svg>`
      : "";
const art =
  '<img class="art" src="/aqua/notebook.svg" alt=""><img class="art modernMark" src="/aqua/modern.svg" alt="">';
const design = $("#design");
function applyDesign(value) {
  const kind = ["classic", "revu"].includes(value) ? value : "modern";
  document.documentElement.dataset.design = kind;
  design.value = kind;
  const file = kind === "classic" ? "/aqua/notebook.svg" : "/aqua/modern.svg";
  $(".logo").src = file;
  $("link[rel=icon]").href = file;
}
try {
  applyDesign(localStorage.getItem("nwDesign"));
} catch {
  applyDesign("modern");
}
design.onchange = () => {
  applyDesign(design.value);
  appearance(mode);
  try {
    localStorage.setItem("nwDesign", design.value);
  } catch {}
};
const theme = $("#theme");
function appearance(mode) {
  const revu = design.value === "revu";
  theme.hidden = revu;
  document.documentElement.dataset.theme = revu ? "dark" : mode;
  theme.innerHTML = ico(mode === "dark" ? "sun" : "moon") + (mode === "dark" ? "Hell" : "Dunkel");
  theme.title = mode === "dark" ? "Helle Ansicht" : "Dunkle Ansicht";
}
let mode = "light";
try {
  mode = localStorage.getItem("nwTheme") || mode;
} catch {}
appearance(mode);
theme.onclick = () => {
  mode = mode === "dark" ? "light" : "dark";
  appearance(mode);
  try {
    localStorage.setItem("nwTheme", mode);
  } catch {}
};
function filterList(root, label) {
  const box = document.createElement("div");
  box.className = "filter";
  box.innerHTML =
    ico("search") +
    `<input type="search" aria-label="${label}" placeholder="${label}"><kbd>⌘ K</kbd>`;
  const list = root.querySelectorAll(".line");
  if (!list.length) return;
  root.prepend(box);
  box.querySelector("input").oninput = (e) => {
    for (const item of list)
      item.hidden = !item.textContent
        .toLocaleLowerCase()
        .includes(e.target.value.trim().toLocaleLowerCase());
  };
}
document.addEventListener("keydown", (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
    const input = [...document.querySelectorAll(".filter input")].find((x) => !x.closest("details:not([open])")) || $("aside input");
    if (input) {
      e.preventDefault();
      input.focus();
      input.select();
    }
  }
});

const btn = (label, action, id = "", css = "") =>
  `<button type="button" data-do="${action}" data-id="${id}" class="${css}">${ico(label.includes("Aktualisieren") ? "refresh" : action === "next" ? "" : action)}${esc(label)}</button>`;
const field = (name, label, type = "text") =>
  `<input name="${name}" placeholder="${label}" aria-label="${label}" required type="${type}" ${type === "password" ? 'minlength="12" maxlength="256"' : 'maxlength="150"'}>`;
// Without a title the page is named after today, as in the app.
const pageTitle = '<input name="title" placeholder="Titel (ohne Titel: Datum)" aria-label="Titel der Seite" maxlength="150">';
const today = () => new Date().toLocaleDateString("de-DE", { weekday: "long", day: "numeric", month: "long", year: "numeric" });
const form = (action, body, label) =>
  `<form data-form="${action}">${body}<button type="submit">${label}</button></form>`;
let user,
  staff,
  cid,
  cur = "",
  courses = [],
  own = [],
  course,
  users = [],
  dirty = false,
  timer,
  editor,
  locked = false,
  archived = false,
  license;
const msg = (t) => ($("#notice").textContent = t || "");
async function api(op, data = {}) {
  const r = await fetch("/api", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Notizwerk": "1" },
    body: JSON.stringify({ op, api: 2, ...data }),
  });
  const v = await r.json();
  if (!r.ok) throw Error(v.error);
  return v;
}
async function run(fn) {
  if (locked) return;
  locked = true;
  document.body.setAttribute("aria-busy", "true");
  msg();
  try {
    await fn();
  } catch (e) {
    msg(e.message);
  } finally {
    locked = false;
    document.body.removeAttribute("aria-busy");
  }
}
function leave() {
  if (dirty && !confirm("Ungesicherte Änderungen verwerfen?")) return false;
  clearTimeout(timer);
  dirty = false;
  editor = null;
  return true;
}
window.onbeforeunload = (e) => {
  if (dirty) {
    e.preventDefault();
    e.returnValue = true;
  }
};
function login() {
  nav.innerHTML = "";
  document.body.dataset.page = "login";
  main.innerHTML = `<div class="entrance"><div class="scene">${art}<div class="caption">Notizwerk</div><div class="subline">Dein digitales Notizbuch</div></div>
 <article class="login">

 <h1>Anmelden</h1><p>Mit deinem Notizwerk-Konto.</p>
 <form data-form="login">
 <label>Benutzername<span>${ico("user")}<input name="login" autocomplete="username" autocapitalize="none" placeholder="Benutzername oder E-Mail" required maxlength="150"></span></label>
 <label>Passwort<span>${ico("key")}<input name="password" type="password" autocomplete="current-password" placeholder="Dein Passwort" required minlength="12" maxlength="256"><button type="button" id="reveal" aria-label="Passwort anzeigen">${ico("eye")}</button></span></label>
 <button type="submit">Anmelden ${ico("next")}</button>
 </form>
 <p id="signup" hidden><a href="/registrieren">Konto erstellen</a></p>
 <p><a href="/code">Mit einem Code ansehen, ohne Konto</a></p>
 <details><summary>Hilfe bei der Anmeldung</summary>Mit E-Mail-Adresse angemeldet? <a href="/konto#vergessen">Neues Passwort anfordern</a>. Zugangsdaten einer Schule vergibt deren Administration und setzt auch vergessene Passwörter zurück.</details>
 <p class="legal"><a href="/impressum">Impressum</a> · <a href="/datenschutz">Datenschutz</a> · <a href="/agb">AGB</a></p>
 </article></div>`;
  api("site").then((s) => s.signup && $("#signup")?.removeAttribute("hidden"), () => {});
  $("#reveal").onclick = (e) => {
    const b = e.currentTarget,
      i = b.previousElementSibling,
      hidden = i.type === "password";
    i.type = hidden ? "text" : "password";
    b.innerHTML = ico(hidden ? "hide" : "eye");
    b.setAttribute(
      "aria-label",
      hidden ? "Passwort verbergen" : "Passwort anzeigen",
    );
  };
}
function password() {
  document.body.dataset.page = "password";
  main.innerHTML =
    '<article class="login"><h2>Passwort ändern</h2><p>Mindestens 12 Zeichen verwenden.</p>' +
    form(
      "password",
      field("current", "Aktuelles Passwort", "password") +
        field("password", "Neues Passwort", "password"),
      "Passwort speichern",
    ) +
    "</article>";
}
async function start(v) {
  user = v.user;
  license = v.license;
  staff = user.role !== "student";
  cid = course = null;
  cur = "";
  nav.innerHTML =
    `<span class="profile">${esc(user.name)}</span>` +
    (user.reset
      ? ""
      : btn("Kurse", "home") +
        (staff ? btn("Nutzer", "users") : "") +
        btn("Passwort", "password") +
        '<a class="button" href="/konto">Konto</a>' +
        (user.operator ? '<a class="button" href="/verwaltung">Verwaltung</a>' : "")) +
    btn("Abmelden", "logout");
  if (user.reset) return password();
  await follow();
}
// The way into the app, in the browser.
const webapp = () =>
  license?.features.includes("webapp") ? '<a class="button primary webapp" href="/app/">Notizwerk im Browser öffnen</a>' : "";
// Opens the address of the page. Without a course the server knows where the node is.
async function follow() {
  let [id, key = ""] = location.hash.slice(1).split("/");
  if (id && !key) {
    const list = (await api("courses")).courses.concat(staff ? (await api("courses", { archived: true })).courses : []);
    if (!list.some((c) => c.id === id))
      [id, key] = await api("find", { id }).then((v) => [v.course, id], (e) => (msg(e.message), ["", ""]));
  }
  await load(id || undefined);
  if (key && !exists(key)) msg("Nicht freigegeben.");
  await go(key);
}
async function accounts() {
  document.body.dataset.page = "users";
  users = (await api("users")).users;
  const admin = user.role === "admin";
  main.innerHTML =
    `<h1>${admin ? "Nutzerverwaltung" : "Schülerkonten"}</h1><article>${picker()}<div id="reset"></div></article>` +
    (admin
      ? "<article><h2>Einzelnes Konto mit eigenem Benutzernamen</h2>" +
        form(
          "createUser",
          field("name", "Anzeigename") +
            field("login", "Benutzername") +
            '<select name="role" aria-label="Rolle"><option value="teacher">Lehrkraft</option><option value="student">Schüler/in</option></select>' +
            field("password", "Startpasswort (12+)", "password"),
          "Konto anlegen",
        ) + "</article>"
      : "");
  drawHits();
}
// Finds people by name, login and class. Used for the accounts and for the members of a course.
const seek = { text: "", cls: "" };
const plain = (t) => t.toLocaleLowerCase("de").normalize("NFD").replace(/\p{M}/gu, "");
const inCourse = () => document.body.dataset.page === "home";
const isMember = (u) => course.members.some((m) => m.id === u.id);
function picker() {
  const classes = [...new Set(users.map((u) => u.class).filter(Boolean))]
    .sort((a, b) => a.localeCompare(b, "de", { numeric: true }));
  if (!classes.includes(seek.cls)) seek.cls = "";
  return `<div class="row"><div class="filter grow">${ico("search")}<input type="search" id="seek" autocomplete="off" aria-label="Name, Benutzername oder Klasse suchen" placeholder="Name, Benutzername oder Klasse suchen" value="${esc(seek.text)}"></div>
    ${classes.length ? `<select id="seekClass" aria-label="Klasse"><option value="">Alle Klassen</option>${classes.map((c) => `<option ${c === seek.cls ? "selected" : ""}>${esc(c)}</option>`).join("")}</select>` : ""}
    ${btn("Neues Schülerkonto …", "newPupil")}${btn("Liste einfügen …", "importPupils")}</div><div id="hits" aria-live="polite"></div>`;
}
function matches() {
  const words = plain(seek.text).split(/\s+/).filter(Boolean);
  return users.filter((u) => {
    if (inCourse() && (u.role === "admin" || u.id === course.course.owner)) return false;
    // Without a search the course shows who is in it.
    if (inCourse() && !words.length && !seek.cls) return isMember(u);
    const t = plain(`${u.name} ${u.login} ${u.class}`);
    return (!seek.cls || u.class === seek.cls) && words.every((w) => t.includes(w));
  });
}
const missing = () => matches().filter((u) => u.role === "student" && !u.disabled && !isMember(u));
function drawHits() {
  const box = $("#hits");
  if (!box) return;
  const list = matches(), admin = user.role === "admin", most = 50;
  const buttons = (u) => {
    if (inCourse()) return isMember(u) ? (u.role === "student" && !u.disabled && !archived ? btn("Passwort zurücksetzen", "resetPupil", u.id) : "") + btn("Entfernen", "member", u.id) : u.disabled ? "" : btn("Hinzufügen", "member", u.id, "primary");
    if (!admin || u.role === "admin") return "";
    return (u.role === "student" ? btn("Klasse …", "setClass", u.id) : "") +
      btn(u.disabled ? "Aktivieren" : "Sperren", "disable", u.id) + btn("Passwort zurücksetzen", "reset", u.id) + btn("Löschen …", "deleteUser", u.id);
  };
  const open = inCourse() && (seek.text.trim() || seek.cls) ? missing().length : 0;
  box.innerHTML =
    (open > 1 ? `<div class="row line"><span class="grow">${list.length} Treffer</span>${btn(`Alle ${open} hinzufügen`, "addAll", "", "primary")}</div>` : "") +
    list.slice(0, most).map((u) =>
      `<div class="row line"><span class="grow"><strong>${esc(u.name)}</strong>${u.class ? " · " + esc(u.class) : ""}<br><small>${esc(u.login)}${u.role === "student" ? "" : " · " + roles[u.role]}${u.disabled ? " · gesperrt" : u.reset ? " · Startpasswort aktiv" : ""}</small></span>${buttons(u)}</div>`).join("") +
    (list.length > most ? `<p class="muted">${most} von ${list.length} angezeigt. Suche eingrenzen, um weitere zu sehen.</p>` : "") +
    (list.length ? "" : `<p class="muted">${seek.text.trim() || seek.cls ? "Niemand gefunden." : inCourse() ? "Noch niemand im Kurs. Namen oder Klasse suchen." : "Noch keine Konten."}</p>`);
}
document.addEventListener("input", (e) => {
  if (e.target.id === "seek") seek.text = e.target.value;
  else if (e.target.id === "seekClass") seek.cls = e.target.value;
  else return;
  drawHits();
});
// Draws the current page again, ready for the next name.
async function again() {
  const kept = [...main.querySelectorAll("details[data-key][open]")].map((x) => x.dataset.key);
  await (inCourse() ? home() : accounts());
  for (const x of main.querySelectorAll("details[data-key]")) x.open = kept.includes(x.dataset.key);
  $("#seek")?.focus();
  $("#seek")?.select();
}
const classField = (value) =>
  `<label>Klasse<input name="class" maxlength="20" autocomplete="off" value="${esc(value)}"></label>`;
async function newPupil() {
  const data = await ask(
    "Neues Schülerkonto",
    `<label>Vor- und Nachname<input name="name" required maxlength="150" autocomplete="off" value="${esc(matches().length ? "" : seek.text.trim())}"></label>${classField(seek.cls)}
     <p class="muted">Benutzername und Startpasswort entstehen automatisch.${inCourse() ? " Das Konto kommt gleich in diesen Kurs." : ""}</p>`,
    "Konto anlegen",
  );
  if (!data) return;
  const args = { course: inCourse() ? cid : undefined, list: [{ name: data.get("name"), class: data.get("class") }] };
  let [p] = (await api("createUsers", args)).list;
  if (p.known) {
    const more = await ask(
      "Dieses Konto gibt es schon",
      `<p>${esc(p.name)} · ${esc(p.class || "ohne Klasse")}${p.login ? " · " + esc(p.login) : ""}</p><p>${inCourse() && !p.unclear ? "Das vorhandene Konto ist jetzt im Kurs. " : ""}Ist eine andere Person mit gleichem Namen gemeint?</p>`,
      "Weiteres Konto anlegen",
    );
    if (!more) return again();
    [p] = (await api("createUsers", { ...args, again: true })).list;
  }
  seek.text = "";
  await handOut([p]);
  await again();
}
const layouts = [["nk", "Name · Klasse"], ["lfk", "Nachname · Vorname · Klasse"], ["flk", "Vorname · Nachname · Klasse"]];
function readPupils(text, layout, cls) {
  return text.split(/\r?\n/).map((l) => l.split(/[\t;]/).map((c) => c.trim().replace(/^"(.*)"$/, "$1").trim()))
    .filter((c, i) => c.some(Boolean) && !(i === 0 && c.some((x) => /^(klasse|name|nachname)$/i.test(x))))
    .map((c) => ({
      name: layout === "nk" ? c[0] : (layout === "lfk" ? [c[1], c[0]] : [c[0], c[1]]).filter(Boolean).join(" "),
      class: c[layout === "nk" ? 1 : 2] || cls,
    }));
}
async function importPupils() {
  const admin = user.role === "admin", target = inCourse() ? cid : undefined;
  const data = await ask(
    "Liste einfügen",
    `<p class="muted">Zeilen aus Excel oder einer Textdatei einfügen, eine Person je Zeile.${target ? " Alle kommen gleich in diesen Kurs." : ""}</p>
     <label>Spalten<select name="layout">${layouts.map(([v, t]) => `<option value="${v}">${t}</option>`).join("")}</select></label>
     <label>Liste<textarea name="text" required rows="8" placeholder="Anna Muster&#9;7b"></textarea></label>
     <label>Klasse, falls die Spalte fehlt<input name="class" maxlength="20" autocomplete="off"></label>
     ${admin ? box("move", "1", "Klasse vorhandener Konten auf den Stand der Liste bringen (Schuljahreswechsel)") : ""}`,
  );
  if (!data) return;
  const list = readPupils(data.get("text"), data.get("layout"), data.get("class").trim());
  const wrong = list.find((p) => !p.name || p.name.length > 150 || p.class.length > 20);
  if (!list.length || wrong) throw Error(wrong ? `Zeile nicht lesbar: ${wrong.name || "ohne Name"} ${wrong.class}` : "Die Liste ist leer.");
  const ok = await ask(
    `${list.length} ${list.length === 1 ? "Person" : "Personen"} erkannt`,
    `<p>Stimmen Name und Klasse?</p><ul>${list.slice(0, 5).map((p) => `<li><strong>${esc(p.name)}</strong> · ${esc(p.class || "ohne Klasse")}</li>`).join("")}</ul>${list.length > 5 ? `<p class="muted">und ${list.length - 5} weitere</p>` : ""}`,
    "Anlegen",
  );
  if (!ok) return;
  const done = [];
  let error;
  try {
    for (let i = 0; i < list.length; i += 25) {
      msg(`${i} von ${list.length} bearbeitet. Bitte das Fenster offen lassen.`);
      done.push(...(await api("createUsers", { course: target, move: data.has("move"), list: list.slice(i, i + 25) })).list);
    }
    msg("");
  } catch (e) {
    error = `Nach ${done.length} von ${list.length} abgebrochen: ${e.message} Dieselbe Liste noch einmal einfügen, vorhandene Konten werden erkannt.`;
  }
  await handOut(done, error);
  await again();
}
// First passwords are shown once, afterwards they can only be reset.
async function handOut(list, error) {
  const made = list.filter((p) => p.password), unclear = list.filter((p) => p.unclear), known = list.length - made.length - unclear.length;
  const cell = (t) => '"' + String(t ?? "").replace(/^[=+@-]/, "'$&").replaceAll('"', '""') + '"';
  const url = URL.createObjectURL(new Blob(
    ["\ufeff" + [["Name", "Klasse", "Benutzername", "Startpasswort"], ...made.map((p) => [p.name, p.class, p.login, p.password])]
      .map((r) => r.map(cell).join(";")).join("\r\n")],
    { type: "text/csv" },
  ));
  await ask(
    made.length === 1 ? "Konto angelegt" : `${made.length} Konten angelegt`,
    (error ? `<p><strong>${esc(error)}</strong></p>` : "") +
      (made.length
        ? `<p>Startpasswörter erscheinen nur jetzt. Beim ersten Anmelden im Browser wählt jede Person ein eigenes.</p>
          <div class="people"><table><tr><th>Name</th><th>Klasse</th><th>Benutzername</th><th>Startpasswort</th></tr>${made.map((p) => `<tr><td>${esc(p.name)}</td><td>${esc(p.class)}</td><td>${esc(p.login)}</td><td><code>${esc(p.password)}</code></td></tr>`).join("")}</table></div>
          <p><a href="${url}" download="Zugangsdaten.csv">Zugangsdaten für Excel speichern</a></p>`
        : "") +
      (known ? `<p>${known} schon vorhanden${inCourse() ? " und jetzt im Kurs" : ""}.</p>` : "") +
      (unclear.length ? `<p>Nicht zugeordnet, weil es den Namen in anderer Klasse, mehrfach oder gesperrt gibt:</p><ul>${unclear.map((p) => `<li>${esc(p.name)} · vorhanden in ${esc(p.class)}</li>`).join("")}</ul>` : ""),
    "Fertig",
  );
  URL.revokeObjectURL(url);
}
const kinds = { book: "Heft", folder: "Ordner", section: "Abschnitt", page: "Seite" };
const areas = { library: "Inhaltsbibliothek", prep: "Vorbereitung" };
Object.assign(paths, {
  book: paths.course,
  folder: "M3 6h7l2 3h9v11H3z",
  page: "M6 3h9l4 4v14H6zM14 3v5h5",
  archiveList: "M3 4h18v5H3zM5 9v11h14V9M10 13h4",
  link: "M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1",
});
const stored = (key) => {
  try {
    return JSON.parse(localStorage.getItem(key)) ?? [];
  } catch {
    return [];
  }
};
const open = new Set(stored("nwOpen"));
function toggle(key, on = !open.has(key)) {
  on ? open.add(key) : open.delete(key);
  try {
    localStorage.setItem("nwOpen", JSON.stringify([...open]));
  } catch {}
}
// A place is a node, an area ("library", "prep"), a student book ("book:ID") or "" for the course.
// Lookups for one loaded course; a course has thousands of nodes.
const indexes = new WeakMap();
function index() {
  let i = indexes.get(course);
  if (i) return i;
  indexes.set(course, (i = { ids: new Map(), kids: new Map() }));
  for (const n of course.nodes) {
    i.ids.set(n.id, n);
    const key = placeOf(n);
    if (!i.kids.has(key)) i.kids.set(key, []);
    i.kids.get(key).push(n);
  }
  return i;
}
const node = (id) => index().ids.get(id);
const person = (id) => course.members.find((m) => m.id === id)?.name ?? "";
const pupils = () => course.members.filter((m) => m.role === "student");
const placeOf = (n) => n.parent ?? (n.owner ? "book:" + n.owner : n.area);
const kids = (key) => index().kids.get(key) ?? [];
const exists = (key) =>
  !!course && !!key && (key === "library" || (key === "prep" && staff) ||
  (key?.startsWith("book:") ? (staff ? pupils().some((m) => "book:" + m.id === key) : key === "book:" + user.id) : !!node(key)));
const inside = (key) => {
  const n = node(key);
  if (n) return { parent: n.id, area: n.area };
  return { parent: null, area: key.startsWith("book:") ? "student" : key };
};
const shapes = (key) => {
  const at = inside(key), n = node(key);
  return staff ? at.area !== "student" : at.area === "student" && (!n || n.owner === user.id);
};
const placeName = (key) =>
  areas[key] ?? (key.startsWith("book:") ? (staff ? person(key.slice(5)) : "Mein Heft") : node(key).title);
function trail(key) {
  const result = [];
  while (key) {
    result.unshift(key);
    const n = node(key);
    key = n ? placeOf(n) : null;
  }
  return result;
}
function below(key) {
  return kids(key).flatMap((n) => [n, ...below(n.id)]);
}
const address = (key) => location.origin + "/#" + cid + (key ? "/" + key : "");

const newMark = '<span class="new" aria-hidden="true"></span><span class="sr">neu</span>';
// Every place above a new page.
function freshPlaces() {
  const places = new Set();
  for (const n of course.nodes)
    if (n.fresh)
      for (let key = placeOf(n); key && !places.has(key); key = node(key) && placeOf(node(key))) places.add(key);
  return places;
}
const stateMarks = { submitted: "→", returned: "↺", reviewed: "✓" };
// Called only when a page is really on the screen.
async function markSeen(id) {
  const n = course && node(id);
  if (!n?.fresh || document.hidden) return;
  delete n.fresh;
  drawTree();
  await api("seen", { ids: [id] }).catch(() => {});
}
document.addEventListener("visibilitychange", () => editor && markSeen(editor.id));

// Due dates. Times from the server are seconds.
const nowS = () => Date.now() / 1000;
function when(s) {
  const d = new Date(s * 1000);
  return d.toLocaleString("de-DE", {
    weekday: "short", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit",
    ...(d.getFullYear() !== new Date().getFullYear() && { year: "numeric" }),
  });
}
const unfinished = (n) => n.state === "open" || n.state === "returned";
const overdue = (n) => !!n.due && n.due < nowS() && unfinished(n);
const late = (n) => !!n.due && n.handed > n.due;
function dueHint(n) {
  const days = Math.round((new Date(n.due * 1000).setHours(0, 0, 0, 0) - new Date().setHours(0, 0, 0, 0)) / 864e5);
  if (overdue(n)) return days > -1 ? "seit heute überfällig" : days === -1 ? "seit gestern überfällig" : `seit ${-days} Tagen überfällig`;
  return !unfinished(n) ? "" : days === 0 ? "heute" : days === 1 ? "morgen" : "";
}
const dueLine = (n) =>
  [
    n.due ? "Frist " + when(n.due) : "",
    n.due ? dueHint(n) : "",
    n.handed && !unfinished(n) ? "abgegeben " + when(n.handed) : "",
    !unfinished(n) && late(n) ? "verspätet" : "",
  ].filter(Boolean).join(" · ");
const stateTags = (n) =>
  (overdue(n) ? '<span class="tag overdue">Überfällig</span>' : "") +
  (n.state ? `<span class="tag ${n.state}">${states[n.state]}</span>` : "");
function dueFields(due) {
  const d = due && new Date(due * 1000 - new Date(due * 1000).getTimezoneOffset() * 6e4).toISOString();
  return `<div class="due"><label>Frist<input type="date" name="date" value="${d ? d.slice(0, 10) : ""}"></label><label>Uhrzeit<input type="time" name="time" value="${d ? d.slice(11, 16) : "23:59"}"></label></div>`;
}
// Date and time are meant in the time zone of the browser.
const dueValue = (data) =>
  data.get("date") ? Math.floor(new Date(data.get("date") + "T" + (data.get("time") || "23:59")).getTime() / 1000) : null;

// One task is all student pages from the same template, one per pupil, in the order of the name list.
function tasks() {
  const rank = new Map(pupils().map((m, i) => [m.id, i])), found = new Map();
  for (const n of course.nodes) {
    if (n.kind !== "page" || !n.source || !rank.has(n.owner)) continue;
    if (!found.has(n.source)) found.set(n.source, new Map());
    const copies = found.get(n.source);
    // After a new version was distributed, the submitted copy counts.
    if (copies.get(n.owner)?.state !== "submitted" || n.state === "submitted") copies.set(n.owner, n);
  }
  return [...found].map(([source, copies]) => {
    const list = [...copies.values()].sort((a, b) => rank.get(a.owner) - rank.get(b.owner));
    const dues = [...new Set(list.map((n) => n.due ?? null))];
    const count = (f) => list.filter(f).length;
    const pending = count((n) => n.state === "submitted");
    const last = Math.max(0, ...dues);
    return {
      source, list, dues, pending,
      title: node(source)?.title ?? list[0].title,
      due: Math.min(...dues.filter(Boolean), Infinity),
      handed: count((n) => !unfinished(n)),
      over: count(overdue),
      done: !pending && (list.every((n) => n.state === "reviewed") || (!!last && last < nowS() - 14 * 86400)),
    };
  }).sort((a, b) => !!b.pending - !!a.pending || (a.due === b.due ? a.title.localeCompare(b.title, "de", { numeric: true }) : a.due - b.due));
}
// Everything that was handed in at least once, so the position stays while correcting.
const handedCopies = (source) => (tasks().find((t) => t.source === source)?.list ?? []).filter((n) => n.state !== "open");
const openTasks = new Set();
const nameRows = (t) =>
  t.list.map((n) =>
    `<div class="row line"><span class="grow"><strong>${esc(person(n.owner))}</strong>${n.fresh ? newMark : ""}<br><small>${esc(dueLine(n))}</small></span>${stateTags(n)}${btn("Öffnen", "go", n.id)}</div>`).join("");
function taskHTML(t) {
  const due = t.dues.length > 1 ? "Verschiedene Fristen" : t.dues[0] ? "Frist " + when(t.dues[0]) : "Ohne Frist";
  const open = openTasks.has(t.source);
  return `<div class="task"><div class="row"><span class="grow"><strong>${esc(t.title)}</strong><br><small>${due} · ${t.handed} von ${t.list.length} abgegeben${t.over ? `, ${t.over} überfällig` : ""}</small></span>${t.pending ? `<span class="tag submitted">${t.pending} zu korrigieren</span>${btn("Korrigieren", "correct", t.source, "primary")}` : ""}${btn("Frist …", "due", t.source)}</div>
    <details data-key="task:${t.source}" data-task="${t.source}" ${open ? "open" : ""}><summary>Namen<span class="sr"> zu ${esc(t.title)}</span></summary><div>${open ? nameRows(t) : ""}</div></details></div>`;
}
// Name lists are only built when somebody opens them.
document.addEventListener("toggle", (e) => {
  const d = e.target, source = d.dataset?.task;
  if (!source) return;
  d.open ? openTasks.add(source) : openTasks.delete(source);
  const list = d.lastElementChild;
  if (d.open && !list.childElementCount) {
    const t = tasks().find((t) => t.source === source);
    if (t) list.innerHTML = nameRows(t);
  }
}, true);
const fold = (key, label, body) => `<details data-key="${key}" class="older"><summary>${label}</summary>${body}</details>`;
function teacherTasksHTML() {
  const all = tasks(), active = all.filter((t) => !t.done), done = all.filter((t) => t.done);
  const pending = all.reduce((sum, t) => sum + t.pending, 0);
  return `<article><h2>Aufgaben</h2>${all.length ? `<p>${pending ? `<strong>${pending} ${pending === 1 ? "Abgabe" : "Abgaben"} zu korrigieren</strong>` : "Nichts zu korrigieren."}</p>` : '<p class="muted">Noch nichts verteilt.</p>'}
    ${active.map(taskHTML).join("")}${done.length ? fold("erledigt", `Erledigte und ältere Aufgaben · ${done.length}`, done.map(taskHTML).join("")) : ""}</article>`;
}
function myTasksHTML(list) {
  const marked = (n) => n.fresh || unfinished(n) || n.updated > nowS() - 7 * 86400;
  const by = (a, b) => (a.due ?? Infinity) - (b.due ?? Infinity) || b.updated - a.updated;
  const now = list.filter(marked).sort((a, b) => unfinished(b) - unfinished(a) || by(a, b));
  const older = list.filter((n) => !marked(n)).sort((a, b) => b.updated - a.updated);
  const row = (n) =>
    `<div class="row line mine ${overdue(n) ? "overdue" : n.state === "returned" ? "returned" : ""}"><span class="grow"><strong>${esc(n.title)}</strong>${n.fresh ? newMark : ""}<br><small>${esc(dueLine(n) || "Ohne Frist")}</small></span>${stateTags(n)}${btn("Öffnen", "go", n.id)}</div>`;
  return `<article><h2>Meine Aufgaben</h2>${now.map(row).join("") || '<p class="muted">Gerade ist nichts zu tun.</p>'}${older.length ? fold("fertig", `Früher abgegeben und korrigiert · ${older.length}`, older.map(row).join("")) : ""}</article>`;
}

// Feedback snippets of this account, kept on this device.
const snippetKey = () => "nwSnippets:" + user.id;
function snippets() {
  const list = stored(snippetKey());
  return Array.isArray(list) ? list.filter((x) => typeof x === "string" && x.trim()) : [];
}
const snippetsHTML = () =>
  `<div class="snippets" role="group" aria-label="Textbausteine">${snippets().map((t, i) =>
    `<span class="snippet"><button type="button" data-do="snippet" data-id="${i}" title="${esc(t)}">${esc(t.length > 60 ? t.slice(0, 57) + "…" : t)}</button><button type="button" data-do="unsnippet" data-id="${i}" aria-label="Textbaustein löschen: ${esc(t)}">✕</button></span>`).join("")}${btn("Als Textbaustein speichern", "keep")}</div>`;
// Feedback that is typed but not yet sent survives stepping through the submissions.
const drafts = new Map();
function snippetAction(a, i) {
  const field = $("#feedback"), list = snippets();
  msg();
  if (a === "snippet") {
    const [from, to] = [field.selectionStart, field.selectionEnd];
    const gap = from && !/\s$/.test(field.value.slice(0, from)) ? " " : "";
    field.setRangeText(gap + list[i], from, to, "end");
    field.value = field.value.slice(0, field.maxLength);
    field.focus();
    return field.oninput();
  }
  if (a === "keep") {
    const text = (field.value.slice(field.selectionStart, field.selectionEnd) || field.value).trim().slice(0, 1000);
    if (!text) return msg("Zuerst einen Text in das Feld Rückmeldung schreiben.");
    if (list.includes(text)) return msg("Diesen Textbaustein gibt es schon.");
    list.push(text);
  } else {
    if (!confirm("Textbaustein „" + list[i].slice(0, 80) + "“ löschen?")) return;
    list.splice(i, 1);
  }
  try {
    localStorage.setItem(snippetKey(), JSON.stringify(list));
  } catch {
    return msg("Der Browser konnte den Textbaustein nicht speichern.");
  }
  $(".snippets").outerHTML = snippetsHTML();
  $(".snippets [data-do=keep]").focus();
}

function branchHTML(key, marked) {
  return kids(key)
    .map((n) => {
      const leaf = n.kind === "page";
      return (
        `<div class="leaf">${leaf ? "" : `<button class="fold" data-do="fold" data-id="${n.id}" aria-expanded="${open.has(n.id)}" aria-label="${esc(n.title)} auf- oder zuklappen"></button>`}` +
        `<button data-do="go" data-id="${n.id}" class="${n.id === cur ? "active" : ""}">${line(n.kind)}<span class="grow">${esc(n.title)}</span>${n.fresh || (!open.has(n.id) && marked.has(n.id)) ? newMark : ""}${stateMarks[n.state] ? `<span class="dot ${n.state}" title="${states[n.state]}" aria-hidden="true">${stateMarks[n.state]}</span><span class="sr">${states[n.state]}</span>` : ""}</button></div>` +
        (!leaf && open.has(n.id) ? `<div class="kids">${branchHTML(n.id, marked)}</div>` : "")
      );
    })
    .join("");
}
function rootHTML(key, label, marked, extra = "") {
  return (
    `<div class="leaf"><button class="fold" data-do="fold" data-id="${key}" aria-expanded="${open.has(key)}" aria-label="${esc(label)} auf- oder zuklappen"></button>` +
    `<button data-do="go" data-id="${key}" class="${key === cur ? "active" : ""}"><strong class="grow">${esc(label)}</strong>${!open.has(key) && marked.has(key) ? newMark : ""}${extra}</button></div>` +
    (open.has(key) ? `<div class="kids">${branchHTML(key, marked) || "<small>leer</small>"}</div>` : "")
  );
}
function treeHTML() {
  const handed = (m) => kids("book:" + m.id).length && below("book:" + m.id).filter((n) => n.state === "submitted").length;
  const marked = cid ? freshPlaces() : null;
  const listed = archived ? [...courses, { id: cid, title: course.course.title + " (Archiv)" }] : courses;
  return (
    (user.org ? `<h2>Kursnotizbücher</h2>` : own.length ? "" : "<h2>Meine Notizbücher</h2><small>Noch keine.</small>") +
    listed.map((c) =>
      `<button data-do="course" data-id="${c.id}" class="${c.id === cid && !cur ? "active" : ""}">${line("course")}<span class="grow">${esc(c.title)}</span>${c.waiting ? `<span class="tag submitted">${c.waiting}<span class="sr"> ${staff ? "zu korrigieren" : "zu erledigen"}</span></span>` : ""}</button>`).join("") +
    (staff ? btn("Archiv", "archiveList") : "") +
    (cid
      ? "<hr>" +
        rootHTML("library", areas.library, marked) +
        (staff
          ? rootHTML("prep", areas.prep, marked) +
            `<h3>Schülerhefte · ${pupils().length}</h3>` +
            pupils().map((m) => rootHTML("book:" + m.id, m.name, marked, handed(m) ? `<span class="tag submitted">${handed(m)}<span class="sr"> abgegeben</span></span>` : "")).join("")
          : rootHTML("book:" + user.id, "Mein Heft", marked))
      : "") +
    (own.length
      ? (user.org ? "<hr>" : "") + "<h2>Meine Notizbücher</h2>" +
        own.map((b) => `<a class="own" href="/heft#mein/${esc(b.id)}">${line("book")}<span class="grow">${esc(b.title)}</span></a>`).join("")
      : "") +
    (staff && license?.features.includes("courses") ? "<hr>" + form("createCourse", field("title", "Neuer Kurs"), "+ Kurs anlegen") : "")
  );
}
function drawTree() {
  const side = $("aside > div");
  if (side) side.innerHTML = treeHTML();
}
async function load(id = cid) {
  [courses, own] = await Promise.all([api("courses"), api("webState")]).then(([c, w]) => [c.courses, w.books]);
  const active = courses.find((c) => c.id === id);
  // Teachers can still open an archived course by its address.
  const old = !active && id && staff ? (await api("courses", { archived: true })).courses.find((c) => c.id === id) : null;
  archived = !!old;
  cid = active?.id || old?.id || courses[0]?.id || null;
  course = cid ? await api("course", { course: cid }) : null;
}
// Shows the current place. Every place has its own address.
async function home() {
  await load();
  await show();
}
async function go(key) {
  cur = key ?? "";
  for (const k of trail(exists(cur) ? cur : "").slice(0, -1)) toggle(k, true);
  await show();
}
async function show() {
  clearTimeout(timer);
  editor = null;
  if (cur && !(course && exists(cur))) cur = "";
  const hash = cid ? "#" + cid + (cur ? "/" + cur : "") : "";
  if (location.hash !== hash) history.pushState(null, "", hash || "/");
  document.body.dataset.page = "home";
  // The tree keeps its scroll position.
  if (!$("#view"))
    main.innerHTML = `<div class="grid"><aside><details class="sidebar" ${matchMedia("(max-width: 800px)").matches ? "" : "open"}><summary>Notizbuch</summary></details><div></div></aside><section id="view"></section></div>`;
  drawTree();
  const view = $("#view");
  if (!cid) {
    view.innerHTML = !user.org
      ? `<article class="empty">${art}<h2>Deine Notizbücher</h2><p>Schreibe hier im Browser oder in der App auf Mac und iPad. Melde dich dort mit demselben Konto an.</p>${webapp()}</article>`
      : `<article class="empty">${art}<h2>Dein Kursbereich</h2><p>${staff ? "Erstelle deinen ersten Kurs und füge die Klasse hinzu." : "Dir wurde noch kein Kurs zugewiesen."}</p>${webapp()}</article>`;
    return;
  }
  const n = node(cur);
  if (n?.kind === "page") return openPage(await api("page", { id: n.id }));
  view.innerHTML = cur ? placeHTML() : await courseHTML();
  drawHits();
  if (!cur) return;
  const list = view.querySelector(".contents");
  if (list) filterList(list, "In diesem Bereich suchen");
}
// Notebook, section and page as three named selections from left to right.
function crumbs() {
  const here = node(cur), place = here?.kind === "page" ? placeOf(here) : cur;
  const option = (value, text, chosen) => `<option value="${esc(value)}" ${value === chosen ? "selected" : ""}>${esc(text)}</option>`;
  const roots = ["library", ...(staff ? ["prep", ...pupils().map((m) => "book:" + m.id)] : ["book:" + user.id])];
  const places = roots.flatMap((key) => [key, ...below(key).filter((n) => n.kind !== "page").map((n) => n.id)]);
  const pages = place ? kids(place).filter((n) => n.kind === "page") : [];
  const pick = (kind, label, options, off) =>
    `<label>${label}<select data-place="${kind}" ${off ? "disabled" : ""}>${options}</select></label>`;
  const listed = archived ? [...courses, { id: cid, title: course.course.title + " (Archiv)" }] : courses;
  return `<div class="crumbs">${pick("course", "Notizbuch", listed.map((c) => option(c.id, c.title, cid)).join(""))}<span aria-hidden="true">›</span>${
    pick("section", "Abschnitt", option("", "Übersicht", place) + places.map((k) => option(k, trail(k).map(placeName).join(" › "), place)).join(""))}<span aria-hidden="true">›</span>${
    pick("page", "Seite", option(place, !place ? "Erst Abschnitt wählen" : pages.length ? "Seite wählen" : "Keine Seiten", cur) + pages.map((n) => option(n.id, n.title, cur)).join(""), !pages.length)}</div>`;
}
function actions(key) {
  const n = node(key);
  if (!n) return "";
  const mine = shapes(key) && !n.fixed;
  return (
    btn("Link kopieren", "copy", key) +
    (staff && n.area !== "student" && !archived ? btn("Verteilen …", "distribute", key, "primary") + btn(n.shown ? "Code aktiv …" : "Mit Code zeigen …", "code", key) : "") +
    (staff && (n.area === "student" ? n.state : course.nodes.some((c) => c.source === key && c.owner)) ? btn("Frist …", "due", key) : "") +
    (mine ? btn("Umbenennen", "rename", key) + btn("Verschieben …", "move", key) + btn("Löschen", "remove", key) : "")
  );
}
function placeHTML() {
  const n = node(cur), list = kids(cur), may = shapes(cur);
  const note =
    cur === "library" && staff
      ? "Alles hier ist für den ganzen Kurs sichtbar."
      : cur === "prep"
        ? "Nur für Lehrkräfte dieses Kurses sichtbar. Verschieben in die Inhaltsbibliothek veröffentlicht."
        : cur === "book:" + user.id
          ? "Du und deine Lehrkräfte sehen dieses Heft."
          : "";
  const marked = freshPlaces();
  const add = may
    ? `<details class="add"><summary>＋ Neu</summary>` +
      (staff
        ? form("newPage", pageTitle + '<textarea name="body" placeholder="Arbeitsauftrag (optional)"></textarea><label>PDF oder Bild <input type="file" name="asset" accept="application/pdf,image/*"></label>', "Seite anlegen")
        : form("newPage", pageTitle, "Seite anlegen")) +
      (n?.kind === "section"
        ? ""
        : form("newNode", field("title", "Name") + `<select name="kind" aria-label="Art"><option value="section">Abschnitt</option><option value="folder">Ordner</option><option value="book">Heft</option></select>`, "Anlegen")) +
      "</details>"
    : "";
  return (
    crumbs() +
    `<div class="row banner"><div class="grow"><div class="eyebrow">${n ? kinds[n.kind] : "Bereich"}</div><h1>${esc(placeName(cur))}</h1></div>${actions(cur)}${btn("Aktualisieren", "home")}</div>` +
    (note ? `<p class="muted">${note}</p>` : "") + add +
    `<article class="contents">${
      list.map((k) =>
        `<div class="row line">${line(k.kind)}<span class="grow"><strong>${esc(k.title)}</strong>${k.fresh || marked.has(k.id) ? newMark : ""}${k.updated ? `<br><small>${esc(dueLine(k) || new Date(k.updated * 1000).toLocaleString("de-DE"))}</small>` : ""}</span>${stateTags(k)}${k.correction ? '<span class="tag">Korrektur</span>' : ""}${k.shown ? '<span class="tag">Code aktiv</span>' : ""}${btn("Öffnen", "go", k.id)}</div>`,
      ).join("") || "Noch keine Inhalte."
    }</article>` + statusHTML(cur)
  );
}
let groupFilter = "";
// Who received a template and how far the work is.
function statusHTML(key) {
  if (!staff || !node(key) || node(key).area === "student") return "";
  const sources = new Set([key, ...below(key).map((n) => n.id)]);
  const here = new Set(pupils().map((m) => m.id));
  const all = course.nodes.filter((n) => n.kind === "page" && sources.has(n.source) && here.has(n.owner));
  if (!all.length) return "";
  const group = course.groups.find((g) => g.id === groupFilter);
  const list = all.filter((n) => !group || group.members.includes(n.owner));
  const count = (s) => list.filter((n) => n.state === s).length;
  return `<article class="status"><div class="row"><h2 class="grow">Verteilt · ${list.length}</h2>${course.groups.length ? `<select id="groupFilter" aria-label="Nach Gruppe filtern"><option value="">Alle</option>${course.groups.map((g) => `<option value="${g.id}" ${g.id === groupFilter ? "selected" : ""}>${esc(g.title)}</option>`).join("")}</select>` : ""}</div>
   <p>${Object.keys(states).map((s) => count(s) + " " + states[s].toLowerCase()).join(" · ")}</p>
   ${list.map((n) => `<div class="row line"><span class="grow"><strong>${esc(person(n.owner))}</strong> · ${esc(n.title)}${n.fresh ? newMark : ""}<br><small>${esc(dueLine(n))}</small></span>${stateTags(n)}${btn("Öffnen", "go", n.id)}</div>`).join("")}</article>`;
}
const ownsCourse = () => user.role === "admin" || course.course.owner === user.id;
function manageHTML() {
  const may = ownsCourse();
  const co = course.members.filter((m) => m.role === "teacher" && m.id !== course.course.owner);
  return `<details data-key="verwalten"><summary>Kurs verwalten</summary>
    <div class="row">${may ? btn("Umbenennen …", "renameCourse") : ""}${btn("Für neues Schuljahr kopieren …", "copyCourse")}${may && !archived ? btn("Kurs archivieren", "archive", cid) : ""}</div>
    <h3>Weitere Lehrkräfte</h3>${co.map((m) => `<div class="row line"><span class="grow"><strong>${esc(m.name)}</strong></span>${may ? btn("Herausnehmen", "dropTeacher", m.id) : ""}</div>`).join("") || '<p class="muted">Keine.</p>'}
    ${may ? btn("Lehrkraft hinzufügen …", "addTeacher") : '<p class="muted">Umbenennen, Archivieren und Lehrkräfte verwaltet, wem der Kurs gehört, oder die Administration.</p>'}</details>`;
}
async function courseHTML() {
  const head = crumbs() + `<div class="row banner"><div class="grow"><div class="eyebrow">KURSNOTIZBUCH${archived ? " · ARCHIV" : ""}</div><h1>${esc(course.course.title)}</h1></div>${archived && ownsCourse() ? btn("Zurückholen", "unarchive", cid) : ""}${webapp()}${btn("Aktualisieren", "home")}</div>` +
    (archived ? '<p class="warn">Dieser Kurs ist archiviert. Lernende haben keinen Zugriff, Verteilen und Codes sind nicht möglich.</p>' : "");
  const recent = (list, title, empty) =>
    `<article><h2>${title}</h2>${list.slice().sort((a, b) => b.updated - a.updated).slice(0, 8).map((n) => `<div class="row line"><span class="grow"><strong>${esc(n.title)}</strong>${staff && n.owner ? " · " + esc(person(n.owner)) : ""}${n.fresh ? newMark : ""}</span>${n.state ? `<span class="tag ${n.state}">${states[n.state]}</span>` : ""}${btn("Öffnen", "go", n.id)}</div>`).join("") || empty}</article>`;
  const pages = course.nodes.filter((n) => n.kind === "page");
  // Distributed pages are fixed; a date makes an own page a task, too.
  const isTask = (n) => n.owner && (n.fixed || n.due);
  if (!staff)
    return head + myTasksHTML(pages.filter(isTask)) +
      recent(pages.filter((n) => n.owner && !isTask(n)), "Mein Heft", "Noch keine eigenen Seiten.") +
      recent(pages.filter((n) => !n.owner), "Neu in der Inhaltsbibliothek", "Noch keine Inhalte.");
  const extra = pages.filter((n) => n.state === "submitted" && !n.source && exists("book:" + n.owner));
  users = (await api("users")).users;
  return (
    head +
    teacherTasksHTML() +
    (extra.length ? recent(extra, "Eigene Seiten zur Korrektur abgegeben", "") : "") +
    `<details data-key="klasse"><summary>Schülerinnen und Schüler · ${pupils().length}</summary>${picker()}</details>
    <details data-key="gruppen"><summary>Gruppen · ${course.groups.length}</summary><p class="muted">Lernende sehen Gruppen nicht.</p>${course.groups.map((g) => `<div class="row line"><span class="grow"><strong>${esc(g.title)}</strong><br><small>${esc(g.members.map(person).filter(Boolean).join(", ") || "ohne Mitglieder")}</small></span>${btn("Bearbeiten", "group", g.id)}${btn("Löschen", "ungroup", g.id)}</div>`).join("")}${btn("Neue Gruppe", "group", "", "primary")}</details>
    <details data-key="standard"><summary>Standardabschnitte im Schülerheft</summary><p class="muted">Jedes Schülerheft enthält diese Abschnitte, auch bei späterem Beitritt. Ein Name je Zeile.</p>${form("standards", `<textarea name="titles" aria-label="Standardabschnitte" required>${esc(course.standards.join("\n"))}</textarea>`, "Speichern")}</details>
    <details data-key="papierkorb"><summary>Kurspapierkorb · ${course.trash.length}</summary>${course.trash.map((n) => `<div class="row line"><span class="grow"><strong>${esc(n.title)}</strong> · ${kinds[n.kind]}<br><small>${esc(n.owner ? "Heft von " + (person(n.owner) || "ehemaligem Mitglied") : areas[n.area])} · gelöscht ${new Date(n.deleted * 1000).toLocaleDateString("de-DE")}</small></span>${btn("Zurückholen", "restore", n.id)}</div>`).join("") || "Leer."}</details>` +
    manageHTML()
  );
}
// Asks in a dialog. Resolves to the form data or null.
function ask(title, body, label = "Weiter") {
  return new Promise((done) => {
    const d = document.createElement("dialog");
    d.innerHTML = `<form method="dialog"><h2>${esc(title)}</h2>${body}<div class="row">${label === "Fertig" ? "" : `<button value="" formnovalidate>Abbrechen</button>`}<button value="ok" class="primary">${esc(label)}</button></div></form>`;
    // Enter must confirm, not press the first button.
    d.querySelector("form").onkeydown = (e) => {
      if (e.key === "Enter" && e.target.matches("input:not([type=checkbox])")) {
        e.preventDefault();
        d.querySelector("button[value=ok]").click();
      }
    };
    d.onclose = () => {
      const data = d.returnValue === "ok" ? new FormData(d.querySelector("form")) : null;
      d.remove();
      done(data);
    };
    for (const people of d.querySelectorAll(".people:has(label:nth-of-type(9)), .people[data-search]")) {
      const find = document.createElement("input");
      Object.assign(find, { type: "search", placeholder: "Namen suchen" });
      find.setAttribute("aria-label", "Namen suchen");
      find.oninput = () => {
        for (const l of people.querySelectorAll("label")) l.hidden = !plain(l.textContent).includes(plain(find.value.trim()));
      };
      // Enter in the search must not send the dialog.
      find.onkeydown = (e) => e.key === "Enter" && (e.preventDefault(), e.stopPropagation());
      people.before(find);
    }
    document.body.append(d);
    d.showModal();
    d.querySelector("input,select,textarea")?.focus();
  });
}
const box = (name, value, label, checked = false) =>
  `<label class="check"><input type="checkbox" name="${name}" value="${value}" ${checked ? "checked" : ""}>${esc(label)}</label>`;
async function move(n) {
  const no = new Set([n.id, ...below(n.id).map((x) => x.id)]);
  const spots = (key, depth) =>
    `<option value="${key}">${"\u2003".repeat(depth)}${esc(placeName(key))}</option>` +
    kids(key).filter((k) => k.kind !== "page" && !no.has(k.id) && (k.kind !== "section" || n.kind === "page"))
      .map((k) => spots(k.id, depth + 1)).join("");
  const roots = staff ? ["library", "prep"] : ["book:" + user.id];
  const data = await ask(
    "„" + n.title + "“ verschieben",
    `<label>Ziel<select name="to">${roots.map((r) => spots(r, 0)).join("")}</select></label><label>Position<select name="before"></select></label>`,
    "Verschieben",
  );
  return data;
}
async function moveTo(n) {
  // The position list depends on the chosen target.
  const update = () => {
    const to = document.querySelector("dialog [name=to]");
    document.querySelector("dialog [name=before]").innerHTML =
      '<option value="">Am Ende</option>' +
      kids(to.value).filter((k) => k.id !== n.id).map((k) => `<option value="${k.id}">Vor „${esc(k.title)}“</option>`).join("");
  };
  const wait = move(n);
  const to = document.querySelector("dialog [name=to]");
  to.value = placeOf(n);
  to.onchange = update;
  update();
  const data = await wait;
  if (!data) return;
  const at = inside(data.get("to"));
  if (n.area === "prep" && at.area === "library" &&
    !confirm("Danach ist „" + n.title + "“ mit allen Inhalten für den ganzen Kurs sichtbar. Veröffentlichen?")) return;
  await api("moveNode", { id: n.id, ...at, before: data.get("before") || undefined });
  await load();
  await go(n.id);
}
async function distribute(n) {
  const people = pupils().filter((m) => !m.disabled);
  if (!people.length) throw Error("Der Kurs hat noch keine Lernenden.");
  const data = await ask(
    "„" + n.title + "“ verteilen",
    `<fieldset><legend>Empfänger</legend>${box("all", "1", "Alle im Kurs")}${course.groups.map((g) => box("groups", g.id, g.title + " (Gruppe)")).join("")}<div class="people">${people.map((m) => box("users", m.id, m.name)).join("")}</div></fieldset>` +
      (n.kind === "page"
        ? `<label>Zielabschnitt<input name="section" list="targets" required maxlength="150" value="${esc(course.standards[0])}"><datalist id="targets">${course.standards.map((s) => `<option value="${esc(s)}">`).join("")}</datalist></label><p class="muted">Fehlt der Abschnitt in einem Heft, wird er angelegt.</p>`
        : `<p class="muted">Die Gliederung wird oben im Schülerheft mit angelegt.</p>`) +
      dueFields() + '<p class="muted">Ohne Datum gibt es keine Frist.</p>' +
      box("fresh", "1", "Als neue Fassung verteilen, auch wenn schon eine Kopie da ist"),
  );
  if (!data) return;
  const args = {
    id: n.id, all: data.has("all"), groups: data.getAll("groups"), users: data.getAll("users"),
    section: data.get("section") ?? undefined, fresh: data.has("fresh"), due: dueValue(data),
  };
  const plan = await api("distribute", { ...args, check: true });
  const sure = await ask(
    plan.count ? plan.count + (plan.count === 1 ? " neue Kopie" : " neue Kopien") : "Alle haben diese Seiten schon",
    `<p><b>${plan.recipients.length} Personen:</b> ${esc(plan.recipients.map((r) => r.name).join(", "))}</p><p class="muted">Vorhandene Kopien bleiben unverändert.</p>` +
      (args.due ? `<p>Frist: <b>${when(args.due)}</b></p>` : "") +
      (plan.blocked.length ? `<p class="warn">Diese Seiten enthalten Links, die Lernende nicht öffnen können: ${esc(plan.blocked.join(", "))}</p>` : ""),
    plan.count ? "Verteilen" : "Schließen",
  );
  if (!sure || !plan.count) return;
  const result = await api("distribute", args);
  await home();
  msg(result.count + " neue Kopien verteilt. Vorhandene Arbeiten sind unverändert.");
}
const spans = [[45, "45 Minuten"], [90, "90 Minuten"], [1440, "1 Tag"], [10080, "1 Woche"], [40320, "4 Wochen"]];
async function showCode(n) {
  const old = await api("code", { id: n.id });
  const time = (s) => new Date(s * 1000).toLocaleString("de-DE", { dateStyle: "medium", timeStyle: "short" });
  const local = new Date(Date.now() + 864e5 - new Date().getTimezoneOffset() * 6e4).toISOString().slice(0, 16);
  const wait = ask(
    "„" + n.title + "“ mit Code zeigen",
    (old.code
      ? `<p class="code"><b>${esc(old.code)}</b><br><small>gilt bis ${time(old.expires)} · ${esc(location.host)}/code</small></p>${box("end", "1", "Code jetzt beenden")}`
      : "") +
      `<p class="muted">Wer den Code kennt, kann ${n.kind === "page" ? "diese Seite" : "alles hierin, auch später Ergänztes,"} ohne Konto ansehen.${n.area === "prep" ? " Für den Kurs bleibt es in der Vorbereitung unsichtbar." : ""}</p>
      <label>Code (leer lassen für einen zufälligen)<input name="code" minlength="8" maxlength="50" autocomplete="off" value="${esc(old.code)}"></label>
      <label>Gültig<select name="span">${spans.map(([m, t]) => `<option value="${m}">${t}</option>`).join("")}<option value="">Bis zu einem Zeitpunkt …</option></select></label>
      <label hidden>Gültig bis<input type="datetime-local" name="until" value="${local}"></label>`,
    old.code ? "Übernehmen" : "Code erstellen",
  );
  const pick = document.querySelector("dialog [name=span]");
  pick.onchange = () => (document.querySelector("dialog [name=until]").closest("label").hidden = !!pick.value);
  const data = await wait;
  if (!data) return;
  if (data.has("end")) {
    await api("endCode", { id: n.id });
    await home();
    return msg("Der Code gilt nicht mehr.");
  }
  const minutes = Number(data.get("span"));
  const expires = Math.floor((minutes ? Date.now() + minutes * 6e4 : new Date(data.get("until")).getTime()) / 1000);
  const now = await api("setCode", { id: n.id, code: data.get("code") || undefined, expires });
  await home();
  await ask(
    "Code für „" + n.title + "“",
    `<p class="code"><b>${esc(now.code)}</b></p><p>Eingeben unter <b>${esc(location.host)}/code</b><br>Gilt bis ${time(now.expires)}.</p>`,
    "Fertig",
  );
}
// For a template the date applies to all its copies, for a student page to this one.
async function changeDue(id) {
  const n = node(id), single = n?.area === "student";
  const here = new Set(pupils().map((m) => m.id));
  const copies = single ? [n] : course.nodes.filter((c) => c.source === id && here.has(c.owner) && c.kind === "page");
  const dues = [...new Set(copies.map((c) => c.due ?? null))];
  const data = await ask(
    "Frist ändern",
    `<p>${esc(n?.title ?? copies[0]?.title)}${single ? " · " + esc(person(n.owner)) : ` · ${copies.length} ${copies.length === 1 ? "Kopie" : "Kopien"}`}</p>` +
      dueFields(dues.length === 1 ? dues[0] : null) + box("none", "1", "Keine Frist"),
    "Speichern",
  );
  if (!data) return false;
  const due = data.has("none") ? null : dueValue(data);
  if (!due && !data.has("none")) throw Error("Bitte ein Datum wählen oder „Keine Frist“ ankreuzen.");
  // A deleted template cannot be addressed any more.
  for (const target of n ? [id] : copies.map((c) => c.id)) await api("setDue", { id: target, due });
  return true;
}
async function resetPupil(u) {
  if (!confirm(`Neues Startpasswort für ${u.name}? Das alte gilt dann nicht mehr und die Person wird überall abgemeldet.`)) return;
  const p = await api("resetPupil", { course: cid, user: u.id });
  await ask(
    "Neues Startpasswort",
    `<p><strong>${esc(p.name)}</strong> · ${esc(p.login)}</p><p class="code"><b>${esc(p.password)}</b></p><p class="muted">Es erscheint nur jetzt. Bitte persönlich weitergeben, beim Anmelden wird ein eigenes gewählt.</p>`,
    "Fertig",
  );
  await again();
}
async function addTeacher() {
  const there = new Set([course.course.owner, ...course.members.map((m) => m.id)]);
  const list = (await api("teachers")).teachers.filter((t) => !there.has(t.id));
  if (!list.length) throw Error("Es gibt keine weitere Lehrkraft zum Hinzufügen.");
  const data = await ask(
    "Lehrkraft hinzufügen",
    `<p class="muted">Weitere Lehrkräfte sehen alle Schülerhefte, verteilen und korrigieren.</p><div class="people" data-search>${list.map((t) => box("users", t.id, t.name)).join("")}</div>`,
    "Hinzufügen",
  );
  for (const id of data?.getAll("users") ?? []) await api("coTeacher", { course: cid, user: id, add: true });
}
async function archiveList() {
  const list = (await api("courses", { archived: true })).courses;
  document.body.dataset.page = "archive";
  main.innerHTML = `<h1>Archiv</h1><article>${list.map((c) => `<div class="row line"><span class="grow"><strong>${esc(c.title)}</strong> · archiviert</span>${btn("Ansehen", "course", c.id)}${user.role === "admin" || c.owner === user.id ? btn("Zurückholen", "unarchive", c.id) : ""}</div>`).join("") || "Keine archivierten Kurse."}</article>`;
}
async function editGroup(g) {
  const data = await ask(
    g ? "Gruppe bearbeiten" : "Neue Gruppe",
    `<label>Name<input name="title" required maxlength="150" value="${esc(g?.title)}"></label><div class="people">${pupils().map((m) => box("members", m.id, m.name, g?.members.includes(m.id))).join("") || "Noch keine Lernenden im Kurs."}</div>`,
    "Speichern",
  );
  if (!data) return;
  // Former members stay in the group, so they are back when they return.
  await api("saveGroup", { course: cid, id: g?.id, title: data.get("title"), members: data.getAll("members") });
}
async function readFile({ title, body = "", asset }) {
  const pages = [];
  function page(canvas) {
    pages.push({
      title,
      body,
      image: canvas?.toDataURL("image/jpeg", 0.88) || "",
      landscape: canvas ? canvas.width > canvas.height : false,
    });
  }
  if (!asset?.size) page();
  else if (asset.type === "application/pdf" || /\.pdf$/i.test(asset.name)) {
    const pdf = await import("/pdf.mjs");
    pdf.GlobalWorkerOptions.workerSrc = "/pdf.worker.mjs";
    const doc = await pdf.getDocument({
      data: await asset.arrayBuffer(),
      isEvalSupported: false,
    }).promise;
    try {
      if (doc.numPages > 40) throw Error("Bitte maximal 40 Seiten auswählen.");
      for (let i = 1; i <= doc.numPages; i++) {
        msg("Lese PDF · " + i + " / " + doc.numPages);
        const p = await doc.getPage(i),
          v = p.getViewport({ scale: 1 }),
          viewport = p.getViewport({
            scale: 1800 / Math.max(v.width, v.height),
          });
        const canvas = document.createElement("canvas");
        canvas.width = viewport.width;
        canvas.height = viewport.height;
        await p.render({
          canvas,
          canvasContext: canvas.getContext("2d"),
          viewport,
        }).promise;
        page(canvas);
      }
    } finally {
      await doc.destroy();
    }
  } else {
    const img = await createImageBitmap(asset),
      c = document.createElement("canvas"),
      k = Math.min(1, 1800 / Math.max(img.width, img.height));
    c.width = img.width * k;
    c.height = img.height * k;
    const ctx = c.getContext("2d");
    ctx.fillStyle = "white";
    ctx.fillRect(0, 0, c.width, c.height);
    ctx.drawImage(img, 0, 0, c.width, c.height);
    page(c);
    img.close();
  }
  return pages;
}
async function openPage(data) {
  const { page: job, pages, links, feedback, correction } = data,
    edit = !staff && job.owner === user.id && ["open", "returned"].includes(job.state),
    correcting = staff && job.area === "student";
  const content = data.content;
  const red = correction?.content ?? pages.map(() => ({ answer: "", strokes: [], texts: [] }));
  // The layer that the tools change.
  const layer = correcting ? red : content;
  const tools = edit || correcting;
  let index = 0,
    tool = "pen",
    path,
    background,
    version = 0,
    saving = false,
    history = [],
    zoom = 100;
  document.body.dataset.page = "work";
  const review = correcting && job.state === "submitted";
  const here = node(job.id), mineSubmitted = !staff && job.owner === user.id && job.state === "submitted";
  const begun = correction && !correction.stale;
  const peers = correcting && here?.source ? handedCopies(here.source) : [];
  const at = peers.findIndex((n) => n.id === job.id);
  const step = (label, to) => (to ? btn(label, "peer", to.id) : btn(label, "peer").replace("<button", "<button disabled"));
  $("#view").innerHTML = `${crumbs()}${at < 0 ? "" : `<div class="row peers">${step("‹ Vorige Abgabe", peers[at - 1])}<strong>${at + 1} von ${peers.length}</strong>${step("Nächste Abgabe ›", peers[at + 1])}</div>`}<div class="row"><h2 class="grow">${esc(job.title)}${data.name ? " · " + esc(data.name) : ""}</h2>${here ? stateTags(here) : ""}<span id="status" role="status"></span>${edit ? btn("Sichern", "save") + btn("Abgeben", "submit", "", "primary") + btn("Kopie sichern", "backup") : ""}${mineSubmitted && !begun ? btn("Abgabe zurückziehen", "withdraw") : ""}</div>
 ${here && (here.due || here.handed) ? `<p class="muted">${esc(dueLine(here))}</p>` : ""}${mineSubmitted && begun ? '<p class="muted">Die Korrektur hat schon begonnen, die Abgabe bleibt bestehen.</p>' : ""}
 <div class="row pageActions">${actions(job.id)}</div>
 ${feedback ? '<article class="body"><b>Rückmeldung</b><br>' + esc(feedback) + "</article>" : ""}
 ${correction?.stale ? '<p class="warn">Die Korrektur bezieht sich auf einen älteren Stand dieser Seite.</p>' : ""}
 <article><p id="body" class="body"></p><div class="tools">${btn("‹ Vorige", "prev")}<b id="number"></b>${btn("Nächste ›", "next")}${btn("− Kleiner", "out")}${btn("+ Größer", "in")}${tools ? (correcting ? "<b>Korrektur</b>" : "") + btn("Stift", "pen", "", "active") + btn("Text", "text") + '<input id="insertText" maxlength="1000" placeholder="Text eingeben, dann platzieren" hidden>' + btn("Radierer", "erase") + `<input type="color" value="${correcting ? "#c8102e" : "#000000"}" aria-label="Farbe"><input type="range" min="1" max="16" value="3" aria-label="Strichbreite">` + btn("Rückgängig", "undo") : ""}${correction ? box("layer", "1", "Korrektur zeigen", true) : ""}${btn("Drucken", "print")}</div>
 <div class="paper"><div class="sheet"><canvas width="1600" class="${tools ? "edit" : ""}"></canvas></div></div>${btn("⌖ Zentrieren", "center", "", "center")}<label>Antwort<textarea maxlength="50000" id="answers" ${edit ? "" : "readonly"}></textarea></label></article>
 ${review ? '<article><h2>Rückmeldung</h2><textarea id="feedback" maxlength="10000" aria-label="Rückmeldung">' + esc(drafts.get(job.id) ?? feedback) + "</textarea>" + snippetsHTML() + btn("Überarbeiten lassen", "returned") + " " + btn("Korrektur abschließen", "reviewed", "", "primary") + "</article>" : ""}${statusHTML(job.id)}`;
  const canvas = $("canvas"),
    ctx = canvas.getContext("2d"),
    ans = $("#answers"),
    status = $("#status");
  const layerBox = $("[name=layer]");
  if (layerBox) layerBox.onchange = draw;
  function draw() {
    const { width: w, height: h } = canvas;
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, w, h);
    if (background) {
      const k = Math.min(w / background.width, h / background.height),
        a = background.width * k,
        b = background.height * k;
      ctx.drawImage(background, (w - a) / 2, (h - b) / 2, a, b);
    }
    ctx.lineJoin = ctx.lineCap = "round";
    drawLayer(content[index], w, h);
    if (correcting || correction) if (layerBox?.checked ?? true) drawLayer(red[index], w, h, true);
  }
  const marks = new Map();
  function drawLayer(p, w, h, over = false) {
    // Corrections from the app may contain a transparent picture.
    if (over && marks.has(p)) ctx.drawImage(marks.get(p), 0, 0, w, h);
    for (const s of p.strokes) {
      ctx.strokeStyle = s.color;
      ctx.lineWidth = s.width * 2;
      ctx.beginPath();
      for (const [x, y] of s.points) ctx.lineTo(w * x, h * y);
      ctx.stroke();
    }
    ctx.textBaseline = "top";
    for (const t of p.texts) {
      ctx.fillStyle = t.color;
      ctx.font = t.size * 2 + "px system-ui";
      ctx.fillText(t.text, w * t.x, h * t.y);
    }
  }
  async function turn(i) {
    if (!pages[i]) return;
    const src = content[i].snapshot || pages[i].image;
    let img = null;
    if (src) {
      img = new Image();
      img.src = src;
      await img.decode();
    }
    if (red[i].snapshot && !marks.has(red[i])) {
      const mark = new Image();
      mark.src = red[i].snapshot;
      await mark.decode();
      marks.set(red[i], mark);
    }
    index = i;
    history = [];
    background = img;
    canvas.height = pages[i].landscape ? 1131 : 2263;
    $("#number").textContent = i + 1 + " / " + pages.length;
    $("#body").textContent = pages[i].body;
    ans.value = content[i].answer;
    const sheet = $(".sheet");
    sheet.querySelectorAll("a").forEach((a) => a.remove());
    for (const l of links.filter((l) => l.page === i)) {
      const a = document.createElement("a");
      a.href = "#" + (l.target ?? "");
      a.className = tools ? "corner" : "";
      a.textContent = tools ? "↗" : "";
      a.setAttribute("aria-label", "Link öffnen");
      Object.assign(a.style, { left: l.x * 100 + "%", top: l.y * 100 + "%" });
      if (!tools) Object.assign(a.style, { width: l.w * 100 + "%", height: l.h * 100 + "%" });
      a.onclick = (e) => {
        e.preventDefault();
        run(() => followLink(l.target));
      };
      sheet.append(a);
    }
    draw();
  }
  let correctionRev = correction?.rev ?? 0;
  async function save(submit = false) {
    if (saving) throw Error("Speicherung läuft. Bitte kurz warten.");
    saving = true;
    clearTimeout(timer);
    const stamp = version;
    try {
      status.textContent = "Speichere …";
      if (submit) {
        ans.readOnly = true;
        canvas.inert = true;
      }
      if (correcting) {
        correctionRev = (
          await api("correct", { id: job.id, rev: correctionRev, base: job.version, content: red })
        ).rev;
      } else
        Object.assign(job, await api("save", { id: job.id, content, rev: job.rev, submit }));
      if (stamp === version) {
        dirty = false;
        status.textContent = "Gesichert";
      } else changed();
      if (submit) {
        editor = null;
        await home();
        msg("Abgegeben.");
      }
    } catch (e) {
      status.textContent = "Nicht gesichert";
      ans.readOnly = false;
      canvas.inert = false;
      throw e;
    } finally {
      saving = false;
    }
  }
  function changed() {
    dirty = true;
    version++;
    status.textContent = "Geändert";
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (!saving) save().catch((e) => msg(e.message));
    }, 1500);
  }
  const point = (e) => {
    const b = canvas.getBoundingClientRect(),
      clamp = (v) => Math.min(1, Math.max(0, v));
    return [
      clamp((e.clientX - b.left) / b.width),
      clamp((e.clientY - b.top) / b.height),
    ];
  };
  const note = $("#feedback");
  if (note) note.oninput = () => drafts.set(job.id, note.value);
  if (edit)
    ans.oninput = () => {
      content[index].answer = ans.value;
      changed();
    };
  if (tools) {
    canvas.onpointerdown = (e) => {
      if (locked || !e.isPrimary || e.button !== 0) return;
      const p = layer[index],
        [x, y] = point(e),
        color = $("[type=color]").value;
      history.push(structuredClone({ strokes: p.strokes, texts: p.texts }));
      if (history.length > 15) history.shift();
      if (tool === "text") {
        const text = $("#insertText").value;
        if (!text.trim()) {
          history.pop();
          $("#insertText").focus();
          return;
        }
        p.texts.push({ x, y, text, color, size: 17 });
      } else if (tool === "erase") {
        p.strokes = p.strokes.filter(
          (s) => !s.points.some(([a, b]) => Math.hypot(a - x, b - y) < 0.025),
        );
        p.texts = p.texts.filter(
          (t) =>
            Math.abs(t.y - y) > 0.035 ||
            x < t.x - 0.01 ||
            x > t.x + 0.02 * t.text.length,
        );
      } else {
        canvas.setPointerCapture(e.pointerId);
        path = {
          color,
          width: +$("[type=range]").value,
          points: [
            [x, y],
            [x, y],
          ],
        };
        p.strokes.push(path);
      }
      draw();
      changed();
    };
    canvas.onpointermove = (e) => {
      if (path && e.isPrimary) {
        path.points.push(point(e));
        draw();
        changed();
      }
    };
    canvas.onlostpointercapture = () => (path = null);
  }
  editor = {
    saving: () => saving,
    save,
    id: job.id,
    stamp: () => [job.rev, correctionRev, job.state].join(),
    readOnly: !edit,
    async action(a) {
      if (a === "next" || a === "prev")
        return turn(index + (a === "next" ? 1 : -1));
      if (a === "in" || a === "out") {
        zoom = Math.min(300, Math.max(50, zoom + (a === "in" ? 25 : -25)));
        $(".sheet").style.width = zoom + "%";
      }
      if (a === "center") {
        zoom = 100;
        $(".sheet").style.width = "";
        $(".paper").scrollTo(0, 0);
        $(".paper").closest("article").scrollIntoView();
      }
      if (a === "print") window.print();
      if (["pen", "text", "erase"].includes(a)) {
        tool = a;
        $("#insertText").hidden = a !== "text";
        if (a === "text") $("#insertText").focus();
        document
          .querySelectorAll(".tools :is([data-do=pen], [data-do=text], [data-do=erase])")
          .forEach((b) => b.classList.toggle("active", b.dataset.do === tool));
      }
      if (a === "undo" && history.length) {
        Object.assign(layer[index], history.pop());
        draw();
        changed();
      }
      if (a === "backup") {
        const link = document.createElement("a");
        link.href = URL.createObjectURL(
          new Blob([JSON.stringify({ pages, content })], {
            type: "application/json",
          }),
        );
        link.download = "Arbeitsstand.json";
        link.click();
        setTimeout(() => URL.revokeObjectURL(link.href), 3000);
      }
      if (a === "withdraw" && confirm("Abgabe zurückziehen? Du kannst dann weiterarbeiten und musst erneut abgeben.")) {
        await api("withdraw", { id: job.id, rev: job.rev });
        editor = null;
        await home();
        msg("Abgabe zurückgezogen.");
      }
      if (
        a === "save" ||
        (a === "submit" && confirm("Jetzt verbindlich abgeben?"))
      )
        await save(a === "submit");
      if (["reviewed", "returned"].includes(a)) {
        if (saving) throw Error("Speicherung läuft. Bitte kurz warten.");
        if (dirty) await save();
        await api("review", {
          id: job.id,
          rev: job.rev,
          state: a,
          feedback: $("#feedback").value,
        });
        drafts.delete(job.id);
        editor = null;
        const source = node(job.id)?.source;
        if (!source) return home();
        await load();
        const list = handedCopies(source), i = list.findIndex((n) => n.id === job.id);
        const next = [...list.slice(i + 1), ...list.slice(0, Math.max(0, i))].find((n) => n.state === "submitted");
        if (next) return go(next.id);
        await go("");
        msg("Alle Abgaben dieser Aufgabe sind korrigiert.");
      }
    },
  };
  if (job.area !== "student") ans.closest("label").hidden = true;
  await turn(0);
  await markSeen(job.id);
}
async function followLink(id) {
  if (!id) throw Error("Nicht freigegeben.");
  const { course: target } = await api("find", { id });
  if (!(await settle())) return;
  await load(target);
  await go(id);
}
// Saves what is open before another place appears.
async function settle() {
  if (editor?.saving()) throw Error("Bitte Speicherung abwarten.");
  if (dirty && editor) {
    try {
      await editor.save();
    } catch (e) {
      msg(e.message);
    }
  }
  return leave();
}
document.onsubmit = (e) => {
  const f = e.target,
    op = f.dataset.form;
  if (!op) return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(f));
  run(async () => {
    if (["login", "password"].includes(op)) return start(await api(op, d));
    if (op === "createUser" || op === "reset") {
      await api(op, { ...d, user: f.dataset.id });
      await accounts();
      msg("Konto gespeichert. Startpasswort persönlich weitergeben.");
      return;
    }
    if (op === "createCourse") {
      const { id } = await api(op, d);
      await load(id);
      return go("");
    }
    if (op === "standards") {
      await api(op, { course: cid, titles: d.titles.split("\n").map((t) => t.trim()).filter(Boolean) });
      await home();
      msg("Standardabschnitte gespeichert.");
      return;
    }
    if (op === "newPage") d.title = d.title.trim() || today();
    const at = { ...inside(cur), course: cid, title: d.title };
    const { id } =
      op === "newPage"
        ? await api("createNode", { ...at, kind: "page", pages: staff ? await readFile(d) : undefined })
        : await api("createNode", { ...at, kind: d.kind });
    toggle(cur, true);
    await load();
    await go(id);
  });
};
document.onchange = (e) => {
  const { place } = e.target.dataset;
  if (place) {
    const select = e.target, value = select.value;
    return run(async () => {
      if (!(await settle())) {
        select.value = [...select.options].find((o) => o.defaultSelected)?.value ?? "";
        return;
      }
      if (place === "course") await load(value);
      await go(place === "course" ? "" : value);
      $(`[data-place="${place}"]`)?.focus();
    });
  }
  if (e.target.id !== "groupFilter") return;
  groupFilter = e.target.value;
  e.target.closest(".status").outerHTML = statusHTML(cur);
};
document.onclick = (e) => {
  const b = e.target.closest("[data-do]");
  if (!b) return;
  const { do: a, id } = b.dataset;
  if (a === "fold") {
    toggle(id);
    return drawTree();
  }
  if (["snippet", "unsnippet", "keep"].includes(a)) return snippetAction(a, Number(id));
  run(async () => {
    if (a === "copy") {
      await navigator.clipboard.writeText(address(id));
      return msg("Link kopiert.");
    }
    const tool = editor && b.closest("#view") && !b.closest(".crumbs, .pageActions, .status, .peers");
    if (tool) return editor.action(a);
    if (!(await settle())) return;
    if (a === "logout") {
      await api(a);
      // Notebooks the web app keeps in this browser go as well.
      await import("/app/store.js").then((s) => s.forgetOthers(null)).catch(() => {});
      user = null;
      history.replaceState(null, "", "/");
      return login();
    }
    if (a === "users") {
      Object.assign(seek, { text: "", cls: "" });
      return accounts();
    }
    if (a === "newPupil") return newPupil();
    if (a === "importPupils") return importPupils();
    if (a === "addAll") {
      const list = missing();
      if (list.length > 40 && !confirm(`${list.length} Personen in den Kurs aufnehmen?`)) return;
      for (let i = 0; i < list.length; i += 500)
        await api("member", { course: cid, users: list.slice(i, i + 500).map((u) => u.id), add: true });
      return again();
    }
    if (a === "setClass") {
      const u = users.find((u) => u.id === id);
      const data = await ask("Klasse von " + u.name, classField(u.class), "Speichern");
      if (!data) return;
      await api("setClass", { user: id, class: data.get("class") });
      return again();
    }
    if (a === "password") return password();
    if (a === "home") return home();
    if (a === "go" || a === "peer") return go(id);
    if (a === "correct") return go(handedCopies(id).find((n) => n.state === "submitted").id);
    if (a === "archiveList") return archiveList();
    if (a === "resetPupil") return resetPupil(users.find((u) => u.id === id));
    if (a === "unarchive") {
      await api("archiveCourse", { course: id, archived: false });
      await load(id);
      await go("");
      return msg("Der Kurs ist wieder aktiv.");
    }
    if (a === "archive") {
      if (!confirm("„" + course.course.title + "“ archivieren? Lernende haben dann keinen Zugriff mehr und Codes des Kurses enden. Zurückholen ist jederzeit möglich.")) return;
      await api("archiveCourse", { course: id, archived: true });
      await load("");
      await go("");
      return msg("Archiviert. Du findest den Kurs unter „Archiv“.");
    }
    if (a === "copyCourse") {
      const data = await ask("Für neues Schuljahr kopieren", `<label>Name des neuen Kurses<input name="title" required maxlength="150" value="${esc(course.course.title)}"></label><p class="muted">Übernommen werden Inhaltsbibliothek, Vorbereitung und Standardabschnitte, keine Personen, Gruppen, Schülerhefte, Codes und Fristen.</p>`, "Kopieren");
      if (!data) return;
      const copy = await api("copyCourse", { course: cid, title: data.get("title") });
      await load(copy.id);
      await go("");
      return msg("Kurs kopiert.");
    }
    if (a === "course") {
      await load(id);
      return go("");
    }
    if (a === "disable") {
      await api(a, { user: id, disabled: !users.find((u) => u.id === id).disabled });
      return accounts();
    }
    if (a === "deleteUser") {
      const u = users.find((u) => u.id === id);
      const rest = u.role === "teacher"
        ? "Die Kurse samt den Arbeiten der Lernenden bleiben und gehen an dich über."
        : "Auch die Kurshefte und Abgaben dieser Person werden gelöscht.";
      if (!confirm(`Konto „${u.name}“ (${u.login}) endgültig löschen?\n\nAlle privaten Hefte und Medien dieser Person auf dem Server werden entfernt. ${rest}\n\nDas lässt sich nicht rückgängig machen.`)) return;
      await api(a, { user: id });
      await accounts();
      return msg("Konto gelöscht.");
    }
    if (a === "reset") {
      const r = $("#reset");
      r.innerHTML =
        "<h3>" + esc(users.find((u) => u.id === id).name) + "</h3>" +
        form(a, field("password", "Startpasswort (12+)", "password"), "Zurücksetzen");
      r.querySelector("form").dataset.id = id;
      r.querySelector("input").focus();
      return;
    }
    const n = node(id);
    if (a === "move") return moveTo(n);
    if (a === "distribute") return distribute(n);
    if (a === "code") return showCode(n);
    const kept = [...main.querySelectorAll("details[data-key][open]")].map((x) => x.dataset.key);
    if (a === "rename") {
      const data = await ask("Umbenennen", `<label>Name<input name="title" required maxlength="180" value="${esc(n.title)}"></label>`, "Speichern");
      if (!data) return;
      await api("renameNode", { id, title: data.get("title") });
    }
    if (a === "remove") {
      if (!confirm("„" + n.title + "“ mit allen Inhalten in den Kurspapierkorb legen?" + (staff ? "" : " Nur Lehrkräfte können es zurückholen."))) return;
      await api("deleteNode", { id });
      cur = placeOf(n);
    }
    if (a === "restore") await api("restoreNode", { id });
    if (a === "due" && !(await changeDue(id))) return;
    if (a === "renameCourse") {
      const data = await ask("Kurs umbenennen", `<label>Name<input name="title" required maxlength="150" value="${esc(course.course.title)}"></label>`, "Speichern");
      if (!data) return;
      await api(a, { course: cid, title: data.get("title") });
    }
    if (a === "addTeacher") await addTeacher();
    if (a === "dropTeacher") {
      if (!confirm("Lehrkraft aus dem Kurs herausnehmen?")) return;
      await api("coTeacher", { course: cid, user: id, add: false });
    }
    if (a === "group") await editGroup(course.groups.find((g) => g.id === id));
    if (a === "ungroup") {
      if (!confirm("Gruppe löschen? Hefte und Arbeiten bleiben erhalten.")) return;
      await api("deleteGroup", { id });
    }
    if (a === "member") {
      await api(a, { course: cid, user: id, add: !course.members.some((m) => m.id === id) });
      return again();
    }
    await home();
    for (const key of kept) main.querySelector(`[data-key="${key}"]`)?.setAttribute("open", "");
  });
};
window.onpopstate = () => {
  if (user && !user.reset) run(async () => ((await settle()) ? follow() : null));
};
run(async () => {
  let v;
  try {
    v = await api("me");
  } catch {
    return login();
  }
  await start(v);
});

// Follows changes of others. Never replaces forms, drawings or a pending submission.
let checking = false;
setInterval(async () => {
  if (checking || locked || dirty || document.hidden || !user || !cid || !course || !$("#view")) return;
  const before = course, current = editor, stamp = current?.stamp();
  const idle = () => !locked && !dirty && before === course && current === editor;
  checking = true;
  try {
    const next = await api("course", { course: cid });
    if (!idle() || JSON.stringify(next) === JSON.stringify(before)) return;
    const typing = main.querySelector("#view details[open], #view :is(input, textarea, select):focus");
    course = next;
    if (!$("aside").contains(document.activeElement)) drawTree();
    if (!current) {
      if (!typing) await run(show);
      return;
    }
    const n = node(current.id);
    if (!n) {
      await run(home);
      return msg("Diese Seite ist nicht mehr verfügbar.");
    }
    if ([n.rev, n.correction ?? 0, n.state].join() === stamp) return;
    if (current.readOnly && !typing) await run(show);
    else msg("Es gibt einen neueren Stand dieser Seite. Zum Anzeigen neu öffnen.");
  } catch (e) {
    if (idle()) msg("Synchronisierung pausiert · " + e.message);
  } finally {
    checking = false;
  }
}, 12000);
