// Tasks, correcting in a row and course management in a hidden Firefox.
import { DatabaseSync } from "node:sqlite";
import { browser, missing } from "./browser-helpers.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";

test("Aufgaben und Kursverwaltung im Browser", { skip: missing }, async (t) => {
  const { directory, password, person, enter } = await browser(t);
  const sql = (q, ...v) => {
    const db = new DatabaseSync(directory + "/kurse.sqlite");
    db.exec("PRAGMA busy_timeout=3000");
    const result = db.prepare(q).all(...v);
    db.close();
    return result;
  };
  const admin = await person("admin");
  await admin.fill("login", { login: "admin", password });
  for (const [login, name, role] of [["lehrer", "Frau Beispiel", "teacher"], ["zweit", "Herr Probe", "teacher"], ["anna", "Anna Muster", "student"], ["ben", "Ben Muster", "student"], ["cora", "Cora Muster", "student"]])
    await admin.call("createUser", { login, name, role, password });
  const users = (await admin.call("users")).users;
  const id = (login) => users.find((u) => u.login === login).id;

  const teacher = await enter("lehrer");
  const { id: course } = await teacher.call("createCourse", { title: "Chemie 9b" });
  await teacher.call("member", { course, users: ["anna", "ben", "cora"].map(id), add: true });
  const section = (await teacher.call("createNode", { course, area: "library", kind: "section", title: "Säuren" })).id;
  const task = async (title) =>
    (await teacher.call("createNode", { course, area: "library", parent: section, kind: "page", title, pages: [{ title, body: "Bearbeite die Aufgabe." }] })).id;
  const acid = await task("Säuren im Alltag");

  const click = (p, label, within) =>
    p.js(`[...document.querySelectorAll(${JSON.stringify(within)})].find(x=>x.textContent.includes(${JSON.stringify(label.in)})).querySelector(${JSON.stringify(label.button)}).click()`);
  const date = (days) => {
    const d = new Date(Date.now() + days * 864e5);
    return [d.getFullYear(), d.getMonth() + 1, d.getDate()].map((n) => String(n).padStart(2, "0")).join("-");
  };
  const set = (p, selector, value) =>
    p.js(`(()=>{const f=document.querySelector(${JSON.stringify(selector)});f.value=${JSON.stringify(value)};f.dispatchEvent(new Event('input',{bubbles:true}))})()`);
  const shots = async (p, name) => {
    if (!process.env.SHOTS) return;
    await p.shot(name);
    await p.js("document.querySelector('#theme').click()");
    await p.shot(name + "-dunkel");
    await p.js("document.querySelector('#theme').click()");
    for (const design of ["classic", "revu", "modern"]) {
      await p.js(`(()=>{const s=document.querySelector('#design');s.value='${design}';s.onchange()})()`);
      if (design === "modern") break;
      await fits(p);
      await p.shot(name + "-" + design);
    }
  };
  const fits = async (p) => assert.ok(await p.js("document.documentElement.scrollWidth<=innerWidth"), "Nichts ragt über den Rand");

  // Distribute with a due date; 23:59 is preset.
  await teacher.open("#" + course + "/" + acid);
  await teacher.press("Verteilen …");
  assert.equal(await teacher.js("document.querySelector('dialog [name=time]').value"), "23:59");
  await teacher.js(`(()=>{const d=document.querySelector('dialog');d.querySelector('[name=all]').checked=true;d.querySelector('[name=date]').value='${date(1)}'})()`);
  await teacher.shot("verteilen-frist");
  await teacher.press("Weiter", "dialog");
  await teacher.see("Frist:", "dialog");
  await teacher.press("Verteilen", "dialog");
  await teacher.see("Verteilt · 3");

  // The pupil sees at once what is due, submits, withdraws and submits again.
  const anna = await enter("anna");
  await anna.see("Meine Aufgaben");
  await anna.see("23:59 · morgen");
  await anna.press("Öffnen", "#view");
  await anna.until("document.querySelector('canvas.edit')");
  await anna.see("morgen", "#view");
  await set(anna, "#answers", "Essig und Zitrone");
  await anna.js("document.querySelector('#answers').oninput()");
  await anna.see("Gesichert", "#status");
  await anna.press("Abgeben");
  await anna.see("abgegeben", "#view");
  await anna.press("Abgabe zurückziehen");
  await anna.see("Abgabe zurückgezogen.", "#notice");
  await anna.until("document.querySelector('canvas.edit')");
  await anna.press("Abgeben");
  await anna.see("Abgegeben", "#view");
  const ben = await enter("ben"), cora = await enter("cora");
  for (const [p, text] of [[ben, "Seife"], [cora, "Cola"]]) {
    const mine = (await p.call("course", { course })).nodes.find((n) => n.kind === "page" && n.owner);
    await p.call("save", { id: mine.id, rev: mine.rev, submit: true, content: [{ answer: text, strokes: [], texts: [] }] });
  }

  // Three submissions in a row, with a snippet.
  await teacher.open("#" + course);
  await teacher.see("3 Abgaben zu korrigieren");
  await teacher.see("3 von 3 abgegeben");
  await teacher.js("document.querySelector('.task details').open=true");
  await teacher.see("Cora Muster", ".task");
  await shots(teacher, "aufgaben-lehrkraft");
  await teacher.press("Korrigieren", "#view");
  await teacher.see("1 von 3", ".peers");
  assert.equal(await teacher.js("document.querySelector('#answers').value"), "Essig und Zitrone");
  await set(teacher, "#feedback", "Sauber begründet, weiter so.");
  await teacher.press("Als Textbaustein speichern");
  await teacher.until("document.querySelectorAll('.snippet').length===1");
  await set(teacher, "#feedback", "");
  await teacher.press("Sauber begründet, weiter so.", ".snippets");
  assert.equal(await teacher.js("document.querySelector('#feedback').value"), "Sauber begründet, weiter so.");
  await teacher.js("document.querySelector('.snippets').scrollIntoView({block:'center'})");
  await shots(teacher, "textbausteine");
  // Unsent feedback and unsaved strokes survive stepping forward and back.
  await teacher.line();
  await teacher.press("Nächste Abgabe ›");
  await teacher.see("2 von 3", ".peers");
  assert.ok(!(await teacher.call("page", { id: (await teacher.js("location.hash")).split("/")[1] })).correction);
  await teacher.press("‹ Vorige Abgabe");
  await teacher.see("1 von 3", ".peers");
  assert.equal(await teacher.js("document.querySelector('#feedback').value"), "Sauber begründet, weiter so.");
  const first = (await teacher.js("location.hash")).split("/")[1];
  assert.equal((await teacher.call("page", { id: first })).correction.content[0].strokes.length, 1, "Korrektur gesichert");
  // Delete a snippet, and broken stored data does no harm.
  await teacher.js("document.querySelector('[data-do=unsnippet]').click()");
  await teacher.until("!document.querySelector('.snippet')");
  const key = "nwSnippets:" + id("lehrer");
  await teacher.js(`localStorage.setItem('${key}','{kaputt')`);
  await teacher.press("Nächste Abgabe ›");
  await teacher.see("2 von 3", ".peers");
  assert.equal(await teacher.js("document.querySelectorAll('.snippet').length"), 0);
  await teacher.js(`localStorage.setItem('${key}',JSON.stringify([7,null,"Sauber begründet, weiter so."]))`);
  await teacher.press("‹ Vorige Abgabe");
  await teacher.see("1 von 3", ".peers");
  assert.equal(await teacher.js("document.querySelectorAll('.snippet').length"), 1);
  await shots(teacher, "korrigieren");
  assert.ok(await teacher.js("document.querySelector('aside').scrollWidth<=document.querySelector('aside').clientWidth"), "Seitenleiste scrollt nicht quer");
  await teacher.press("Korrektur abschließen");
  await teacher.see("2 von 3", ".peers");
  await teacher.see("Ben Muster", "#view h2");
  await set(teacher, "#feedback", "Bitte nenne ein Beispiel.");
  await teacher.press("Überarbeiten lassen");
  await teacher.see("3 von 3", ".peers");
  await teacher.press("Sauber begründet, weiter so.", ".snippets");
  await teacher.press("Korrektur abschließen");
  await teacher.see("Alle Abgaben dieser Aufgabe sind korrigiert.", "#notice");
  await teacher.see("Nichts zu korrigieren.");

  // The pupils see the result and the dot; opening removes it.
  await anna.open();
  await anna.see("Meine Aufgaben");
  await anna.until("document.querySelector('#view .mine .new')");
  assert.ok(await anna.js("document.querySelector('#view .mine').textContent.includes('neu')"), "Text für Vorleseprogramme");
  const bookFold = "document.querySelector('aside .fold[data-id^=\"book:\"]')";
  if (await anna.js(bookFold + ".getAttribute('aria-expanded')==='true'")) await anna.js(bookFold + ".click()");
  assert.ok(await anna.js("!!document.querySelector('aside [data-do=go][data-id^=\"book:\"] .new')"), "Punkt am geschlossenen Heft");
  await shots(anna, "rueckgabe");
  // A tab in the background has not shown anything.
  assert.equal(await anna.js("document.hidden"), true);
  await anna.front();
  await anna.press("Öffnen", "#view");
  await anna.see("Sauber begründet", "#view");
  await anna.until("!document.querySelector('aside [data-do=go][data-id^=\"book:\"] .new')");
  await anna.press("Chemie 9b", "aside");
  await anna.see("Meine Aufgaben");
  await anna.until("!document.querySelector('#view .mine .new')");
  await ben.open();
  await ben.see("Zur Überarbeitung");
  assert.ok(await ben.js("!!document.querySelector('.mine.returned')"));

  // Overdue and late, with times set directly in the database.
  const base = await task("Basen");
  await teacher.call("distribute", { id: base, all: true, section: "Allgemein", due: Math.floor(Date.now() / 1000) + 3600 });
  sql("update tasks set due=unixepoch()-2*86400 where node in (select id from nodes where source=?)", base);
  await anna.open();
  await anna.see("seit 2 Tagen überfällig");
  assert.ok((await anna.text(".mine")).includes("Basen"), "Überfälliges steht oben");
  await click(anna, { in: "Basen", button: "button" }, "#view .mine");
  await anna.until("document.querySelector('canvas.edit')");
  await anna.press("Abgeben");
  await anna.see("verspätet", "#view");
  const phone = await person("ben", 390, 800);
  await phone.fill("login", { login: "ben", password: password + "!" });
  await phone.see("seit 2 Tagen überfällig");
  await fits(phone);
  await shots(phone, "aufgaben-telefon");
  await click(phone, { in: "Basen", button: "button" }, "#view .mine");
  await phone.until("document.querySelector('canvas.edit')");
  await fits(phone);
  await phone.shot("aufgabe-telefon-seite");
  await teacher.open("#" + course);
  await teacher.see("2 überfällig");

  // Change and remove a due date.
  const basics = { in: "Basen", button: "[data-do=due]" };
  await click(teacher, basics, ".task");
  await teacher.until("document.querySelector('dialog [name=date]')");
  await set(teacher, "dialog [name=date]", date(5));
  await set(teacher, "dialog [name=time]", "08:00");
  await teacher.shot("frist");
  await teacher.press("Speichern", "dialog");
  await teacher.until("!document.querySelector('.task .tag.overdue') && document.querySelector('#view').innerText.includes('08:00')");
  await ben.open();
  await ben.see("08:00");
  await click(teacher, basics, ".task");
  await teacher.until("document.querySelector('dialog [name=none]')");
  await teacher.js("document.querySelector('dialog [name=none]').checked=true");
  await teacher.press("Speichern", "dialog");
  await teacher.see("Ohne Frist");
  await ben.open();
  await ben.see("Ohne Frist");

  // Second teacher: may correct, may not archive.
  const manage = () => teacher.js("document.querySelector('[data-key=verwalten]').open=true");
  await manage();
  await teacher.press("Lehrkraft hinzufügen …");
  await teacher.js("document.querySelector('dialog [name=users]').checked=true");
  await teacher.press("Hinzufügen", "dialog");
  await teacher.see("Herr Probe", "[data-key=verwalten]");
  const second = await enter("zweit");
  await second.see("1 Abgabe zu korrigieren");
  await second.js("document.querySelector('[data-key=verwalten]').open=true");
  assert.ok(!(await second.text("[data-key=verwalten]")).includes("Kurs archivieren"));
  assert.ok(!(await second.text("[data-key=verwalten]")).includes("Umbenennen …"));
  await second.press("Korrigieren", "#view");
  await second.see("1 von 1", ".peers");
  await second.press("Korrektur abschließen");
  await second.see("Alle Abgaben dieser Aufgabe sind korrigiert.", "#notice");

  // Forgotten password.
  await teacher.open("#" + course);
  await teacher.idle();
  await teacher.until("document.querySelector('[data-key=klasse]')");
  await teacher.js("document.querySelector('[data-key=klasse]').open=true");
  await teacher.js(`[...document.querySelectorAll('#hits .line')].find(x=>x.textContent.includes('Cora')).querySelector('[data-do=resetPupil]').click()`);
  await teacher.until("document.querySelector('dialog code, dialog .code')");
  await teacher.shot("passwort");
  const fresh = await teacher.js("document.querySelector('dialog .code b').textContent");
  await teacher.press("Fertig", "dialog");
  const again = await person("cora");
  await again.fill("login", { login: "cora", password: fresh });
  await again.see("Passwort ändern");

  // Rename, copy, archive, look into the archive, bring back.
  await manage();
  await teacher.press("Umbenennen …", "[data-key=verwalten]");
  await set(teacher, "dialog [name=title]", "Chemie 10b");
  await teacher.press("Speichern", "dialog");
  await teacher.see("Chemie 10b", "#view h1");
  await manage();
  await shots(teacher, "kurs-verwalten");
  await teacher.press("Für neues Schuljahr kopieren …");
  await set(teacher, "dialog [name=title]", "Chemie 9b neu");
  await teacher.press("Kopieren", "dialog");
  await teacher.see("Chemie 9b neu", "#view h1");
  await teacher.see("Schülerinnen und Schüler · 0");
  await teacher.see("Noch nichts verteilt.");
  await teacher.press("Chemie 10b", "aside");
  await manage();
  await teacher.press("Kurs archivieren");
  await teacher.see("Archiviert.", "#notice");
  assert.ok(!(await teacher.text("aside")).includes("Chemie 10b"));
  await ben.open();
  await ben.see("Dir wurde noch kein Kurs zugewiesen.");
  await teacher.press("Archiv", "aside");
  await teacher.see("Chemie 10b");
  await teacher.shot("archiv");
  await teacher.press("Ansehen", "main");
  await teacher.see("Dieser Kurs ist archiviert.");
  await teacher.press("Inhaltsbibliothek", "aside");
  await teacher.press("Säuren", "#view aside, aside");
  assert.ok(!(await teacher.text("#view")).includes("Verteilen"));
  await teacher.press("Chemie 10b (Archiv)", "aside");
  await teacher.see("Dieser Kurs ist archiviert.");
  await teacher.shot("archiv-kurs");
  await teacher.press("Zurückholen", "#view");
  await teacher.see("Der Kurs ist wieder aktiv.", "#notice");
  await ben.open();
  await ben.see("Meine Aufgaben");

  // A full course: 30 pupils and 60 tasks.
  const big = (await teacher.call("createCourse", { title: "Groß 8a" })).id;
  const db = new DatabaseSync(directory + "/kurse.sqlite");
  db.exec("PRAGMA busy_timeout=3000;BEGIN");
  for (let i = 0; i < 30; i++) {
    db.prepare("insert into users(id,login,name,role,pass) values(?,?,?,'student','x')").run("s" + i, "kind" + i, `Kind ${i + 10} Muster`);
    db.prepare("insert into people(user,org) select ?,id from orgs").run("s" + i);
    db.prepare("insert into members values(?,?)").run(big, "s" + i);
  }
  db.exec("COMMIT");
  db.close();
  const folder = (await teacher.call("createNode", { course: big, area: "library", kind: "folder", title: "Aufgaben" })).id;
  await teacher.js(`(async()=>{const call=(d)=>fetch('/api',{method:'POST',headers:{'Content-Type':'application/json','X-Notizwerk':'1'},body:JSON.stringify({api:2,...d})}).then(r=>r.json());
    for(let i=1;i<=60;i++)await call({op:'createNode',course:'${big}',area:'library',parent:'${folder}',kind:'page',title:'Aufgabe '+i,pages:[{title:'A'}]})})()`);
  await teacher.call("distribute", { id: folder, all: true, due: Math.floor(Date.now() / 1000) + 86400 });
  sql("update leaves set state='submitted' where node in (select id from nodes where course=? and owner is not null and title like '%1')", big);
  await teacher.open("#" + course);
  await teacher.until(`document.querySelector('aside [data-id="${big}"]')`);
  await teacher.idle();
  const time = await teacher.js(`new Promise((ok)=>{const s=performance.now();new MutationObserver((_,o)=>{if(document.querySelectorAll('#view .task').length===60){o.disconnect();document.body.offsetHeight;ok(performance.now()-s)}}).observe(document.querySelector('main'),{childList:true,subtree:true});document.querySelector('aside [data-id="${big}"]').click()})`);
  t.diagnostic(`Kurs mit 30 Lernenden und 60 Aufgaben: ${Math.round(time)} ms`);
  assert.ok(time < 300, "Kursseite in " + time + " ms");
  await teacher.see("180 Abgaben zu korrigieren");
  await teacher.shot("viele-aufgaben");
  const narrow = await person("lehrer", 390, 800);
  await narrow.fill("login", { login: "lehrer", password: password + "!" });
  await narrow.open("#" + big);
  await narrow.until("document.querySelectorAll('#view .task').length===60");
  await fits(narrow);
  await shots(narrow, "lehrkraft-telefon");
  await narrow.press("Korrigieren", "#view");
  await narrow.see("1 von 30", ".peers");
  await fits(narrow);
  assert.ok(await narrow.js("new Set([...document.querySelector('.peers').children].map(x=>Math.round(x.getBoundingClientRect().top/20))).size===1"), "Abgaben-Leiste in einer Zeile");
  assert.ok(await narrow.js("[...document.querySelectorAll('aside > div')].every(x=>x.parentElement.scrollWidth<=x.parentElement.clientWidth)"));
  await narrow.shot("korrigieren-telefon");
});
