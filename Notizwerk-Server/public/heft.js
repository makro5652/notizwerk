// Shows one private notebook. Address: /heft#LINK with a password, /heft#mein/ID after signing in.
// Signed in, the own notebooks can also be written on. The picture of the app stays below.
// /code#CODE shows a part of a course to everybody who knows its code.
import { changes, drawable, hit, merge, page as blank, paint, pictured, ruled, sizes, stroke, strokes, text, visible, without, worded } from "/seite.js";
const $ = (s) => document.querySelector(s),
  main = $("main");
const el = (tag, props = {}, ...children) => {
  const e = Object.assign(document.createElement(tag), props);
  e.append(...children);
  return e;
};
const msg = (t) => ($("#notice").textContent = t || "");
const root = document.documentElement.dataset;
root.design = "modern";
root.theme = "light";
try {
  const kind = localStorage.getItem("nwDesign");
  if (["classic", "revu"].includes(kind)) root.design = kind;
  root.theme = kind === "revu" ? "dark" : localStorage.getItem("nwTheme") || "light";
} catch {}

const coded = location.pathname === "/code";
let link, mine, book, sorted, cur, doc, code, end, zoom = 1, turn = 0;
const headers = { "X-Notizwerk": "1" };
async function api(op, data) {
  const r = await fetch("/api", {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/json" },
    body: JSON.stringify({ op, api: 2, ...data }),
  });
  const v = await r.json();
  if (!r.ok) throw Object.assign(Error(v.error), { status: r.status });
  return v;
}
function ask() {
  document.title = "Notizwerk";
  book = null;
  $("nav").replaceChildren();
  const input = el("input", {
    type: coded ? "text" : "password", name: "password", required: true, minLength: 8, maxLength: 256, autocomplete: "off",
    ...(coded ? { autocapitalize: "characters", spellcheck: false } : {}),
  });
  input.setAttribute("aria-label", coded ? "Code" : "Passwort des Notizbuchs");
  const form = el("form", {}, input, el("button", { type: "submit", textContent: "Öffnen" }));
  form.onsubmit = async (e) => {
    e.preventDefault();
    msg();
    const button = form.querySelector("button");
    button.disabled = true;
    try {
      if (coded) await enter(input.value);
      else show(await api("guestLogin", { link, password: input.value }));
    } catch (e) {
      msg(e.message);
      input.select();
    } finally {
      button.disabled = false;
    }
  };
  main.replaceChildren(
    el("article", { className: "login" }, el("h1", { textContent: coded ? "Mit Code ansehen" : "Notizbuch öffnen" }),
      el("p", { textContent: coded ? "Gib den Code ein, den du bekommen hast. Ein Konto brauchst du nicht." : "Gib das Passwort ein, das du zu dieser Adresse bekommen hast." }), form),
  );
  input.focus();
}
async function enter(value) {
  const data = await api("openCode", { code: value });
  code = value;
  history.replaceState(null, "", "#" + encodeURIComponent(value.replace(/[\s-]/g, "").toUpperCase()));
  show(data);
  // The page closes by itself when the code runs out or is ended.
  clearInterval(end);
  end = setInterval(() => api("openCode", { code }).catch((e) => e.status === 401 && start()), 20000);
}
async function start() {
  if (!(await keep())) return;
  ed = null;
  msg();
  clearInterval(end);
  if (coded) {
    let value = "";
    try {
      value = decodeURIComponent(location.hash.slice(1));
    } catch {}
    if (!value) return ask();
    try {
      return await enter(value);
    } catch (e) {
      ask();
      return msg(e.message);
    }
  }
  const hash = location.hash.slice(1);
  mine = hash.startsWith("mein/") ? hash.slice(5) : null;
  link = mine ? null : hash;
  try {
    if (mine) show(await api("webBook", { book: mine }));
    else show(await api("guestBook", { link }));
  } catch (e) {
    if (!mine && e.status === 401) return ask();
    if (mine && e.status === 401) return location.assign("/");
    main.replaceChildren();
    msg(e.message);
  }
}
function show(data, first) {
  book = data;
  document.title = book.title + " · Notizwerk";
  const rank = new Map(book.order.map((id, i) => [id, i]));
  const by = (a, b) => (rank.get(a.id) ?? 1e9) - (rank.get(b.id) ?? 1e9);
  book.nodes.sort(by);
  book.pages.sort(by);
  const ids = new Set(book.nodes.map((n) => n.id));
  sorted = [];
  const list = el("div", { className: "tree" });
  // Damaged data could contain a ring, every node is visited once.
  const seen = new Set();
  (function branch(id, into) {
    if (seen.has(id)) return;
    seen.add(id);
    for (const p of book.pages.filter((p) => (ids.has(p.node) ? p.node : book.book) === id)) {
      sorted.push(p);
      const b = el("button", { type: "button", textContent: p.title || "Ohne Titel", onclick: () => go(p) });
      b.dataset.page = p.id;
      into.append(b);
    }
    for (const n of book.nodes.filter((n) => n.id !== book.book && (ids.has(n.parent) ? n.parent : book.book) === id)) {
      const box = el("details", { open: true }, el("summary", { textContent: n.title || "Ohne Titel" }));
      into.append(box);
      branch(n.id, box);
    }
  })(book.book, list);
  const search = el("input", { type: "search", placeholder: "Im Heft suchen" });
  search.setAttribute("aria-label", "Im Heft suchen");
  search.oninput = () => {
    const q = search.value.trim().toLocaleLowerCase();
    const hit = new Set(sorted.filter((p) => (p.title + "\n" + p.text).toLocaleLowerCase().includes(q)).map((p) => p.id));
    for (const b of list.querySelectorAll("button")) b.hidden = !hit.has(b.dataset.page);
    for (const d of [...list.querySelectorAll("details")].reverse()) d.hidden = !!q && !d.querySelector("button:not([hidden])");
  };
  const tool = (label, text, onclick) => {
    const b = el("button", { type: "button", textContent: text, onclick, title: label });
    b.setAttribute("aria-label", label);
    return b;
  };
  const bar = el("div", { className: "tools" },
    tool("Vorige Seite", "‹ Vorige", () => step(-1)), tool("Nächste Seite", "Nächste ›", () => step(1)),
    tool("Kleiner", "− Kleiner", () => size(1 / 1.25)), tool("Größer", "+ Größer", () => size(1.25)),
    ...(coded ? [] : [tool("Seite als PDF speichern", "PDF speichern", save)]));
  const centered = tool("Ansicht zentrieren", "⌖ Zentrieren", center);
  centered.className = "center";
  const small = matchMedia("(max-width: 800px)").matches;
  main.replaceChildren(
    el("div", { className: "grid" },
      el("aside", { hidden: !mine && sorted.length === 1 && !book.nodes.length }, el("details", { className: "sidebar", open: !small }, el("summary", { textContent: "Inhalt" })), el("div", {}, search, list, ...(mine ? [adder()] : []))),
      el("section", { id: "view" }, el("p", { className: "eyebrow", textContent: book.title + (coded ? until(book.left) : "") }), el("h1"), bar, ...(mine ? [penBar(tool)] : []), el("div", { className: "sheets" }), centered)),
  );
  $("nav").replaceChildren(...(mine ? [el("a", { href: "/", textContent: "Zur Übersicht" })] : []));
  if (sorted.length) go(sorted.find((p) => p.id === first) ?? sorted[0], false);
  else $("#view h1").textContent = "Noch keine Seiten. Sie erscheinen, sobald die App sie übertragen hat.";
}
const until = (left) =>
  " · sichtbar bis " + new Date(Date.now() + left * 1000).toLocaleString("de-DE", { dateStyle: "short", timeStyle: "short" });
// Pages of a course are pictures with an optional task above them.
async function pictures(page, own) {
  const { pages, links } = await api("codePage", { code, id: page.id });
  if (own !== turn) return;
  $(".sheets").replaceChildren(
    ...pages.flatMap((p, i) => {
      const sheet = el("div", { className: "sheet" });
      sheet.style.aspectRatio = p.landscape ? "1.4143" : "0.707";
      if (p.image) sheet.append(el("img", { src: p.image, alt: `${page.title}, Blatt ${i + 1} von ${pages.length}` }));
      for (const l of links.filter((l) => l.page === i)) {
        const target = sorted.find((x) => x.id === l.target);
        const a = el("a", { href: "#", title: target.title, onclick: (e) => (e.preventDefault(), go(target)) });
        a.setAttribute("aria-label", target.title);
        Object.assign(a.style, { left: l.x * 100 + "%", top: l.y * 100 + "%", width: l.w * 100 + "%", height: l.h * 100 + "%" });
        sheet.append(a);
      }
      return [...(p.body ? [el("p", { className: "body", textContent: p.body })] : []), ...(p.image || !p.body ? [sheet] : [])];
    }),
  );
  widen();
  $(".sheets").dataset.ready = page.id;
}
function widen() {
  const box = $(".sheets");
  for (const s of box.querySelectorAll(".sheet")) s.style.width = Math.min(box.clientWidth, 1000) * zoom + "px";
}
const step = (by) => {
  const next = sorted[sorted.indexOf(cur) + by];
  if (next) go(next);
};
let file;
async function go(page, close = true) {
  const own = ++turn;
  // Nothing that is not saved yet gets lost by leaving the page.
  if (!(await keep()) || own !== turn) return;
  cur = page;
  ed = null;
  file = null;
  sheets = [];
  msg();
  $("#view h1").textContent = page.title || "Ohne Titel";
  for (const b of document.querySelectorAll(".tree button")) {
    b.classList.toggle("active", b.dataset.page === page.id);
    b.toggleAttribute("aria-current", b.dataset.page === page.id);
  }
  if (close && matchMedia("(max-width: 800px)").matches) $(".sidebar").open = false;
  const box = $(".sheets");
  box.replaceChildren(el("p", { textContent: "Lade Seite …" }));
  try {
    if (coded) return await pictures(page, own);
    const data = mine ? await api("webPage", { book: mine, id: page.id }) : null;
    if (own !== turn) return;
    if (data) ed = opened(page, data);
    showTools();
    if (data && !data.picture) {
      doc?.destroy();
      doc = null;
      if (ed.locked) return box.replaceChildren(el("p", { textContent: ed.locked }));
      return await draw();
    }
    const q = new URLSearchParams({ page: page.id, ...(mine ? { book: mine } : { link }) });
    const [pdf, r] = await Promise.all([import("/pdf.mjs"), fetch("/view?" + q, { headers })]);
    if (!r.ok) {
      if (r.status === 401) return own === turn && start();
      throw Error((await r.json()).error);
    }
    const picture = await r.blob();
    pdf.GlobalWorkerOptions.workerSrc = "/pdf.worker.mjs";
    const next = await pdf.getDocument({ data: await picture.arrayBuffer(), isEvalSupported: false }).promise;
    if (own !== turn) return next.destroy();
    doc?.destroy();
    doc = next;
    file = picture;
    await draw();
  } catch (e) {
    if (own !== turn) return;
    if (coded && e.status === 401) return start();
    box.replaceChildren();
    msg(e.message);
  }
}
async function size(by) {
  zoom = Math.min(4, Math.max(0.5, zoom * by));
  if (coded) widen();
  else if (doc || ed) await draw();
}
async function center() {
  await size(1 / zoom);
  $(".sheets").scrollLeft = 0;
  $("#view").scrollIntoView();
}
let drawing = 0, sheets = [];
async function draw() {
  finishText();
  const own = ++drawing, now = doc, page = cur, e = ed && !ed.locked ? ed : null;
  const box = $(".sheets");
  const { fresh } = e ? changes(e.seen, e.body.page) : { fresh: [] };
  const list = [];
  for (let i = 0; i < (now?.numPages ?? 1); i++) {
    const p = now && (await now.getPage(i + 1));
    if (own !== drawing) return;
    const { width: w, height: h } = p ? p.getViewport({ scale: 1 }) : {};
    // The part of the page that this sheet shows. On an endless page there is always room below.
    let area = [0, 0, w, h], tall = h;
    if (e) {
      const [x, y, bw, bh] = p ? (e.sheets[i]?.box ?? [0, 0, w, h]) : [0, 0, ...sizes[e.body.page.paper]];
      const z = p ? Math.min(w / bw, h / bh) : 1;
      const [aw, ah] = p ? [w / z, h / z] : [bw, bh];
      area = [x + bw / 2 - aw / 2, y + bh / 2 - ah / 2, aw, ah];
      tall = ah;
      if (endless(e)) {
        const right = Math.max(area[0] + aw, ...fresh.map((t) => t.box[0][0] + t.box[1][0] + 18));
        const low = Math.max(area[1] + ah, ...fresh.map((t) => t.box[0][1] + t.box[1][1]));
        area[2] = right - area[0];
        area[3] = low + 420 - area[1];
      }
    }
    const wide = Math.min(box.clientWidth, 1000) * zoom, high = (wide * area[3]) / area[2];
    // Large sheets stay below the limits of mobile browsers.
    const sharp = Math.min(devicePixelRatio || 1, Math.sqrt(16e6 / (wide * high)));
    // The text inside a canvas is read by screen readers.
    const canvas = el("canvas", { width: wide * sharp, height: high * sharp, textContent: i === 0 ? page.text : "" });
    canvas.setAttribute("role", "img");
    canvas.setAttribute("aria-label", `${page.title}, Blatt ${i + 1} von ${now?.numPages ?? 1}`);
    const sheet = el("div", { className: "sheet" }, canvas);
    sheet.style.width = wide + "px";
    sheet.style.aspectRatio = wide + "/" + high;
    const s = { sheet, canvas, area, p, scale: (wide * sharp) / area[2], css: wide / area[2], ids: e?.sheets[i]?.items ?? [] };
    // Size of the picture on the canvas, it always starts at the top left.
    if (p) s.zoom = e ? (s.scale * tall) / h : s.scale;
    if (p) {
      const links = el("div", { className: "links" });
      links.style.width = (100 * w * s.zoom) / canvas.width + "%";
      links.style.height = (100 * h * s.zoom) / canvas.height + "%";
      const view = p.getViewport({ scale: 1 });
      for (const a of await p.getAnnotations()) {
        if (a.subtype !== "Link" || !/^https?:/.test(a.url ?? "")) continue;
        const [x1, y1, x2, y2] = view.convertToViewportRectangle(a.rect);
        const go = el("a", { href: a.url, target: "_blank", rel: "noopener noreferrer", title: a.url });
        go.setAttribute("aria-label", a.url);
        const pc = (v, of) => (100 * v) / of + "%";
        Object.assign(go.style, {
          left: pc(Math.min(x1, x2), w), top: pc(Math.min(y1, y2), h),
          width: pc(Math.abs(x2 - x1), w), height: pc(Math.abs(y2 - y1), h),
        });
        links.append(go);
      }
      sheet.append(links);
    }
    if (e) writable(s);
    list.push(s);
  }
  if (own !== drawing) return;
  sheets = list;
  box.replaceChildren(...sheets.map((s) => s.sheet));
  for (const s of list) {
    await under(s);
    if (own !== drawing) return;
    over(s);
  }
  box.dataset.ready = page.id;
}
// Paper and picture. Objects that were erased or changed here are left out of the picture.
async function under(s) {
  const { hidden } = ed && !ed.locked ? changes(ed.seen, ed.body.page) : { hidden: new Set() };
  const key = s.ids.filter((id) => hidden.has(id)).join();
  if (s.key === key) return;
  s.key = key;
  const own = (s.turn = (s.turn ?? 0) + 1);
  const make = (w, h) => el("canvas", { width: w, height: h });
  const back = make(s.canvas.width, s.canvas.height), c = back.getContext("2d");
  if (ed && !ed.locked) {
    c.setTransform(s.scale, 0, 0, s.scale, -s.area[0] * s.scale, -s.area[1] * s.scale);
    ruled(c, ed.body.page.grid, s.area, ed.body.page.tint);
    c.resetTransform();
  }
  if (s.p) {
    const { OPS } = await import("/pdf.mjs");
    const viewport = s.p.getViewport({ scale: s.zoom });
    const canvas = make(viewport.width, viewport.height);
    const task = s.p.render({
      canvas, canvasContext: canvas.getContext("2d"), viewport,
      operationsFilter: key ? without(OPS, () => task._internalRenderTask.operatorList, s.ids, hidden) : null,
    });
    await task.promise;
    c.drawImage(canvas, 0, 0);
  }
  if (own === s.turn) s.back = back;
}
function over(s) {
  if (!s.back) return;
  const c = s.canvas.getContext("2d");
  c.resetTransform();
  c.clearRect(0, 0, s.canvas.width, s.canvas.height);
  c.drawImage(s.back, 0, 0);
  if (!ed || ed.locked) return;
  c.setTransform(s.scale, 0, 0, s.scale, -s.area[0] * s.scale, -s.area[1] * s.scale);
  for (const t of changes(ed.seen, ed.body.page).fresh) if (t.id !== writing?.item.id && drawable(t)) paint(c, t);
  if (s.line) paint(c, stroke(kinds[tool] ?? "Stift", s.line, ink()));
}

// Writing on the own pages.
let ed, tool = null, writing, penSeen = false, timer;
const kinds = { pen: "Stift", marker: "Textmarker" };
const pens = { pen: { color: "000000", width: 2.5 }, marker: { color: "FFD400", width: 14 }, text: { color: "000000", width: 14 } };
const ink = () => pens[tool] ?? pens.pen;
const endless = (e) => e.body.page.paper === "Endlos" && !e.body.page.items.some((t) => t.kind === "Druckrahmen" && !t.hidden);
function opened(page, data) {
  const body = JSON.parse(data.body), before = data.shown && JSON.parse(data.shown.body).page;
  const e = { page, body, rev: data.rev, files: data.files, undo: [], redo: [], sheets: data.shown ? JSON.parse(data.shown.sheets) : [] };
  const app = "Zum Beschreiben Notizwerk auf Mac oder iPad auf 0.23 aktualisieren und dort einmal abgleichen.";
  const wait = "Notizwerk bereitet diese Seite noch auf. Öffne die App auf Mac oder iPad und warte kurz, dann kannst du hier schreiben.";
  if (body.v !== 1 || !Array.isArray(body.page?.items) || !sizes[body.page.paper]) return { ...e, locked: "Diese Seite lässt sich nur in der App beschreiben." };
  if (body.page.assignment || body.page.course) return { ...e, locked: "Aufgaben lassen sich hier nur ansehen." };
  if (body.page.off?.includes("Notizen")) return { ...e, locked: "Die Ebene „Notizen“ ist ausgeblendet. Zum Schreiben in der App einblenden." };
  if (data.picture && !data.shown) return { ...e, locked: app };
  e.base = body.page.items;
  e.name = body.page.name;
  e.seen = pictured(before, body.page);
  // Something the browser cannot draw came after the picture.
  if (!changes(e.seen, body.page).fresh.every(drawable)) e.locked = wait;
  return e;
}
const status = (t) => $("#saved") && ($("#saved").textContent = t);
function showTools() {
  const bar = $(".pens");
  if (!bar) return;
  if (!ed || ed.locked) tool = null;
  for (const x of bar.querySelectorAll("button, label")) x.hidden = !ed || !!ed.locked;
  for (const b of bar.querySelectorAll("[data-tool]")) {
    b.classList.toggle("active", b.dataset.tool === tool);
    b.setAttribute("aria-pressed", b.dataset.tool === tool);
  }
  for (const l of bar.querySelectorAll("label")) l.hidden ||= !pens[tool];
  bar.querySelector("[type=color]").value = "#" + ink().color.toLowerCase();
  bar.querySelector("[type=range]").value = ink().width;
  $(".sheets").dataset.tool = tool ?? "";
  $(".sheets").classList.toggle("pencil", penSeen);
  status(ed?.locked ?? "");
}
function penBar(button) {
  const pick = (name, label) => {
    const b = button(label, label, () => {
      finishText();
      tool = tool === name ? null : name;
      showTools();
    });
    b.dataset.tool = name;
    return b;
  };
  const color = el("input", { type: "color", oninput: () => (ink().color = color.value.slice(1).toUpperCase()) });
  const width = el("input", { type: "range", min: 1, max: 40, step: 0.5, oninput: () => (ink().width = +width.value) });
  color.setAttribute("aria-label", "Farbe");
  width.setAttribute("aria-label", "Größe");
  const saved = el("span", { id: "saved" });
  saved.setAttribute("role", "status");
  return el("div", { className: "tools pens" }, pick("pen", "Stift"), pick("marker", "Textmarker"), pick("text", "Text"), pick("erase", "Radierer"),
    el("label", {}, color), el("label", {}, width),
    button("Rückgängig", "Rückgängig", () => back("undo", "redo")), button("Wiederholen", "Wiederholen", () => back("redo", "undo")), saved);
}
function put(items) {
  ed.undo.push(ed.body.page.items);
  ed.redo = [];
  ed.body.page.items = items;
  changed();
}
function back(from, to) {
  finishText();
  if (!ed?.[from]?.length) return;
  ed[to].push(ed.body.page.items);
  ed.body.page.items = ed[from].pop();
  changed();
}
function changed() {
  ed.dirty = true;
  status("Geändert");
  clearTimeout(timer);
  timer = setTimeout(keep, 1200);
  refresh();
}
function refresh() {
  const last = sheets.at(-1);
  if (!last) return;
  if (endless(ed) && changes(ed.seen, ed.body.page).fresh.some((t) => t.box[0][1] + t.box[1][1] > last.area[1] + last.area[3] - 150)) return void draw();
  for (const s of sheets) {
    over(s);
    under(s).then(() => sheets.includes(s) && over(s));
  }
}
// Saves what is open. True if nothing is left to save.
async function keep() {
  finishText();
  const e = ed;
  if (!e?.dirty) return true;
  return (e.saving ??= send(e).finally(() => (e.saving = null)));
}
async function send(e) {
  clearTimeout(timer);
  const say = (t) => ed === e && status(t);
  say("Sichere …");
  try {
    for (let n = 0; e.dirty && n < 8; n++) {
      const { items, name } = e.body.page;
      const entry = { id: e.page.id, kind: "page", base: e.rev, body: JSON.stringify(e.body), files: e.files };
      const { results: [r] } = await api("push", { book: mine, born: book.born, entries: [entry] });
      if (!r.conflict) {
        Object.assign(e, { rev: r.rev, base: items, name, dirty: e.body.page.items !== items });
        continue;
      }
      // Somebody wrote on it in the meantime, for example the iPad. Both changes stay.
      const data = await api("webPage", { book: mine, id: e.page.id }), body = JSON.parse(data.body);
      if (body.v !== 1) throw Error("Die Seite wurde mit einer neueren App geändert. Bitte neu laden.");
      const theirs = body.page.items, own = e.body.page;
      if (own.name !== e.name) body.page.name = own.name;
      else e.name = body.page.name;
      body.page.items = merge(e.base, own.items, theirs);
      Object.assign(e, { body, base: theirs, rev: data.rev, files: data.files, undo: [], redo: [] });
      const old = [...e.seen.values()];
      e.seen = pictured({ items: old.map((t) => ({ ...t, hidden: false })) }, body.page);
      e.foreign = !changes(e.seen, body.page).fresh.every(drawable);
      if (ed === e) refresh();
    }
    if (e.dirty) throw Error("Die Seite wird gerade woanders geändert.");
    say("Gesichert");
    msg();
    // The other change contains something only the app can draw.
    if (e.foreign && ed === e) setTimeout(() => ed === e && !e.dirty && go(e.page, false));
    return true;
  } catch (x) {
    say("Nicht gesichert");
    msg(x.status === 401 ? "Bitte in einem neuen Tab wieder anmelden. Diese Seite geöffnet lassen, sie wird dann gesichert." : x.message);
    clearTimeout(timer);
    timer = setTimeout(keep, 8000);
    return false;
  }
}
function writable(s) {
  const at = (e) => {
    const r = s.canvas.getBoundingClientRect();
    return [s.area[0] + ((e.clientX - r.left) / r.width) * s.area[2], s.area[1] + ((e.clientY - r.top) / r.height) * s.area[3]];
  };
  let id = null, start;
  const erase = (p) => {
    const { page } = ed.body, left = page.items.filter((t) => !(strokes.includes(t.kind) && !t.locked && visible(page, t) && hit(t, p, 5 / s.css)));
    if (left.length === page.items.length) return;
    page.items = left;
    refresh();
  };
  s.canvas.addEventListener("touchstart", (e) => {
    // The pencil writes, even where fingers move the sheet.
    if (tool && [...e.changedTouches].some((t) => t.touchType === "stylus")) e.preventDefault();
  }, { passive: false });
  s.canvas.onpointerdown = (e) => {
    if (e.pointerType === "pen" && !penSeen) {
      penSeen = true;
      showTools();
    }
    if (!tool || id !== null || e.button !== 0 || (penSeen && e.pointerType === "touch")) return;
    e.preventDefault();
    if (tool === "text") return write(s, at(e));
    id = e.pointerId;
    s.canvas.setPointerCapture(id);
    start = ed.body.page.items;
    if (tool === "erase") erase(at(e));
    else {
      s.line = [at(e)];
      over(s);
    }
  };
  s.canvas.onpointermove = (e) => {
    if (e.pointerId !== id) return;
    const points = (e.getCoalescedEvents?.() ?? []).concat(e).map(at);
    if (tool === "erase") return points.forEach(erase);
    for (const p of points) if (Math.hypot(p[0] - s.line.at(-1)[0], p[1] - s.line.at(-1)[1]) > 0.4) s.line.push(p);
    s.frame ??= requestAnimationFrame(() => {
      s.frame = null;
      over(s);
    });
  };
  const end = (e) => {
    if (e.pointerId !== id) return;
    id = null;
    if (tool === "erase" || !s.line) {
      const now = ed.body.page.items;
      if (now === start) return;
      ed.body.page.items = start;
      return put(now);
    }
    const line = s.line;
    s.line = null;
    put([...ed.body.page.items, stroke(kinds[tool], line.length > 1 ? line : [line[0], line[0]], { ...ink() })]);
  };
  s.canvas.onpointerup = s.canvas.onpointercancel = end;
}
// Text is typed right where it stands on the sheet.
function write(s, point) {
  finishText();
  const { page } = ed.body;
  const old = page.items.findLast((t) => t.kind === "Text" && visible(page, t) && hit(t, point, 3));
  if (old && (!drawable(old) || old.locked)) return msg("Diesen Text kannst du nur in der App ändern.");
  msg();
  const item = old ?? text([point[0], point[1] - ink().width * 0.6], { ...ink() });
  const field = el("textarea", { value: item.value, spellcheck: true });
  field.setAttribute("aria-label", "Text auf der Seite");
  const px = item.ink.width * s.css;
  Object.assign(field.style, {
    left: (item.box[0][0] - s.area[0]) * s.css + "px", top: (item.box[0][1] - s.area[1]) * s.css + "px",
    font: `${item.italic ? "italic " : ""}${item.bold ? "bold " : ""}${px}px/1.2 system-ui, sans-serif`, color: "#" + item.ink.color,
  });
  const grow = () => {
    const [w, h] = worded(item, field.value).box[1];
    field.style.width = Math.max(120, w * s.css + px) + "px";
    field.style.height = h * s.css + 4 + "px";
  };
  field.oninput = grow;
  field.onblur = finishText;
  field.onkeydown = (e) => {
    e.stopPropagation();
    if (e.key === "Escape") finishText();
  };
  writing = { item, old, field };
  s.sheet.append(field);
  grow();
  over(s);
  field.focus();
}
function finishText() {
  if (!writing) return;
  const { item, old, field } = writing;
  writing = null;
  const value = field.value.trimEnd();
  field.onblur = null;
  field.remove();
  const { page } = ed.body;
  if (value === item.value || (!old && !value)) return refresh();
  const next = worded(item, value);
  // The heading names the page and never disappears.
  const name = value.split("\n")[0].trim().slice(0, 150);
  if (item.role === "title" && name) {
    page.name = cur.title = name;
    $("#view h1").textContent = name;
    const b = $(`.tree [data-page="${cur.id}"]`);
    if (b) b.textContent = name;
  }
  const at = page.items.findIndex((t) => t.id === item.id);
  if (at < 0) put([...page.items, next]);
  else put(value || item.role ? page.items.with(at, next) : page.items.toSpliced(at, 1));
}
// A new page behind the open one, named in the list itself.
function adder() {
  const b = el("button", { type: "button", textContent: "+ Neue Seite" });
  b.onclick = () => {
    const name = el("input", { maxLength: 150, placeholder: "Titel, sonst Datum" });
    name.setAttribute("aria-label", "Titel der neuen Seite");
    const form = el("form", {}, name);
    form.onsubmit = async (e) => {
      e.preventDefault();
      if (name.readOnly) return;
      name.readOnly = true;
      try {
        await addPage(name.value.trim());
      } catch (x) {
        name.readOnly = false;
        msg(x.message);
      }
    };
    name.onkeydown = (e) => {
      e.stopPropagation();
      if (e.key === "Escape") form.replaceWith(b);
    };
    name.onblur = () => !name.value && form.replaceWith(b);
    b.replaceWith(form);
    name.focus();
  };
  return b;
}
async function addPage(title) {
  if (!(await keep())) return;
  const id = crypto.randomUUID(), like = ed?.body.page;
  const node = book.nodes.some((n) => n.id === cur?.node) ? cur.node : book.book;
  const body = blank(id, node, title, sizes[like?.paper] ? like.paper : "Endlos", like?.grid ?? "Punkte");
  const entries = [{ id, kind: "page", base: 0, body: JSON.stringify(body), files: [] }];
  const fresh = await api("webBook", { book: mine });
  if (fresh.sorting) {
    const order = [...fresh.order], at = order.indexOf(cur?.id);
    order.splice(at < 0 ? order.length : at + 1, 0, id);
    entries.push({ id: fresh.sorting.id, kind: "order", base: fresh.sorting.rev, body: JSON.stringify({ v: 1, order: order.map((x) => x.toUpperCase()) }), files: [] });
  }
  await api("push", { book: mine, born: fresh.born, entries });
  show(await api("webBook", { book: mine }), id);
}
addEventListener("beforeunload", (e) => {
  finishText();
  if (ed?.dirty) e.preventDefault();
});
document.addEventListener("visibilitychange", async () => {
  if (document.hidden) return void keep();
  const e = ed;
  if (!e || e.dirty || writing) return;
  // Changed on another device while this window was in the background.
  const data = await api("webPage", { book: mine, id: e.page.id }).catch(() => null);
  if (data && (data.rev !== e.rev || e.locked) && ed === e && !e.dirty && !writing) go(e.page, false);
});
function save() {
  if (!file) return;
  const a = el("a", { href: URL.createObjectURL(file), download: (cur.title || "Seite").replace(/[\/\\:]/g, "-") + ".pdf" });
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}
document.addEventListener("keydown", (e) => {
  if (ed && !e.target.matches("input, textarea") && (e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "z") {
    e.preventDefault();
    return e.shiftKey ? back("redo", "undo") : back("undo", "redo");
  }
  if (!book || e.target.matches("input, textarea") || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === "ArrowLeft") step(-1);
  if (e.key === "ArrowRight") step(1);
});
onhashchange = start;
start();
