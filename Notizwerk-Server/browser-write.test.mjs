// Writing on an own notebook in the browser, on a picture like the app makes it.
import { browser, missing } from "./browser-helpers.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";

test("Eigenes Heft im Browser beschreiben", { skip: missing && "Firefox fehlt" }, async (t) => {
  const { person, password, errors } = await browser(t);
  const p = await person("admin", 1300, 1900);
  await p.fill("login", { login: "admin", password });
  // Two objects at 100 and 200 points from the top. Colour and clipping of the first mark go on after it.
  const ink = { color: "FF0000", end: "00A991", gradient: false, width: 10, smooth: 25, enabled: true };
  const line = (id, y) => ({ id, kind: "Stift", box: [[95, y - 5], [310, 10]], ink, points: [[5, 5], [305, 5]], value: "", asset: "", index: 1, locked: false, hidden: false, neuesFeld: 1 });
  const one = crypto.randomUUID().toUpperCase(), two = crypto.randomUUID().toUpperCase();
  const stream = "/P <</MCID 1>> BDC 1 0 0 RG 10 w 100 742 m 400 742 l S EMC /P <</MCID 2>> BDC 100 642 m 400 642 l S EMC";
  const pdf = `%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<<>>>>endobj\n4 0 obj<</Length ${stream.length}>>stream\n${stream}\nendstream endobj\ntrailer<</Root 1 0 R>>\n%%EOF`;
  const book = crypto.randomUUID(), page = crypto.randomUUID(), order = crypto.randomUUID();
  const { born } = await p.call("bookOn", { book, title: "Biologie" });
  const content = { v: 1, page: { id: page.toUpperCase(), book: "", name: "Zelle", node: book.toUpperCase(), paper: "Endlos", grid: "Punkte", star: true, items: [line(one, 100), line(two, 200)] } };
  const push = (id, kind, base, x) => p.call("push", { book, born, entries: [{ id, kind, base, files: [], body: JSON.stringify(x) }] });
  await push(book, "node", 0, { v: 1, node: { id: book, title: "Biologie", kind: "book" } });
  const { rev } = (await push(page, "page", 0, content)).results[0];
  await push(order, "order", 0, { v: 1, order: [book, page].map((x) => x.toUpperCase()) });
  await p.call("webOn", { book, on: true });
  const picture = async (more) => {
    const hash = await p.js(`(async()=>{const data=new TextEncoder().encode(${JSON.stringify(pdf)});const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',data))].map(b=>b.toString(16).padStart(2,'0')).join('');await fetch('/blob?hash='+hash+'&offset=0&size='+data.length,{method:'POST',headers:{'X-Notizwerk':'1'},body:data});return hash})()`);
    await p.call("putViews", { book, pages: [{ id: page, source: "2", title: "Zelle", node: book, text: "", hash, ...more }] });
  };
  const load = async (id = page) => {
    const e = await p.call("webPage", { book, id });
    return { ...e, page: JSON.parse(e.body).page };
  };
  const ready = () => p.until("document.querySelector('.sheets')?.dataset.ready && !document.querySelector('.sheets p')");
  const saved = () => p.until("document.querySelector('#saved').textContent==='Gesichert'");
  // Colour of the sheet at a place in points.
  const colour = async (x, y) => p.js(`(()=>{const c=document.querySelector('.sheet canvas'),k=c.width/595;return [...c.getContext('2d').getImageData(${x}*k,${y}*k,1,1).data].slice(0,3).join()})()`);
  const becomes = (x, y, c) => p.until(`(()=>{const c=document.querySelector('.sheet canvas'),k=c.width/595;return [...c.getContext('2d').getImageData(${x}*k,${y}*k,1,1).data].slice(0,3).join()===${JSON.stringify(c)}})()`);
  const red = "255,0,0", white = "255,255,255", w = 595;

  // Picture of an older app: only to look at.
  await picture({});
  await p.open("heft#mein/" + book);
  await ready();
  assert.match(await p.js("document.querySelector('#saved').textContent"), /0\.23/);
  assert.ok(await p.js("[...document.querySelectorAll('.pens button')].every(b=>b.hidden)"));
  await picture({ rev, sheets: JSON.stringify([{ box: [0, 0, 595, 842], items: [one, two] }]) });
  await p.js("location.reload()");
  await p.until("document.querySelector('.pens button:not([hidden])')");
  await ready();
  assert.equal(await colour(250, 100), red);
  assert.ok(await p.js("(c=>c.height/c.width>1.9)(document.querySelector('.sheet canvas'))"), "Platz unter dem Inhalt");

  // The button at the bottom right leads back to the standard view.
  const wide = await p.js("document.querySelector('.sheet').clientWidth");
  await p.press("+ Größer", ".tools");
  await p.until(`document.querySelector('.sheet').clientWidth>${wide}`);
  await p.js("document.querySelector('#view .center').click()");
  await p.until("document.querySelector('.sheet').clientWidth===document.querySelector('.sheets').clientWidth");

  // Without a tool nothing is written.
  await p.drag([0.2, 0.5], [0.6, 0.5]);
  await p.press("Stift", ".pens");
  await p.drag([0.2, 0.5], [0.4, 0.5], [0.6, 0.5]);
  await saved();
  let now = await load();
  assert.equal(now.page.items.length, 3);
  assert.deepEqual(now.page.items.slice(0, 2), content.page.items, "Unbekanntes bleibt erhalten");
  assert.equal(now.page.star, true);
  const drawn = now.page.items[2];
  assert.ok(Math.abs(drawn.box[0][0] - 0.2 * w) < 3 && Math.abs(drawn.box[0][1] - 0.5 * w) < 3 && drawn.kind === "Stift");

  // The marker lies over the picture. Then one old line goes, the other one stays as it was.
  await p.press("Textmarker", ".pens");
  await p.drag([0.3, 200 / w], [0.5, 200 / w]);
  await p.press("Radierer", ".pens");
  await p.drag([0.4, 90 / w], [0.4, 110 / w]);
  await becomes(250, 100, white);
  assert.equal(await colour(120, 200), red);
  await saved();
  now = await load();
  assert.deepEqual(now.page.items.map((x) => x.id === two || x.kind), [true, "Stift", "Textmarker"]);
  await p.press("Rückgängig", ".pens");
  await becomes(250, 100, red);
  await p.press("Wiederholen", ".pens");
  await becomes(250, 100, white);
  await saved();

  // Text where it stands, and changed again.
  await p.press("Text", ".pens");
  await p.drag([0.2, 0.7], [0.2, 0.7]);
  await p.until("document.activeElement.matches('.sheet textarea')");
  await p.js("(()=>{const f=document.activeElement;f.value='Zellkern\\nMembran';f.oninput();f.blur()})()");
  await saved();
  assert.equal((await load()).page.items.at(-1).value, "Zellkern\nMembran");
  await p.drag([0.21, 0.705], [0.21, 0.705]);
  await p.until("document.activeElement.value?.startsWith('Zellkern')");
  await p.shot("schreiben");
  await p.js("(()=>{const f=document.activeElement;f.value='Kern';f.blur()})()");
  await saved();
  now = await load();
  assert.deepEqual([now.page.items.length, now.page.items.at(-1).value], [4, "Kern"]);

  // The iPad was faster: both changes stay.
  const pad = JSON.parse(now.body);
  pad.page.items = [...pad.page.items.slice(0, 3), line(crypto.randomUUID().toUpperCase(), 500)];
  await push(page, "page", now.rev, pad);
  await p.press("Stift", ".pens");
  await p.drag([0.2, 0.95], [0.6, 0.95]);
  await saved();
  now = await load();
  assert.equal(now.page.items.length, 5, "Text dort gelöscht, Linie dort neu, Strich hier neu");
  await becomes(250, 500, red);

  // Without a connection nothing is lost, the page stays open.
  await p.js("window.echt=fetch;window.fetch=()=>Promise.reject(Error('Keine Verbindung'))");
  await p.drag([0.2, 1.1], [0.6, 1.1]);
  await p.until("document.querySelector('#saved').textContent==='Nicht gesichert'");
  await p.js("window.fetch=window.echt;document.querySelector('.tree button').click()");
  await p.until("document.querySelector('.sheets').dataset.ready");
  assert.equal((await load()).page.items.length, 6);

  // A new page, named in the list.
  await p.press("+ Neue Seite", "aside");
  await p.js("(()=>{const i=document.querySelector('aside form input');i.value='Mitose';i.form.requestSubmit()})()");
  await p.see("Mitose", "#view h1");
  await ready();
  // The pen stays in the hand from page to page.
  await p.until("document.querySelector('.pens .active')?.dataset.tool==='pen'");
  await p.drag([0.2, 0.3], [0.6, 0.4]);
  await saved();
  const list = await p.call("webBook", { book });
  assert.deepEqual(list.pages.map((x) => x.title), ["Zelle", "Mitose"]);
  assert.equal(list.order.at(-1), list.pages[1].id);
  assert.equal((await load(list.pages[1].id)).page.items.length, 3);
  // Its title is written on the sheet and names the page.
  await p.press("Text", ".pens");
  await p.drag([60 / 758, 38 / 758], [60 / 758, 38 / 758]);
  await p.until("document.activeElement.value==='Mitose'");
  await p.js("(()=>{const f=document.activeElement;f.value='Meiose';f.blur()})()");
  await saved();
  assert.equal((await load(list.pages[1].id)).page.name, "Meiose");
  await p.shot("neue-seite");
  assert.deepEqual(errors, []);
});
