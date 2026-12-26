// A server with an empty database and a hidden Firefox, driven over WebDriver BiDi.
import { app } from "./server.mjs";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
export const firefox =
  process.env.FIREFOX ?? "/Applications/Firefox.app/Contents/MacOS/firefox";
export const missing = !existsSync(firefox);
export async function browser(t) {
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
      context,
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
      front: () => cmd("browsingContext.activate", { context }),
      // The API as this person.
      call: async (op, data = {}) =>
        JSON.parse(await p.js(`fetch('/api',{method:'POST',headers:{'Content-Type':'application/json','X-Notizwerk':'1'},body:JSON.stringify(${JSON.stringify({ op, api: 2, ...data })})}).then(async r=>{const v=await r.json();if(!r.ok)throw Error(v.error);return JSON.stringify(v)})`)),
      see: (text, root = "main") => p.until(`document.querySelector(${JSON.stringify(root)})?.innerText.includes(${JSON.stringify(text)})`),
      text: (root = "main") => p.js(`document.querySelector(${JSON.stringify(root)}).innerText`),
      async line() {
        const r = JSON.parse(await p.js("(()=>{const c=document.querySelector('canvas');c.scrollIntoView();const r=c.getBoundingClientRect();return JSON.stringify([r.left,r.top,r.width])})()"));
        const at = (a, b) => ({ x: Math.round(r[0] + r[2] * a), y: Math.round(r[1] + r[2] * b) });
        await cmd("input.performActions", { context, actions: [{ type: "pointer", id: "m", actions: [
          { type: "pointerMove", ...at(0.2, 0.15) }, { type: "pointerDown", button: 0 },
          { type: "pointerMove", ...at(0.6, 0.3), duration: 80 }, { type: "pointerUp", button: 0 }] }] });
      },
      // Moves the mouse with the button down along points of the sheet, as parts of its width.
      async drag(...points) {
        const r = JSON.parse(await p.js("(()=>{const c=document.querySelector('.sheet canvas');c.scrollIntoView();const r=c.getBoundingClientRect();return JSON.stringify([r.left,r.top,r.width])})()"));
        const at = ([a, b]) => ({ x: Math.round(r[0] + r[2] * a), y: Math.round(r[1] + r[2] * b) });
        await cmd("input.performActions", { context, actions: [{ type: "pointer", id: "m", actions: [
          { type: "pointerMove", ...at(points[0]) }, { type: "pointerDown", button: 0 },
          ...points.slice(1).map((q) => ({ type: "pointerMove", ...at(q), duration: 60 })), { type: "pointerUp", button: 0 }] }] });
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
  const enter = async (login, w, h) => {
    const p = await person(login, w, h);
    await p.fill("login", { login, password });
    await p.fill("password", { current: password, password: password + "!" });
    return p;
  };
  return { directory, password, person, enter, cmd, errors };
}
