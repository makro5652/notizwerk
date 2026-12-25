// Shows one private notebook. Address: /heft#LINK with a password, /heft#mein/ID after signing in.
// /code#CODE shows a part of a course to everybody who knows its code.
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
function show(data) {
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
  const small = matchMedia("(max-width: 800px)").matches;
  main.replaceChildren(
    el("div", { className: "grid" },
      el("aside", { hidden: sorted.length === 1 && !book.nodes.length }, el("details", { className: "sidebar", open: !small }, el("summary", { textContent: "Inhalt" })), el("div", {}, search, list)),
      el("section", { id: "view" }, el("p", { className: "eyebrow", textContent: book.title + (coded ? until(book.left) : "") }), el("h1"), bar, el("div", { className: "sheets" }))),
  );
  $("nav").replaceChildren(...(mine ? [el("a", { href: "/", textContent: "Zur Übersicht" })] : []));
  if (sorted.length) go(sorted[0], false);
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
  cur = page;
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
    const q = new URLSearchParams({ page: page.id, ...(mine ? { book: mine } : { link }) });
    const [pdf, r] = await Promise.all([import("/pdf.mjs"), fetch("/view?" + q, { headers })]);
    if (!r.ok) {
      if (r.status === 401) return own === turn && start();
      throw Error((await r.json()).error);
    }
    const data = await r.blob();
    pdf.GlobalWorkerOptions.workerSrc = "/pdf.worker.mjs";
    const next = await pdf.getDocument({ data: await data.arrayBuffer(), isEvalSupported: false }).promise;
    if (own !== turn) return next.destroy();
    doc?.destroy();
    doc = next;
    file = data;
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
  else if (doc) await draw();
}
let drawing = 0;
async function draw() {
  const own = ++drawing, now = doc, page = cur;
  const box = $(".sheets");
  const sheets = [];
  for (let i = 1; i <= now.numPages; i++) {
    const p = await now.getPage(i);
    if (own !== drawing) return;
    const wide = Math.min(box.clientWidth, 1000) * zoom;
    const view = p.getViewport({ scale: wide / p.getViewport({ scale: 1 }).width });
    // Large sheets stay below the limits of mobile browsers.
    const sharp = Math.min(devicePixelRatio || 1, Math.sqrt(16e6 / (view.width * view.height)));
    // The text inside a canvas is read by screen readers.
    const canvas = el("canvas", { width: view.width * sharp, height: view.height * sharp, textContent: i === 1 ? page.text : "" });
    canvas.setAttribute("role", "img");
    canvas.setAttribute("aria-label", `${page.title}, Blatt ${i} von ${now.numPages}`);
    const sheet = el("div", { className: "sheet" }, canvas);
    sheet.style.width = view.width + "px";
    sheet.style.aspectRatio = view.width + "/" + view.height;
    for (const a of await p.getAnnotations()) {
      if (a.subtype !== "Link" || !/^https?:/.test(a.url ?? "")) continue;
      const [x1, y1, x2, y2] = view.convertToViewportRectangle(a.rect);
      const go = el("a", { href: a.url, target: "_blank", rel: "noopener noreferrer", title: a.url });
      go.setAttribute("aria-label", a.url);
      const pc = (v, of) => (100 * v) / of + "%";
      Object.assign(go.style, {
        left: pc(Math.min(x1, x2), view.width), top: pc(Math.min(y1, y2), view.height),
        width: pc(Math.abs(x2 - x1), view.width), height: pc(Math.abs(y2 - y1), view.height),
      });
      sheet.append(go);
    }
    sheets.push([sheet, () => p.render({ canvas, canvasContext: canvas.getContext("2d"), viewport: p.getViewport({ scale: view.scale * sharp }) }).promise]);
  }
  if (own !== drawing) return;
  box.replaceChildren(...sheets.map((s) => s[0]));
  for (const [, render] of sheets) {
    if (own !== drawing) return;
    await render();
  }
  box.dataset.ready = page.id;
}
function save() {
  if (!file) return;
  const a = el("a", { href: URL.createObjectURL(file), download: (cur.title || "Seite").replace(/[\/\\:]/g, "-") + ".pdf" });
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}
document.addEventListener("keydown", (e) => {
  if (!book || e.target.matches("input") || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === "ArrowLeft") step(-1);
  if (e.key === "ArrowRight") step(1);
});
onhashchange = start;
start();
