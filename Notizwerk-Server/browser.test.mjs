// Drives the real pages in a hidden Firefox. Skipped where Firefox is missing.
import { DatabaseSync } from "node:sqlite";
import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
const firefox =
  process.env.FIREFOX ?? "/Applications/Firefox.app/Contents/MacOS/firefox";
test("Kursnotizbuch im Browser", { skip: !existsSync(firefox) }, async (t) => {
  const directory = mkdtempSync(tmpdir() + "/nw-"),
    profile = mkdtempSync(tmpdir() + "/nwff-"),
    password = "nur-ein-test-1";
  const srv = await app({ directory, admin: "admin", password, local: true });
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  const url = "http://127.0.0.1:" + srv.address().port;
  const ff = spawn(firefox, ["--headless", "--no-remote", "--profile", profile, "--remote-debugging-port", "0"], { stdio: ["ignore", "ignore", "pipe"] });
  t.after(async () => {
    ff.kill();
    await new Promise((ok) => (ff.exitCode !== null || ff.signalCode ? ok() : ff.once("exit", ok)));
    srv.closeAllConnections();
    srv.close();
    rmSync(directory, { recursive: true });
    rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
  });
  const address = await new Promise((ok, no) => {
    let out = "";
    setTimeout(() => no(Error("Firefox startet nicht")), 30000).unref();
    ff.stderr.on("data", (d) => {
      out += d;
      const m = out.match(/listening on (ws:\S+)/);
      if (m) ok(m[1]);
    });
  });
  const ws = new WebSocket(address + "/session");
  await new Promise((ok, no) => ((ws.onopen = ok), (ws.onerror = no)));
  let last = 0;
  const waiting = new Map(), errors = [];
  ws.onmessage = ({ data }) => {
    const m = JSON.parse(data);
    if (m.method === "log.entryAdded" && m.params.type === "javascript") errors.push(m.params.text);
    if (m.id) waiting.get(m.id)?.(m);
  };
  const cmd = (method, params = {}) =>
    new Promise((ok, no) => {
      const id = ++last;
      waiting.set(id, (m) => (m.type === "error" ? no(Error(method + " " + m.message)) : ok(m.result)));
      ws.send(JSON.stringify({ id, method, params }));
    });
  await cmd("session.new", { capabilities: { alwaysMatch: { unhandledPromptBehavior: { default: "accept" } } } });
  await cmd("session.subscribe", { events: ["log.entryAdded"] });
  // Separate cookies for each person.
  async function person(login, width = 1300, height = 900) {
    const { userContext } = await cmd("browser.createUserContext");
    const { context } = await cmd("browsingContext.create", { type: "tab", userContext });
    await cmd("browsingContext.setViewport", { context, viewport: { width, height } });
    const p = {
      open: (path = "") => cmd("browsingContext.navigate", { context, url: url + "/" + path, wait: "complete" }),
      async js(expression) {
        const r = await cmd("script.evaluate", { expression, awaitPromise: true, target: { context }, userActivation: true });
        if (r.type === "exception") throw Error(login + ": " + r.exceptionDetails.text + " · " + expression);
        return r.result.value;
      },
      async until(expression) {
        for (let i = 0; i < 150; i++) {
          if (await p.js(`!!(${expression})`)) return;
          await new Promise((ok) => setTimeout(ok, 40));
        }
        await p.shot("fehler");
        assert.fail(login + " wartet auf " + expression + " · " + (await p.js("document.querySelector('#notice').textContent + ' | ' + document.querySelector('main').innerText.slice(0,400)")));
      },
      idle: () => p.until("!document.body.hasAttribute('aria-busy')"),
      // Clicks the visible button with this text.
      async press(text, root = "body") {
        const find = `[...document.querySelectorAll(${JSON.stringify(root + " button")})].find(b=>b.offsetParent&&b.textContent.trim()===${JSON.stringify(text)})`;
        await p.until(find);
        if (!(await p.js("!!document.querySelector('dialog')"))) await p.idle();
        await p.js(find + ".click()");
        await new Promise((ok) => setTimeout(ok, 60));
        await p.until("!document.body.hasAttribute('aria-busy') || !!document.querySelector('dialog')");
      },
      async fill(form, values) {
        await p.until(`document.querySelector('[data-form=${form}]')`);
        await p.js(`(()=>{const f=document.querySelector('[data-form=${form}]');f.closest('details')?.setAttribute('open','');for(const [k,v] of Object.entries(${JSON.stringify(values)}))f.elements[k].value=v;f.requestSubmit()})()`);
        await new Promise((ok) => setTimeout(ok, 60));
        await p.idle();
      },
      see: (text, root = "main") => p.until(`document.querySelector(${JSON.stringify(root)})?.innerText.includes(${JSON.stringify(text)})`),
      text: (root = "main") => p.js(`document.querySelector(${JSON.stringify(root)}).innerText`),
      async line() {
        const r = JSON.parse(await p.js("(()=>{const c=document.querySelector('canvas');c.scrollIntoView();const r=c.getBoundingClientRect();return JSON.stringify([r.left,r.top,r.width])})()"));
        const at = (a, b) => ({ x: Math.round(r[0] + r[2] * a), y: Math.round(r[1] + r[2] * b) });
        await cmd("input.performActions", { context, actions: [{ type: "pointer", id: "m", actions: [
          { type: "pointerMove", ...at(0.2, 0.15) }, { type: "pointerDown", button: 0 },
          { type: "pointerMove", ...at(0.6, 0.3), duration: 80 }, { type: "pointerUp", button: 0 }] }] });
      },
      async shot(name) {
        if (!process.env.SHOTS) return;
        const { data } = await cmd("browsingContext.captureScreenshot", { context });
        writeFileSync(`${process.env.SHOTS}/web-${name}.png`, Buffer.from(data, "base64"));
      },
    };
    await p.open();
    await p.until("document.querySelector('[data-form=login]')");
    return p;
  }
  const admin = await person("admin");
  await admin.fill("login", { login: "admin", password });
  await admin.press("Nutzer", "nav");
  for (const [login, name, role] of [["lehrer", "Frau Beispiel", "teacher"], ["anna", "Anna Muster", "student"], ["ben", "Ben Muster", "student"]]) {
    await admin.fill("createUser", { login, name, role, password });
    await admin.see(name);
  }
  const enter = async (login, w, h) => {
    const p = await person(login, w, h);
    await p.fill("login", { login, password });
    await p.fill("password", { current: password, password: password + "!" });
    return p;
  };
  const teacher = await enter("lehrer");
  await teacher.fill("createCourse", { title: "Chemie 9b" });
  await teacher.see("Schülerinnen und Schüler · 0");
  for (const name of ["Anna", "Ben"]) {
    await teacher.js(`(()=>{const f=document.querySelector('#seek');f.value=${JSON.stringify(name)};f.dispatchEvent(new Event('input',{bubbles:true}))})()`);
    await teacher.js(`(()=>{const row=[...document.querySelectorAll('[data-key=klasse] .line')].find(r=>r.textContent.includes(${JSON.stringify(name)}));row.querySelector('button').click()})()`);
    await teacher.see(name, "aside");
  }
  const cid = await teacher.js("location.hash.slice(1)");
  // Group and preparation.
  await teacher.js("document.querySelector('[data-key=gruppen]').open=true");
  await teacher.press("Neue Gruppe");
  await teacher.js("(()=>{const d=document.querySelector('dialog');d.querySelector('[name=title]').value='Gruppe A';d.querySelector('[name=members]').checked=true})()");
  await teacher.shot("gruppe");
  await teacher.press("Speichern", "dialog");
  await teacher.see("Gruppe A");
  await teacher.press("Vorbereitung", "aside");
  await teacher.see("Nur für Lehrkräfte");
  await teacher.fill("newNode", { title: "Alkane", kind: "section" });
  await teacher.see("Alkane", "#view h1");
  await teacher.fill("newPage", { title: "Ethan", body: "Zeichne das Molekül." });
  await teacher.see("Zeichne das Molekül.");
  const page = await teacher.js("location.hash");
  // Distribute to the group, check the list first.
  await teacher.press("Verteilen …");
  await teacher.js("document.querySelector('dialog [name=groups]').checked=true");
  await teacher.shot("verteilen");
  await teacher.press("Weiter", "dialog");
  await teacher.see("Anna Muster", "dialog");
  assert.ok(!(await teacher.text("dialog")).includes("Ben"));
  await teacher.press("Verteilen", "dialog");
  await teacher.see("Verteilt · 1");
  await teacher.shot("lehrkraft-seite");

  // Anna sees her copy, not the template.
  const anna = await enter("anna");
  await anna.see("Ethan");
  assert.ok(!(await anna.text()).includes("Vorbereitung"));
  assert.ok(!(await anna.text()).includes("Ben"));
  await anna.press("Öffnen", "#view");
  await anna.until("document.querySelector('canvas.edit')");
  await anna.line();
  await anna.js("(()=>{const a=document.querySelector('#answers');a.value='C2H6';a.oninput()})()");
  await anna.see("Gesichert", "#status");
  await anna.press("Abgeben");
  await anna.see("Abgegeben");
  // The address of the template tells her nothing.
  await anna.open(page);
  await anna.until("document.querySelector('#notice').textContent.includes('Nicht freigegeben')");

  // Correction on top of the page.
  await teacher.press("Chemie 9b", "aside");
  await teacher.press("Öffnen", "#view");
  await teacher.see("Korrektur", ".tools");
  assert.equal(await teacher.js("document.querySelector('#answers').value"), "C2H6");
  await teacher.line();
  await teacher.see("Gesichert", "#status");
  await teacher.js("document.querySelector('#feedback').value='Gut!'");
  await teacher.shot("korrektur");
  await teacher.press("Korrektur abschließen");
  await teacher.see("Korrigiert");
  await anna.press("Chemie 9b", "aside");
  await anna.press("Aktualisieren", "#view");
  await anna.press("Öffnen", "#view");
  await anna.see("Gut!");
  assert.equal(await anna.js("document.querySelectorAll('canvas.edit').length"), 0);
  assert.equal(await anna.js("document.querySelector('[name=layer]').checked"), true);
  await anna.shot("schuelerin");

  // Publish by moving.
  await teacher.open(page);
  await teacher.see("Zeichne das Molekül.");
  await teacher.press("Verschieben …");
  await teacher.js("(()=>{const s=document.querySelector('dialog [name=to]');s.value='library';s.onchange()})()");
  await teacher.press("Verschieben", "dialog");
  await teacher.see("Inhaltsbibliothek", ".crumbs");
  await anna.open(page);
  await anna.see("Zeichne das Molekül.");
  await anna.press("Mein Heft", "aside");
  await anna.see("Du und deine Lehrkräfte");
  await anna.fill("newPage", { title: "Mitschrift" });
  await anna.see("Mitschrift", "#view h2");

  const phone = await person("anna", 390, 800);
  await phone.fill("login", { login: "anna", password: password + "!" });
  await phone.see("Mein Heft");
  assert.ok(await phone.js("document.documentElement.scrollWidth<=innerWidth"), "Nichts ragt über den Rand");
  assert.equal(await phone.js("!!document.querySelector('aside [data-do=go]').offsetParent"), false);
  await phone.shot("telefon");

  // A page of the course with a code, and an account created by the teacher.
  await teacher.open(page);
  await teacher.see("Zeichne das Molekül.");
  await teacher.press("Mit Code zeigen …");
  await teacher.js("document.querySelector('dialog [name=code]').value='Ethan-2026'");
  await teacher.shot("code");
  await teacher.press("Code erstellen", "dialog");
  await teacher.see("ETHAN2026", "dialog");
  await teacher.shot("code-fertig");
  await teacher.press("Fertig", "dialog");
  await teacher.see("Code aktiv …");
  const visitor = await person("besuch", 390, 800);
  await visitor.js("document.querySelector('a[href=\"/code\"]').click()");
  await visitor.see("Mit Code ansehen");
  const enter2 = (word) => visitor.js(`(()=>{const f=document.querySelector('main form');f.password.value='${word}';f.requestSubmit()})()`);
  await enter2("falsch-2026");
  await visitor.see("gilt nicht oder ist abgelaufen", "#notice");
  await enter2("ethan 2026");
  await visitor.see("Zeichne das Molekül.");
  assert.ok((await visitor.text()).includes("sichtbar bis") || (await visitor.text()).includes("SICHTBAR BIS"));
  assert.ok(await visitor.js("document.documentElement.scrollWidth<=innerWidth"));
  await visitor.shot("code-besuch");
  await teacher.press("Code aktiv …");
  await teacher.js("document.querySelector('dialog [name=end]').checked=true");
  await teacher.press("Übernehmen", "dialog");
  await visitor.js("dispatchEvent(new Event('hashchange'))");
  await visitor.see("gilt nicht oder ist abgelaufen", "#notice");
  // Pages from the app are pictures, with links between them.
  const word = await teacher.js(`(async()=>{
    const call=async(op,d={})=>{const r=await fetch('/api',{method:'POST',headers:{'Content-Type':'application/json','X-Notizwerk':'1'},body:JSON.stringify({op,api:2,...d})});const v=await r.json();if(!r.ok)throw Error(op+v.error);return v};
    const c=document.createElement('canvas');c.width=1240;c.height=1754;const x=c.getContext('2d');x.fillStyle='#fff';x.fillRect(0,0,1240,1754);x.fillStyle='#174';x.font='90px sans-serif';x.fillText('Propan',120,200);x.fillRect(120,240,600,8);
    const course=location.hash.slice(1).split('/')[0],page=(title,links=[])=>({course,kind:'page',title,parent,pages:[{title,image:c.toDataURL('image/png')}],links});
    const parent=(await call('createNode',{course,area:'library',kind:'section',title:'Gase'})).id;
    const a=(await call('createNode',page('Propan'))).id;await call('createNode',page('Butan',[{page:0,x:.1,y:.1,w:.5,h:.1,target:a}]));
    return (await call('setCode',{id:parent,expires:Math.floor(Date.now()/1000)+600})).code})()`);
  await visitor.open();
  await visitor.open("code#" + word);
  await visitor.until("document.querySelector('.sheet img')?.naturalWidth===1240");
  await visitor.js("document.querySelector('[aria-label=\"Nächste Seite\"]').click()");
  await visitor.see("Butan", "#view h1");
  await visitor.shot("code-bild");
  await visitor.until("!!document.querySelector('.sheet a')");
  await visitor.js("document.querySelector('.sheet a').click()");
  await visitor.see("Propan", "#view h1");
  assert.ok(await visitor.js("document.documentElement.scrollWidth<=innerWidth"));
  await teacher.press("Nutzer", "nav");
  await teacher.see("Ben Muster", "#hits");
  assert.equal(await teacher.js("!!document.querySelector('[data-form=createUser]')"), false);
  // A school with 1500 more accounts.
  const db = new DatabaseSync(directory + "/kurse.sqlite");
  db.exec("PRAGMA busy_timeout=3000;BEGIN");
  for (let i = 0; i < 1500; i++) {
    const cls = 5 + Math.floor(i / 250) + "abcdefghij"[Math.floor((i % 250) / 25)];
    db.prepare("insert into users(id,login,name,role,pass) values(?,?,?,'student','x')").run("s" + i, "kind" + i, `Kind${i} Müller`);
    db.prepare("insert into user_class values(?,?)").run("s" + i, cls);
  }
  db.exec("COMMIT");
  db.close();
  await teacher.open("#" + cid);
  await teacher.until("!!document.querySelector('details[data-key=klasse]')");
  await teacher.js("document.querySelector('details[data-key=klasse]').open=true");
  await teacher.js("(()=>{const f=document.querySelector('#seek');f.value='';f.dispatchEvent(new Event('input',{bubbles:true}))})()");
  await teacher.see("Anna Muster", "#hits");
  const seek = (t) => teacher.js(`(()=>{const f=document.querySelector('#seek');f.value='${t}';const s=performance.now();f.dispatchEvent(new Event('input',{bubbles:true}));return performance.now()-s})()`);
  assert.ok((await seek("muller")) < 200, "Suche bei 1500 Konten");
  await teacher.see("50 von 1500 angezeigt", "#hits");
  await seek("kind1499 mull");
  await teacher.until("document.querySelectorAll('#hits .line').length===1");
  await teacher.press("Hinzufügen", "#hits");
  await teacher.see("Entfernen", "#hits");
  await seek("7b");
  await teacher.see("25 Treffer", "#hits");
  await teacher.shot("schuelersuche");
  await teacher.press("Alle 25 hinzufügen", "#hits");
  await teacher.until("document.querySelector('details[data-key=klasse] summary').textContent.includes('28')");
  // A new account from the search, then a list out of Excel.
  await seek("Carla Neu");
  await teacher.see("Niemand gefunden", "#hits");
  await teacher.press("Neues Schülerkonto …");
  assert.equal(await teacher.js("document.querySelector('dialog [name=name]').value"), "Carla Neu");
  await teacher.press("Konto anlegen", "dialog");
  await teacher.see("carla.neu", "dialog");
  await teacher.press("Fertig", "dialog");
  await teacher.see("Carla Neu", "#hits");
  await teacher.press("Liste einfügen …");
  await teacher.js("(()=>{const d=document.querySelector('dialog');d.querySelector('[name=layout]').value='lfk';d.querySelector('[name=text]').value='Nachname\\tVorname\\tKlasse\\nÖzil\\tMia\\t9b\\nNeu\\tCarla\\t\\nMüller\\tKind3\\t9b'})()");
  await teacher.press("Weiter", "dialog");
  await teacher.see("3 Personen erkannt", "dialog");
  await teacher.see("Mia Özil", "dialog");
  await teacher.press("Anlegen", "dialog");
  await teacher.see("1 schon vorhanden und jetzt im Kurs", "dialog");
  await teacher.see("Kind3 Müller · vorhanden in 5a", "dialog");
  await teacher.see("mia.oezil", "dialog");
  await teacher.shot("schuelerliste");
  await teacher.press("Fertig", "dialog");
  await teacher.see("Mia Özil", "#hits");
  await teacher.press("Nutzer", "nav");
  await teacher.see("angezeigt", "#hits");
  await teacher.shot("schuelerkonten");

  // A private notebook: signed in, then as a guest with its password.
  const pdf = (text) => {
    const stream = `BT /F1 40 Tf 60 700 Td (${text}) Tj ET 60 600 300 4 re f`;
    return `%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>/Annots[<</Type/Annot/Subtype/Link/Rect[60 690 300 740]/A<</S/URI/URI(https://example.org/)>>>>]>>endobj\n4 0 obj<</Length ${stream.length}>>stream\n${stream}\nendstream endobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF`;
  };
  const link = await teacher.js(`(async()=>{
    const call=async(op,d={})=>{const r=await fetch('/api',{method:'POST',headers:{'Content-Type':'application/json','X-Notizwerk':'1'},body:JSON.stringify({op,api:2,...d})});const v=await r.json();if(!r.ok)throw Error(op+v.error);return v};
    const book=crypto.randomUUID(),part=crypto.randomUUID(),ids=[crypto.randomUUID(),crypto.randomUUID()];
    const {born}=await call('bookOn',{book,title:'Biologie'});
    const e=(id,kind,x)=>({id,kind,base:0,files:[],body:JSON.stringify({v:1,...x})});
    await call('push',{book,born,title:'Biologie',entries:[e(book,'node',{node:{title:'Biologie',kind:'book'}}),e(part,'node',{node:{title:'Zelle <b>',kind:'section',parent:book.toUpperCase()}}),
      e(ids[0],'page',{page:{}}),e(ids[1],'page',{page:{}}),e(crypto.randomUUID(),'order',{order:[book,part,ids[1],ids[0]].map(x=>x.toUpperCase())})]});
    await call('webOn',{book,on:true});
    const pages=[];
    for(const [i,text] of [[0,'Mitose'],[1,'Organellen']]){
      const data=new TextEncoder().encode(${JSON.stringify(pdf("@@"))}.replace('@@',text).replace(/Length \\d+/,m=>'Length '+(+m.slice(7)+text.length-2)));
      const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',data))].map(b=>b.toString(16).padStart(2,'0')).join('');
      const r=await fetch('/blob?hash='+hash+'&offset=0&size='+data.length,{method:'POST',headers:{'X-Notizwerk':'1'},body:data});if(!r.ok)throw Error(await r.text());
      pages.push({id:ids[i],source:'1',title:text+' <i>',node:part,text:'Suchwort'+i,hash});
    }
    await call('putViews',{book,pages});
    return (await call('share',{book,password:'Zellkern'})).link})()`);
  await teacher.open();
  await teacher.see("Biologie", "aside");
  await teacher.js("document.querySelector('a.own').click()");
  await teacher.until("document.querySelector('.sheets')?.dataset.ready");
  assert.match(await teacher.text(), /Organellen <i>[^]*Mitose <i>/, "Reihenfolge der App");
  await teacher.shot("heft");
  const guest = await person("gast", 390, 800);
  await guest.open("heft#" + link);
  await guest.see("Gib das Passwort ein");
  assert.ok(!(await guest.js("document.documentElement.innerText+document.title")).includes("Biologie"));
  await guest.shot("heft-passwort");
  const type = (word) => guest.js(`(()=>{const f=document.querySelector('main form');f.password.value='${word}';f.requestSubmit()})()`);
  await type("Falsches1");
  await guest.see("Adresse oder Passwort stimmt nicht.", "#notice");
  await type("Zellkern");
  await guest.until("document.querySelector('.sheets')?.dataset.ready");
  assert.ok(await guest.js("document.documentElement.scrollWidth<=innerWidth"), "Heft passt auf das Telefon");
  assert.ok(await guest.js("(()=>{const c=document.querySelector('.sheet canvas'),d=c.getContext('2d').getImageData(0,0,c.width,c.height).data;for(let i=0;i<d.length;i+=4)if(d[i]<90&&d[i+3]>200)return true})()"), "Seite ist gezeichnet");
  assert.equal(await guest.js("document.querySelector('.sheet a').href"), "https://example.org/");
  await guest.js("document.querySelector('.sidebar').open=true");
  await guest.js("(()=>{const i=document.querySelector('aside input');i.value='suchwort0';i.oninput()})()");
  assert.deepEqual(await guest.js("[...document.querySelectorAll('.tree button:not([hidden])')].map(b=>b.textContent).join()"), "Mitose <i>");
  await guest.js("document.querySelector('.tree button:not([hidden])').click()");
  await guest.see("Mitose <i>", "#view h1");
  await guest.until("document.querySelector('.sheets')?.dataset.ready===document.querySelector('.tree .active').dataset.page");
  await guest.shot("heft-telefon");
  assert.deepEqual(errors, []);
});
