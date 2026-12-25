// Drives the real pages in a hidden Firefox. Skipped where Firefox is missing.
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
      open: (hash = "") => cmd("browsingContext.navigate", { context, url: url + "/" + hash, wait: "complete" }),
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
        if (!(await p.js("!!document.querySelector('dialog')"))) await p.idle();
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
  await teacher.see("Klasse · 0");
  for (const name of ["Anna", "Ben"]) {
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
  assert.deepEqual(errors, []);
});
