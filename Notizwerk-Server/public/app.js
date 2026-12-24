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
  theme.innerHTML = ico(mode === "dark" ? "sun" : "moon");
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
    const input = $(".filter input") || $("aside input");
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
const form = (action, body, label) =>
  `<form data-form="${action}">${body}<button type="submit">${label}</button></form>`;
let user,
  staff,
  pupil = "",
  cid,
  sid,
  course,
  users = [],
  dirty = false,
  timer,
  editor,
  locked = false;
const msg = (t) => ($("#notice").textContent = t || "");
async function api(op, data = {}) {
  const r = await fetch("/api", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Notizwerk": "1" },
    body: JSON.stringify({ op, ...data }),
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
  main.innerHTML = `<div class="entrance"><div class="scene">${art}<div class="caption">Notizwerk</div><div class="subline">Dein digitales Kursnotizbuch</div></div>
 <article class="login">

 <h1>Anmelden</h1><p>Verwende dein Schulkonto.</p>
 <form data-form="login">
 <label>Benutzername<span>${ico("user")}<input name="login" autocomplete="username" autocapitalize="none" placeholder="Dein Benutzername" required maxlength="60"></span></label>
 <label>Passwort<span>${ico("key")}<input name="password" type="password" autocomplete="current-password" placeholder="Dein Passwort" required minlength="12" maxlength="256"><button type="button" id="reveal" aria-label="Passwort anzeigen">${ico("eye")}</button></span></label>
 <button type="submit">Anmelden ${ico("next")}</button>
 </form>
 <details><summary>Hilfe bei der Anmeldung</summary>Deine Schule vergibt die Zugangsdaten. Falls du dein Passwort vergessen hast, kann die Administration es zurücksetzen.</details>
 </article></div>`;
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
  staff = user.role !== "student";
  pupil = "";
  cid = sid = null;
  nav.innerHTML =
    `<span class="profile">${esc(user.name)}</span>` +
    (user.reset
      ? ""
      : btn("Kurse", "home") +
        (user.role === "admin" ? btn("Nutzer", "users") : "") +
        btn("Passwort", "password")) +
    btn("Abmelden", "logout");
  if (user.reset) return password();
  await home();
}
async function accounts() {
  document.body.dataset.page = "users";
  users = (await api("users")).users;
  main.innerHTML =
    "<h1>Nutzerverwaltung</h1><article>" +
    form(
      "createUser",
      field("name", "Anzeigename") +
        field("login", "Benutzername") +
        '<select name="role"><option value="student">Schüler/in</option><option value="teacher">Lehrkraft</option></select>' +
        field("password", "Startpasswort (12+)", "password"),
      "Konto anlegen",
    ) +
    "</article><article>" +
    users
      .map(
        (u) =>
          `<div class="row line"><div class="grow"><strong>${esc(u.name)}</strong> · ${esc(u.login)}<br><small>${roles[u.role]} ${u.disabled ? "· gesperrt" : u.reset ? "· Startpasswort aktiv" : ""}</small></div>${u.role === "admin" ? "" : btn(u.disabled ? "Aktivieren" : "Sperren", "disable", u.id) + btn("Passwort zurücksetzen", "reset", u.id)}</div>`,
      )
      .join("") +
    '<div id="reset"></div></article>';
  filterList(main.querySelector("article:last-child"), "Personen suchen");
}
async function home(keep = false) {
  document.body.dataset.page = "home";
  const { courses } = await api("courses");
  cid = courses.find((c) => c.id === cid)?.id || courses[0]?.id;
  course = cid ? await api("course", { course: cid }) : null;
  if (staff && cid) users = (await api("users")).users;
  const sections = cid ? course.sections : [];
  if (!course?.members.some((m) => m.id === pupil)) pupil = "";
  sid =
    sections.find((s) => s.id === sid)?.id ||
    (cid &&
      (course?.jobs[0]?.section ||
        course?.live[0]?.section ||
        course?.materials[0]?.section)) ||
    sections[0]?.id;
  const students =
    staff && cid ? course.members.filter((m) => m.role === "student") : [];
  const roster = () =>
    users
      .filter((u) => u.role !== "admin" && u.id !== course.course.owner)
      .map((u) => {
        const yes = course.members.some((m) => m.id === u.id);
        return (
          '<div class="row line"><span class="grow">' +
          esc(u.name) +
          " · " +
          esc(u.login) +
          " <small>" +
          roles[u.role] +
          (u.disabled ? " · gesperrt" : "") +
          "</small></span>" +
          btn(
            yes ? "Entfernen" : "Hinzufügen",
            "member",
            u.id,
            yes ? "" : "primary",
          ) +
          "</div>"
        );
      })
      .join("");
  main.innerHTML = `<div class="grid"><aside><h2>Kursnotizbücher</h2>${courses.map((c) => btn(c.title, "course", c.id, c.id === cid ? "active" : "")).join("")}${staff ? form("createCourse", field("title", "Neuer Kurs"), "+ Kurs anlegen") : ""}
 ${cid ? "<hr><h3>Abschnitte</h3>" + sections.map((s) => btn(s.title, "section", s.id, s.id === sid ? "active" : "")).join("") + (staff ? form("section", field("title", "Neuer Abschnitt"), "+ Abschnitt") : "") : ""}${staff && cid ? "<hr><h3>Schülerhefte · " + students.length + "</h3>" + btn("Kursübersicht", "pupil", "", !pupil ? "active" : "") + students.map((m) => btn(m.name + " · " + course.jobs.filter((j) => j.student === m.id).length, "pupil", m.id, pupil === m.id ? "active" : "")).join("") : ""}</aside><section>${
   cid
     ? `<div class="row banner"><div class="grow"><div class="eyebrow">KURSNOTIZBUCH</div><h1>${esc(course.course.title)}</h1></div>${btn("Aktualisieren", "home")}</div>
 ${staff ? "<details " + (keep ? "open" : "") + "><summary>Klasse verwalten · " + course.members.length + " zugewiesen</summary>" + (roster() || "Zuerst Nutzer in der Administration anlegen.") + "</details>" : ""}
 ${sid ? sectionHTML() : staff ? "Lege einen Abschnitt für dein Unterrichtsmaterial an." : "Hier erscheinen deine Arbeitsblätter, sobald sie verteilt wurden."}`
     : `<article class="empty">${art}<h2>Dein Kursbereich</h2>` +
       (staff
         ? "Erstelle deinen ersten Kurs und füge die Klasse hinzu."
         : "Dir wurde noch kein Kurs zugewiesen.") +
       "</article>"
 }</section></div>`;
  const last = main.querySelector("section > article:last-child");
  if (last) filterList(last, "Arbeitsstände durchsuchen");
}
function sectionHTML() {
  const jobs = course.jobs.filter((j) =>
      pupil ? j.student === pupil : j.section === sid,
    ),
    materials = course.materials.filter((m) => m.section === sid);
  return (
    (pupil
      ? "<h2>Heft von " +
        esc(course.members.find((m) => m.id === pupil).name) +
        "</h2>" +
        btn("Zur Kursübersicht", "pupil")
      : "<h2>" +
        esc(course.sections.find((s) => s.id === sid).title) +
        "</h2>" +
        (course.live.some((p) => p.section === sid)
          ? "<article><h2>Geteilte Kursseiten</h2>" +
            course.live
              .filter((p) => p.section === sid)
              .map(
                (p) =>
                  '<div class="row line"><span class="grow">' +
                  esc(p.title) +
                  "</span>" +
                  btn("Lesen", "readPage", p.id) +
                  (staff ? btn("Freigabe beenden", "unlinkPage", p.id) : "") +
                  "</div>",
              )
              .join("") +
            "</article>"
          : "") +
        (staff
          ? `
 <details><summary>＋ Arbeitsblatt erstellen</summary>${form("publish", field("title", "Titel") + '<textarea name="body" placeholder="Arbeitsauftrag (optional)"></textarea><label>PDF oder Bild <input type="file" name="asset" accept="application/pdf,image/*"></label>', "Als Material speichern")}</details>
 ${
   materials.length
     ? `<article><h2>Materialien</h2><details><summary>Empfänger · standardmäßig ganze Klasse</summary>${course.members
         .filter((m) => m.role === "student" && !m.disabled)
         .map(
           (m) =>
             '<label class="row"><input type="checkbox" name="target" value="' +
             m.id +
             '">' +
             esc(m.name) +
             " · " +
             esc(m.login) +
             "</label>",
         )
         .join("")}</details>
 ${materials.map((m) => '<div class="row line"><span class="grow">' + esc(m.title) + "</span>" + btn("Ansehen", "material", m.id) + btn(m.shared ? "Freigabe beenden" : "Zum Lesen teilen", "share", m.id, m.shared ? "active" : "") + btn("Verteilen", "distribute", m.id) + "</div>").join("")}<div class="row">${btn("Gesamten Abschnitt verteilen", "distribute", "", "primary")}</div></article>`
     : ""
 }`
          : (materials.length
              ? "<article><h2>Material zum Lesen</h2>" +
                materials
                  .map(
                    (m) =>
                      '<div class="row line"><span class="grow">' +
                      esc(m.title) +
                      "</span>" +
                      btn("Lesen", "material", m.id) +
                      "</div>",
                  )
                  .join("") +
                "</article>"
              : "") +
            "<details><summary>＋ Eigene Seite im Schülerheft</summary><p>Du und deine Lehrkräfte können die Seite und alle gespeicherten Entwürfe sehen.</p>" +
            form("note", field("title", "Seitentitel"), "Seite anlegen") +
            "</details>")) +
    "<article><h2>" +
    (staff
      ? (pupil ? "Alle Abschnitte · " : "Arbeitsstände · ") +
        jobs.filter((j) => j.state === "submitted").length +
        " abgegeben"
      : "Mein Heft") +
    "</h2>" +
    (jobs
      .map(
        (j) =>
          `<div class="row line"><div class="grow">${pupil ? esc(course.sections.find((s) => s.id === j.section)?.title) + " · " : ""}<strong>${j.note ? "Eigene Seite · " : ""}${esc(j.title)}</strong>${staff ? " · " + esc(j.name) + " (" + esc(j.login) + ")" : ""}<br><small>${new Date(j.updated * 1000).toLocaleString("de-DE")}</small></div><span class="tag ${j.state}">${states[j.state]}</span>${btn("Öffnen", "job", j.id)}</div>`,
      )
      .join("") || "Noch keine Seiten in diesem Bereich.") +
    "</article>"
  );
}
async function publish({ title, body, asset }) {
  const pages = [];
  function page(canvas) {
    pages.push({
      title,
      body,
      image: canvas?.toDataURL("image/jpeg", 0.88) || "",
      landscape: canvas ? canvas.width > canvas.height : false,
    });
  }
  if (!asset.size) page();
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
  await api("publish", { title, pages, section: sid });
  await home();
  msg("Material gespeichert. Zum Freigeben „Verteilen“ wählen.");
}
async function openPage(data) {
  const { job, pages, feedback } = data,
    edit = job && !staff && ["open", "returned"].includes(job.state);
  const content =
    data.content || pages.map(() => ({ answer: "", strokes: [], texts: [] }));
  let index = 0,
    tool = "pen",
    path,
    background,
    version = 0,
    saving = false,
    history = [];
  document.body.dataset.page = "work";
  const review = staff && job?.state === "submitted";
  main.innerHTML = `<div class="row">${btn("‹ Kurse", "back")}<h2 class="grow">${esc(job?.title || data.title)} ${job && staff ? "· " + esc(job.name) : ""}</h2><span id="status"></span>${edit ? btn("Sichern", "save") + btn("Abgeben", "submit", "", "primary") + btn("Kopie sichern", "backup") : ""}</div>
 ${feedback ? '<article class="body"><b>Rückmeldung</b><br>' + esc(feedback) + "</article>" : ""}
 <article><p id="body" class="body"></p><div class="tools">${btn("‹", "prev")}<b id="number"></b>${btn("›", "next")}${btn("−", "out")}${btn("+", "in")}${edit ? btn("Stift", "pen", "", "active") + btn("Text", "text") + '<input id="insertText" maxlength="1000" placeholder="Text eingeben, dann platzieren" hidden>' + btn("Radierer", "erase") + '<input type="color" value="#15468a" aria-label="Farbe"><input type="range" min="1" max="16" value="3" aria-label="Strichbreite">' + btn("Rückgängig", "undo") : ""}${btn("Drucken", "print")}</div>
 <div class="paper"><canvas width="1600" class="${edit ? "edit" : ""}"></canvas></div><label>Antwort<textarea maxlength="50000" id="answers" ${edit ? "" : "readonly"}></textarea></label></article>
 ${review ? '<article><h2>Rückmeldung</h2><textarea id="feedback" maxlength="10000">' + esc(feedback) + "</textarea>" + btn("Überarbeiten lassen", "returned") + " " + btn("Korrektur abschließen", "reviewed", "", "primary") + "</article>" : ""}`;
  const canvas = $("canvas"),
    ctx = canvas.getContext("2d"),
    ans = $("#answers"),
    status = $("#status");
  function draw() {
    const { width: w, height: h } = canvas,
      p = content[index];
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, w, h);
    if (background) {
      const k = Math.min(w / background.width, h / background.height),
        a = background.width * k,
        b = background.height * k;
      ctx.drawImage(background, (w - a) / 2, (h - b) / 2, a, b);
    }
    ctx.lineJoin = ctx.lineCap = "round";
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
  async function show(i) {
    if (!pages[i]) return;
    const src = content[i].snapshot || pages[i].image;
    let img = null;
    if (src) {
      img = new Image();
      img.src = src;
      await img.decode();
    }
    index = i;
    history = [];
    background = img;
    canvas.height = pages[i].landscape ? 1131 : 2263;
    $("#number").textContent = i + 1 + " / " + pages.length;
    $("#body").textContent = pages[i].body;
    ans.value = content[i].answer;
    draw();
  }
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
      const v = await api("save", {
        id: job.id,
        content,
        rev: job.rev,
        submit,
      });
      Object.assign(job, v);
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
  if (edit) {
    ans.oninput = () => {
      content[index].answer = ans.value;
      changed();
    };
    canvas.onpointerdown = (e) => {
      if (locked || !e.isPrimary || e.button !== 0) return;
      const p = content[index],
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
  let zoom = 100;
  editor = {
    saving: () => saving,
    liveId: data.liveId,
    revision: data.rev,
    watching: staff && job && !review ? job : null,
    async action(a) {
      if (a === "next" || a === "prev")
        return show(index + (a === "next" ? 1 : -1));
      if (a === "in" || a === "out") {
        zoom = Math.min(300, Math.max(50, zoom + (a === "in" ? 25 : -25)));
        canvas.style.width = zoom + "%";
      }
      if (a === "print") window.print();
      if (["pen", "text", "erase"].includes(a)) {
        tool = a;
        $("#insertText").hidden = a !== "text";
        if (a === "text") $("#insertText").focus();
        document
          .querySelectorAll(".tools button")
          .forEach((b) => b.classList.toggle("active", b.dataset.do === tool));
      }
      if (a === "undo" && history.length) {
        Object.assign(content[index], history.pop());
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
      if (
        a === "save" ||
        (a === "submit" && confirm("Jetzt verbindlich abgeben?"))
      )
        await save(a === "submit");
      if (["reviewed", "returned"].includes(a)) {
        await api("review", {
          id: job.id,
          rev: job.rev,
          state: a,
          feedback: $("#feedback").value,
        });
        editor = null;
        await home();
      }
    },
  };
  if (!job) ans.closest("label").hidden = true;
  await show(0);
}
document.onsubmit = (e) => {
  e.preventDefault();
  const f = e.target,
    op = f.dataset.form,
    d = Object.fromEntries(new FormData(f));
  run(async () => {
    if (["login", "password"].includes(op)) return start(await api(op, d));
    if (op === "note") {
      const { id } = await api("note", { section: sid, title: d.title });
      return openPage(await api("job", { id }));
    }
    if (op === "publish") return publish(d);
    if (op === "createUser" || op === "reset") {
      await api(op, { ...d, user: f.dataset.id });
      await accounts();
      msg("Konto gespeichert. Startpasswort persönlich weitergeben.");
      return;
    }
    const v = await api(op, { ...d, course: cid });
    pupil = "";
    if (op === "createCourse") cid = v.id;
    else sid = v.id;
    await home();
  });
};
document.onclick = (e) => {
  const b = e.target.closest("[data-do]");
  if (!b) return;
  const { do: a, id } = b.dataset;
  run(async () => {
    if (["home", "back", "users", "password", "logout"].includes(a)) {
      if (editor?.saving()) throw Error("Bitte Speicherung abwarten.");
      if (!leave()) return;
      if (a === "logout") {
        await api(a);
        user = null;
        login();
        return;
      }
      if (a === "users") return accounts();
      if (a === "password") return password();
      return home();
    }
    if (editor) return editor.action(a);
    if (a === "course" || a === "section") pupil = "";
    if (a === "pupil") pupil = id;
    if (a === "readPage")
      return openPage({ ...(await api(a, { section: sid, id })), liveId: id });
    if (a === "share") {
      const shared = !course.materials.find((m) => m.id === id).shared;
      if (
        shared &&
        !confirm(
          "Dieses Material für alle aktuellen und zukünftigen Kursmitglieder lesbar machen?",
        )
      )
        return;
      await api(a, { section: sid, material: id, shared });
    }
    if (a === "unlinkPage") {
      if (!confirm("Freigabe dieser Seite für den gesamten Kurs beenden?"))
        return;
      await api(a, { section: sid, id });
    }
    if (a === "course") cid = id;
    if (a === "section") sid = id;
    if (a === "disable") {
      await api(a, {
        user: id,
        disabled: !users.find((u) => u.id === id).disabled,
      });
      return accounts();
    }
    if (a === "reset") {
      const r = $("#reset");
      r.innerHTML =
        "<h3>" +
        esc(users.find((u) => u.id === id).name) +
        "</h3>" +
        form(
          a,
          field("password", "Startpasswort (12+)", "password"),
          "Zurücksetzen",
        );
      r.querySelector("form").dataset.id = id;
      r.querySelector("input").focus();
      return;
    }
    if (a === "member") {
      await api(a, {
        course: cid,
        user: id,
        add: !course.members.some((m) => m.id === id),
      });
      return home(true);
    }
    if (a === "distribute") {
      const students = [
        ...document.querySelectorAll("[name=target]:checked"),
      ].map((x) => x.value);
      if (
        !confirm(
          (id ? "Arbeitsblatt" : "Ganzen Abschnitt") +
            " an " +
            (students.length
              ? students.length + " ausgewählte Personen"
              : "die ganze Klasse") +
            " verteilen?",
        )
      )
        return;
      const v = await api(a, {
        section: sid,
        material: id || undefined,
        students: students.length ? students : undefined,
      });
      await home();
      msg(
        v.count + " neue Arbeitskopien. Bestehende Arbeiten bleiben erhalten.",
      );
      return;
    }
    if (a === "job" || a === "material")
      return openPage(await api(a, { id, section: sid, material: id }));
    await home();
  });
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

// Refresh read-only views. Never replace forms, drawings or a pending submission.
let checking = false;
setInterval(async () => {
  if (
    checking ||
    locked ||
    dirty ||
    document.hidden ||
    !user ||
    !cid ||
    !course
  )
    return;
  const current = editor,
    before = course;
  const idle = () =>
    !locked &&
    !dirty &&
    current === editor &&
    before === course &&
    (current
      ? current.liveId || current.watching
      : document.body.dataset.page === "home" &&
        !main.querySelector(
          "details[open], input:focus, textarea:focus, input:checked",
        ) &&
        ![...main.querySelectorAll("input,textarea")].some(
          (el) => el.value && el.type !== "checkbox",
        ));
  if (!idle()) return;
  checking = true;
  try {
    const next = await api("course", { course: cid });
    if (!idle()) return;
    if (!current) {
      if (JSON.stringify(next) !== JSON.stringify(before))
        await run(() => home());
    } else {
      const item = current.liveId
        ? next.live.find((p) => p.id === current.liveId)
        : next.jobs.find((j) => j.id === current.watching.id);
      if (!item) {
        await run(async () => {
          leave();
          await home();
        });
        return;
      }
      if (
        item.rev !== (current.liveId ? current.revision : current.watching.rev)
      ) {
        const data = current.liveId
          ? {
              ...(await api("readPage", { section: sid, id: item.id })),
              liveId: item.id,
            }
          : await api("job", { id: item.id });
        if (idle()) await run(() => openPage(data));
      }
    }
  } catch (e) {
    if (idle()) msg("Synchronisierung pausiert · " + e.message);
  } finally {
    checking = false;
  }
}, 12000);
