// The web app: a new notebook, writing, reloading, and a page of the app with fields unknown here.
import { browser, missing } from "./browser-helpers.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";

test("Webapp", { skip: missing && "Firefox fehlt", timeout: 120000 }, async (t) => {
  const { person, password, errors, cmd } = await browser(t);
  const p = await person("admin", 1280, 860);
  await p.fill("login", { login: "admin", password });

  // A page as the app writes it, with an object and fields nobody here knows.
  const book = crypto.randomUUID(), page = crypto.randomUUID(), order = crypto.randomUUID();
  const ink = { color: "FF0000", end: "00A991", gradient: false, width: 10, smooth: 25, enabled: true, neu: 1 };
  const item = { id: crypto.randomUUID().toUpperCase(), kind: "Stift", box: [[95, 195], [310, 10]], ink, points: [[5, 5], [305, 5]], value: "", asset: "", index: 1, locked: false, hidden: false, neuesFeld: { a: [1.25] } };
  const odd = { ...item, id: crypto.randomUUID().toUpperCase(), kind: "Zukunft", box: [[100, 300], [80, 40]], points: [] };
  const content = { v: 1, extra: 7, page: { id: page.toUpperCase(), book: "", name: "Zelle", node: book.toUpperCase(), paper: "Endlos", grid: "Punkte", kommt: "noch", items: [item, odd] } };
  const { born } = await p.call("bookOn", { book, title: "Biologie" });
  const push = (id, kind, base, x) => p.call("push", { book, born, entries: [{ id, kind, base, files: [], body: JSON.stringify(x) }] });
  await push(book, "node", 0, { v: 1, node: { id: book.toUpperCase(), title: "Biologie", kind: "Heft" } });
  const { rev } = (await push(page, "page", 0, content)).results[0];
  const load = async (b, kind = "page") => (await p.call("pull", { books: [{ ...b, since: 0 }] })).books[0].entries.filter((e) => e.kind === kind && e.body).map((e) => ({ ...e, body: JSON.parse(e.body) }));

  const saved = () => p.until("document.querySelector('.saved')?.textContent==='Gesichert'");
  const draw = async (...points) => {
    const [x, y] = JSON.parse(await p.js("JSON.stringify((r=>[r.left,r.top])(document.querySelector('.stage').getBoundingClientRect()))"));
    const at = ([a, b]) => ({ x: Math.round(x + a), y: Math.round(y + b) });
    await cmd("input.performActions", { context: p.context, actions: [{ type: "pointer", id: "m", actions: [
      { type: "pointerMove", ...at(points[0]) }, { type: "pointerDown", button: 0 }, ...points.slice(1).map((q) => ({ type: "pointerMove", ...at(q), duration: 60 })), { type: "pointerUp", button: 0 }] }] });
  };
  await p.open("app");
  await p.until("document.querySelector('.tree .page.on')");
  await saved();
  await p.js("document.querySelector('.pen[title=Kugelschreiber]').click()");
  await draw([300, 500], [380, 540], [460, 500]);
  await p.until("document.querySelector('.saved').textContent==='Sichere …'");
  await saved();
  let [now] = await load({ id: book, born });
  assert.deepEqual(now.body.page.items.slice(0, 2), [item, odd], "Unbekanntes bleibt erhalten");
  assert.deepEqual([now.body.extra, now.body.page.kommt], [7, "noch"]);
  const mine = now.body.page.items[2];
  assert.equal(mine.kind, "Stift");
  for (const k of ["id", "box", "ink", "points", "value", "asset", "index", "locked", "hidden"]) assert.ok(k in mine, k);
  for (const k of ["color", "end", "gradient", "width", "smooth", "enabled"]) assert.ok(k in mine.ink, k);

  // The same page changes elsewhere while the browser has a change of its own.
  const other = { ...item, id: crypto.randomUUID().toUpperCase(), box: [[95, 395], [310, 10]] };
  await push(page, "page", now.rev, { ...now.body, page: { ...now.body.page, items: [...now.body.page.items, other] } });
  await draw([300, 600], [460, 600]);
  await p.until("document.querySelector('.saved').textContent==='Sichere …'");
  await saved();
  [now] = await load({ id: book, born });
  assert.equal(now.body.page.items.length, 5);
  assert.ok(now.body.page.items.some((x) => x.id === other.id) && now.rev > rev);

  // A new notebook with writing on it.
  await p.js("document.querySelector('.rail .plus').click()");
  await p.until("document.querySelector('dialog input')");
  await p.js("(()=>{const i=document.querySelector('dialog input');i.value='Physik';i.form.requestSubmit()})()");
  await p.until("document.querySelector('.bookhead')?.innerText.includes('Physik')");
  await p.js("document.querySelector('.aa').click()");
  await draw([320, 300], [320, 300]);
  await p.until("document.activeElement.classList.contains('write')");
  await cmd("input.performActions", { context: p.context, actions: [{ type: "key", id: "k", actions: [..."Kraft\uE006Weg"].flatMap((value) => [{ type: "keyDown", value }, { type: "keyUp", value }]) }] });
  await p.js("[...document.querySelectorAll('.float button')].find(b=>b.textContent==='Fertig').click()");
  await saved();
  await p.shot("app-hell");
  await p.js("location.reload()");
  await p.until("document.querySelector('.bookhead')?.innerText.includes('Physik')");
  const list = (await p.call("books")).books.find((b) => b.title === "Physik");
  const [physik] = await load(list);
  assert.ok(physik.body.page.items.some((x) => x.value === "Kraft\nWeg"));
  assert.equal((await load(list, "order")).length, 1);
  // Signing out on the overview leaves no notebooks in the browser.
  assert.equal(await p.js("indexedDB.databases().then(l=>l.length)"), 1);
  await p.open("");
  await p.until("document.querySelector('[data-do=logout]') && document.querySelector('main a[href^=\"/app\"]')");
  await p.js("document.querySelector('[data-do=logout]').click()");
  await p.until("document.querySelector('[name=login]')");
  assert.equal(await p.js("indexedDB.databases().then(l=>l.length)"), 0);
  assert.deepEqual(errors, []);
});
