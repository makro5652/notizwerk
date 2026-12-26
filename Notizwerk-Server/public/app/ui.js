// The frame around the sheet: top bar, tool row, notebooks, tree and floating bars.
import { $, ask, btn, colorDot, colors, confirmed, drop, guard, h, icon, menu, say, toast } from "./dom.js";
import * as S from "./store.js";
import * as T from "./tools.js";
import * as V from "./canvas.js";
import * as I from "./insert.js";
import * as P from "./panels.js";
import { faces, format, looks, sizes, textBar, sized } from "./write.js";
import { editFormula, studio } from "./studio.js";
import { media } from "./media.js";
import * as g from "./geo.js";
const { board, selection } = T;
const { state } = S;
let directory = false, studioOpen = false, starOnly = false, query = "", renaming = null;

const shapes = ["Linie", "Pfeil", "Rechteck", "Ellipse", "Dreieck", "Quadrat", "Fünfeck", "Sechseck"];
export const signOut = guard(async () => {
  T.finishEdit();
  await S.signOut();
  location.assign("/");
});

// MARK: Pages and notebooks

export function go(id) {
  if (!S.page(id)) return;
  T.finishEdit();
  const book = S.entries.get(id).book, other = state.page !== id;
  selection.clear();
  Object.assign(state, { book, page: id });
  board.last = { ...board.last, [book]: id };
  board.recent = [book, ...board.recent.filter((b) => b !== book)].slice(0, 5);
  T.keepPrefs();
  directory = false;
  if (other) V.show(id);
  for (const n of S.tree(book).chain(S.page(id).node?.toLowerCase())) if (n.id !== book) board.open[n.id] = true;
  T.refresh();
  if (other) requestAnimationFrame(() => $(".tree .page.on")?.scrollIntoView({ block: "nearest" }));
}
T.onGo(go);
export function openBook(id) {
  if (!S.entries.get(id)?.body) return;
  const pages = S.tree(id).treePages(), last = board.last[id];
  if (pages.length) return go(pages.includes(last) ? last : pages[0]);
  T.finishEdit();
  Object.assign(state, { book: id, page: null });
  directory = false;
  T.refresh();
}
export function neighbor(d) {
  const l = S.tree(state.book).treePages(), id = l[l.indexOf(state.page) + d];
  if (id) go(id);
}
const place = () => (S.tree(state.book).nodes.has(S.low(T.current()?.node)) ? S.low(T.current().node) : state.book);
export const newPage = guard((node = place(), more) => {
  if (!S.mayWrite()) throw Error("Mit diesem Tarif lassen sich Hefte im Browser nur ansehen.");
  if (!state.book) return newBook();
  T.finishEdit();
  const same = node === S.low(T.current()?.node);
  go(S.addPage(T.sheetFor(node, more), same ? state.page : undefined));
});
export const newBook = guard(async () => {
  if (!S.mayWrite()) throw Error("Mit diesem Tarif lassen sich Hefte im Browser nur ansehen.");
  const name = await ask("Neues Heft", "", { action: "Anlegen", hint: "Name des Hefts" });
  if (!name?.trim()) return;
  const id = await S.addBook(name.trim(), T.sheetFor(null));
  openBook(id);
});
const add = (kind, parent) => {
  const id = S.addNode(kind, kind === "Ordner" ? "Neuer Ordner" : "Neuer Abschnitt", parent);
  board.open[parent] = board.open[id] = true;
  renaming = id;
  T.refresh();
};
const holder = () => {
  // A section holds pages only.
  const t = S.tree(state.book), n = t.nodes.get(place());
  return n.kind === "Abschnitt" ? n.parent : n.id;
};
const trash = guard(async (id) => {
  if (!S.mayWrite()) throw Error("Mit diesem Tarif lassen sich Hefte im Browser nur ansehen.");
  const name = S.title(id), kind = S.entries.get(id).body.node?.kind ?? "Seite", book = id === state.book || S.entries.get(id).body.node?.kind === "Heft";
  if (book && !(await confirmed("Heft löschen", `„${name}“ verschwindet auf allen Geräten und liegt 30 Tage im Archiv dieses Browsers.`, "Löschen", true))) return;
  T.finishEdit();
  const list = S.tree(S.entries.get(id).book).treePages(), i = list.indexOf(state.page);
  const record = await S.remove(id);
  if (!S.page(state.page)) {
    const next = !book && S.tree(state.book).treePages()[Math.max(0, i - 1)];
    state.page = null;
    if (next) go(next);
    else if (book) (state.book = null), (S.library()[0] && openBook(S.library()[0]));
  }
  T.refresh();
  toast(`${kind} „${name}“ liegt im Archiv`, "Widerrufen", () => T.undo());
  return record;
});
function moveMenu(id) {
  const t = S.tree(state.book), isPage = !!S.page(id);
  const own = [...t.nodes.values()].filter((n) => S.canMove(id, n.id)).sort((a, b) => t.order.indexOf(a.id) - t.order.indexOf(b.id));
  const depth = (n) => "   ".repeat(t.chain(n.id).length - 1);
  const list = own.map((n) => [depth(n) + n.title, () => S.move(id, n.id) && ((board.open[n.id] = true), T.refresh())]);
  const others = isPage ? S.library().filter((b) => b !== state.book).map((b) => [S.title(b), () => go(S.movePageTo(id, b, b))]) : [];
  return [...list, ...(others.length ? ["-", "In ein anderes Heft", ...others] : [])];
}
function rowMenu(anchor, id) {
  const p = S.page(id), n = S.entries.get(id).body.node, t = S.tree(state.book), write = S.mayWrite(), off = { disabled: !write };
  const parent = p ? S.low(p.node) : t.nodes.get(id)?.parent;
  menu(anchor, [
    ["Umbenennen", () => ((renaming = id), T.refresh()), off],
    ...(p ? [
      [p.star ? "Favorit entfernen" : "Favorit", () => S.editPage(id, (s) => ({ ...s, star: !s.star })), { icon: "star", ...off }],
      ["Neue Seite darunter", () => newPage(t.nodes.has(parent) ? parent : state.book), off],
    ] : [
      ["Neue Seite", () => newPage(id), { icon: "page", ...off }],
      n.kind !== "Abschnitt" && ["Neuer Abschnitt", () => add("Abschnitt", id), { icon: "section", ...off }],
      n.kind !== "Abschnitt" && ["Neuer Ordner", () => add("Ordner", id), { icon: "folder", ...off }],
      ["Farbe …", () => colors(anchor, S.colorOf(id), (c) => S.paintNode(id, c)), off],
    ]),
    "-",
    ["Duplizieren", () => {
      const first = S.duplicate(id);
      if (S.page(first)) go(first);
    }, { icon: "copy", ...off, disabled: !write || n?.kind === "Heft" }],
    n?.kind !== "Heft" && ["Nach oben", () => (S.shift(id, -1), T.refresh()), { icon: "up", ...off }],
    n?.kind !== "Heft" && ["Nach unten", () => (S.shift(id, 1), T.refresh()), { icon: "down", ...off }],
    n?.kind !== "Heft" && ["Verschieben nach", moveMenu(id), off],
    "-",
    ["Löschen", () => trash(id), { danger: true, icon: "trash", ...off }],
  ]);
}

// MARK: Rename inside the row

function nameField(id) {
  let over = false;
  const save = () => {
    if (over) return;
    over = true;
    renaming = null;
    const v = input.value.trim().slice(0, 150);
    if (v && v !== S.title(id)) S.page(id) ? T.renamePage(id, v, sized) : S.rename(id, v);
    treeKey = "";
    T.refresh();
  };
  const input = h("input", { class: "name", value: S.title(id), "aria-label": "Name", onblur: save, onclick: (e) => e.stopPropagation(), onkeydown: (e) => {
    e.stopPropagation();
    if (e.key === "Enter") save();
    if (e.key === "Escape") (over = true), (renaming = null), (treeKey = ""), T.refresh();
  } });
  requestAnimationFrame(() => (input.focus(), input.select()));
  return input;
}

// MARK: Tree

let treeKey = "", dragged = null;
const pictures = new Map(); // page id -> {page, canvas}
let painting;
function paintThumbs() {
  clearTimeout(painting);
  painting = setTimeout(async () => {
    for (const slot of document.querySelectorAll(".tree .thumb")) {
      const id = slot.dataset.id, p = S.page(id), old = pictures.get(id), r = slot.getBoundingClientRect();
      if (!p || r.bottom < -200 || r.top > innerHeight + 200 || (old?.page === p && slot.firstChild === old.canvas)) continue;
      if (old?.page !== p) {
        await media.all(p);
        if (V.busy() || board.editor) return paintThumbs();
        pictures.set(id, { page: p, canvas: P.thumb(p, 82) });
        await new Promise((ok) => setTimeout(ok));
      }
      slot.replaceChildren(pictures.get(id).canvas);
    }
  }, 350);
}
function drawTree() {
  const root = $(".tree");
  if (!state.book) return root.replaceChildren();
  const t = S.tree(state.book), searching = query.trim() || starOnly;
  const key = searching ? "?" + query + starOnly + Math.random() : JSON.stringify([state.book, state.page, renaming, board.previews, t.order.map((id) => (t.nodes.has(id) ? [id, t.nodes.get(id).title, t.nodes.get(id).parent, S.colorOf(id), !!board.open[id]] : [id, S.page(id).name, S.page(id).node, S.page(id).star]))]);
  if (key === treeKey) return paintThumbs();
  if (document.activeElement?.matches(".tree .name")) return;
  treeKey = key;
  if (searching) {
    const found = P.search(query, { star: starOnly });
    root.replaceChildren(...found.map((f) => h("button", { type: "button", class: "found" + (f.id === state.page ? " on" : ""), onclick: () => P.reveal(f.id, query) }, h("b", {}, f.name), h("small", {}, S.title(f.book) + (query ? " · " + f.part : "")))), ...(found.length ? [] : [h("p", { class: "dim" }, starOnly && !query ? "Noch keine Favoriten." : "Nichts gefunden.")]));
    return;
  }
  const numbers = new Map(t.treePages().map((id, i) => [id, String(i + 1).padStart(2, "0")]));
  const active = (id, run) => ({
    tabIndex: 0, role: "treeitem", draggable: S.mayWrite() && renaming !== id, onclick: run,
    ondblclick: () => S.mayWrite() && ((renaming = id), T.refresh()),
    onkeydown: (e) => {
      const rows = [...root.querySelectorAll("[role=treeitem]")], i = rows.indexOf(e.currentTarget);
      if (e.target !== e.currentTarget) return;
      if (e.key === "Enter" || e.key === " ") e.preventDefault(), run();
      else if (e.key === "F2") (renaming = id), T.refresh();
      else if (e.key === "ArrowDown") e.preventDefault(), rows[i + 1]?.focus();
      else if (e.key === "ArrowUp") e.preventDefault(), rows[i - 1]?.focus();
      else if (e.key === "Delete" || e.key === "Backspace") e.preventDefault(), trash(id);
      else return;
      e.stopPropagation();
    },
    oncontextmenu: (e) => (e.preventDefault(), rowMenu({ getBoundingClientRect: () => new DOMRect(e.clientX, e.clientY, 0, 0) }, id)),
    ondragstart: (e) => ((dragged = id), e.dataTransfer.setData("text/plain", S.title(id)), (e.dataTransfer.effectAllowed = "move")),
    ondragend: () => ((dragged = null), root.querySelectorAll(".into,.before").forEach((x) => x.classList.remove("into", "before"))),
    ondragover: (e) => {
      if (!dragged || dragged === id) return;
      const into = t.nodes.has(id) && (S.page(dragged) || e.offsetY > 12) && S.canMove(dragged, id);
      if (!into && !beside(dragged, id)) return;
      e.preventDefault();
      e.currentTarget.classList.toggle("into", !!into);
      e.currentTarget.classList.toggle("before", !into);
    },
    ondragleave: (e) => e.currentTarget.classList.remove("into", "before"),
    ondrop: (e) => {
      e.preventDefault();
      if (!dragged) return;
      if (e.currentTarget.classList.contains("into")) S.move(dragged, id), (board.open[id] = true);
      else if (beside(dragged, id)) S.move(dragged, S.page(id) ? home(id) : t.nodes.get(id).parent, id);
      T.refresh();
    },
  });
  const home = (id) => (t.nodes.has(S.low(S.page(id).node)) ? S.low(S.page(id).node) : state.book);
  const beside = (a, b) => !!S.page(a) === !!S.page(b) && S.canMove(a, S.page(b) ? home(b) : t.nodes.get(b).parent);
  const more = (id) => btn("more", "Mehr zu " + S.title(id), (e) => (e.stopPropagation(), rowMenu(e.currentTarget, id)), { cls: "more" });
  const pageRow = (id, depth) => {
    const p = S.page(id), on = id === state.page;
    return h("div", { class: "page" + (on ? " on" : "") + (board.previews ? "" : " flat"), style: { marginLeft: depth * 11 + "px" }, "aria-selected": String(on), ...active(id, () => (go(id), narrow() && T.set({ side: false }))) },
      board.previews && h("div", { class: "thumb", "data-id": id }), h("div", { class: "what" }, h("small", {}, numbers.get(id)), renaming === id ? nameField(id) : h("b", {}, p.name)),
      btn("star", p.star ? "Favorit entfernen" : "Favorit", (e) => (e.stopPropagation(), S.mayWrite() && S.editPage(id, (s) => ({ ...s, star: !s.star }))), { cls: "star" + (p.star ? " on" : "") }), more(id));
  };
  const nodeRow = (id, depth) => {
    const n = t.nodes.get(id), open = !!board.open[id], toggle = () => ((board.open = { ...board.open, [id]: !open }), T.keepPrefs(), T.refresh());
    return [
      h("div", { class: "node" + (id === place() ? " here" : ""), style: { marginLeft: depth * 11 + "px" }, "aria-expanded": String(open), ...active(id, toggle) },
        h("i", { class: "arrow" + (open ? " open" : "") }, icon("right")), h("i", { style: { color: "#" + S.colorOf(id) } }, icon(n.kind === "Ordner" ? "folder" : "section")), renaming === id ? nameField(id) : h("b", {}, n.title), h("small", {}, t.treePages(id).length), more(id)),
      open && [t.children(id).map((x) => nodeRow(x, depth + 1)), t.pages(id).map((x) => pageRow(x, depth + 1))],
    ];
  };
  const top = root.scrollTop;
  root.replaceChildren(...[t.pages(state.book).map((id) => pageRow(id, 0)), t.children(state.book).map((id) => nodeRow(id, 0))].flat(9).filter(Boolean));
  root.scrollTop = top;
  for (const slot of root.querySelectorAll(".thumb")) if (pictures.has(slot.dataset.id)) slot.append(pictures.get(slot.dataset.id).canvas);
  paintThumbs();
}

// MARK: Columns on the left

const letters = (name) => {
  const w = name.trim().split(/\s+/);
  return (w.length > 1 ? w[0][0] + w[1][0] : name.trim().slice(0, 2)).toUpperCase() || "?";
};
const badge = (id, small) => h("span", { class: "badge" + (small ? " small" : ""), style: { background: "#" + S.colorOf(id) }, "aria-hidden": "true" }, letters(S.title(id)));
export const narrow = () => innerWidth < 860;
export function showBooks() {
  T.finishEdit();
  directory = !directory || !board.side;
  T.set({ side: true });
}
function drawRail() {
  const list = [...new Set([...board.pins, ...board.recent, state.book])].filter((id) => S.entries.get(id)?.body).slice(0, 12);
  $(".rail").replaceChildren(
    btn("book", "Alle Hefte", showBooks, { text: "Hefte", cls: "books", on: directory }), icon("clock"),
    ...list.map((id) => h("button", { type: "button", class: id === state.book ? "on" : "", title: S.title(id), "aria-label": S.title(id), onclick: () => openBook(id) }, badge(id))),
    h("span", { class: "gap" }), btn("plus", "Neues Heft", newBook, { cls: "plus" }));
}
function drawSide() {
  const side = $(".side");
  side.hidden = !board.side || board.focus || board.privacy;
  $(".veil").hidden = side.hidden || !narrow();
  if (side.hidden) return;
  $(".directory", side).hidden = !directory && !!state.book;
  $(".outline", side).hidden = directory || !state.book;
  if (directory || !state.book) return drawDirectory();
  const t = S.tree(state.book), n = t.treePages().length, pinned = board.pins.includes(state.book);
  $(".bookhead").replaceChildren(...[
    h("button", { type: "button", class: "title", onclick: (e) => rowMenuBook(e.currentTarget) }, h("i", { class: "round", style: { background: "#" + S.colorOf(state.book) } }), renaming === state.book ? nameField(state.book) : h("b", {}, S.title(state.book)), icon("down")),
    narrow() && btn("book", "Alle Hefte", showBooks), btn("pin", pinned ? "Heft lösen" : "Heft anheften", () => T.set({ pins: pinned ? board.pins.filter((x) => x !== state.book) : [...board.pins, state.book] }), { on: pinned }),
    btn("left", "Spalte einklappen", () => T.set({ side: false }))].filter(Boolean));
  $(".starfilter").classList.toggle("on", starOnly);
  $(".treehead").replaceChildren(
    drop("Gliedern", () => [["Neuer Abschnitt", () => add("Abschnitt", holder()), { icon: "section", disabled: !S.mayWrite() }], ["Neuer Ordner", () => add("Ordner", holder()), { icon: "folder", disabled: !S.mayWrite() }], "-", ["Alles aufklappen", () => T.set({ open: { ...board.open, ...Object.fromEntries([...t.nodes.keys()].map((k) => [k, true])) } })], ["Alles einklappen", () => T.set({ open: {} })]], { class: "drop plain" }),
    h("small", { class: "dim" }, n === 1 ? "1 Seite" : n + " Seiten"), h("span", { class: "gap" }), btn("bullets", board.previews ? "Als Liste zeigen" : "Mit Vorschau zeigen", () => T.set({ previews: !board.previews }), { text: board.previews ? "Liste" : "Vorschau", cls: "plain" }));
  drawTree();
}
const rowMenuBook = (a) => rowMenu(a, state.book);
let bookQuery = "";
function drawDirectory() {
  const list = $(".directory .list"), all = S.library().filter((id) => S.title(id).toLowerCase().includes(bookQuery.toLowerCase())), l = state.license;
  $(".directory h2").replaceChildren("Notizhefte ", h("small", { class: "dim" }, l?.books != null ? `${S.library().length} von ${l.books}` : String(S.library().length)));
  $(".directory .icon").hidden = !state.book;
  if (list.contains(document.activeElement) && document.activeElement.matches("input")) return;
  list.replaceChildren(...all.sort((a, b) => board.pins.includes(b) - board.pins.includes(a)).map((id) => {
    const n = S.tree(id).treePages().length, pinned = board.pins.includes(id);
    return h("div", { class: "line" + (id === state.book ? " on" : "") },
      h("button", { type: "button", class: "open", onclick: () => (openBook(id), narrow() && T.set({ side: true })), oncontextmenu: (e) => (e.preventDefault(), openBook(id), rowMenuBook(e.currentTarget)) }, badge(id, true), h("span", {}, h("b", {}, S.title(id)), h("small", {}, n === 1 ? "1 Seite" : n + " Seiten"))),
      btn("pin", pinned ? "Lösen" : "Anheften", () => T.set({ pins: pinned ? board.pins.filter((x) => x !== id) : [...board.pins, id] }), { on: pinned }));
  }), ...(all.length ? [] : [h("p", { class: "dim" }, bookQuery ? "Kein Heft gefunden." : "Noch kein Heft. Lege eines an oder schalte in der App den Abgleich für ein Heft ein.")]));
}

// MARK: Top bar and tool row

function drawTop() {
  const p = T.current(), t = state.book && S.tree(state.book), chain = p ? t.chain(place()).map((n) => n.title) : [];
  $(".path").replaceChildren(h("small", {}, chain.join(" › ") || "Notizwerk"), h("b", {}, p?.name ?? "Keine Seite"));
  document.title = (p?.name ? p.name + " · " : "") + "Notizwerk";
  $(".tabsrow").replaceChildren(...[["Start", "home"], ["Einfügen", "plus"], ["Zeichnen", "pen"], ["Ansicht", "eye"]].map(([n, i]) => btn(i, n, () => T.set({ tab: n }), { text: n, on: board.tab === n, cls: "tab" })));
  const u = S.past.length > 0 || board.editor, r = S.future.length > 0;
  $(".topright").replaceChildren(
    btn("undo", "Zurück", () => T.undo(), { disabled: !u }), btn("redo", "Vor", () => T.undo(true), { disabled: !r }), btn("search", "Suche", P.openSearch, { cls: "opt" }),
    btn("people", "Klassenansicht", () => privacy(true), { cls: "opt", disabled: !p }), btn("more", "Mehr", (e) => moreMenu(e.currentTarget), { text: "Mehr", cls: "named" }));
  const s = $(".saved");
  s.textContent = state.status;
  s.className = "saved" + (state.failed || state.warning ? " bad" : "");
  s.title = state.warning || state.failed?.message || "Konto und Abgleich";
}
export function privacy(on) {
  T.finishEdit();
  selection.clear();
  board.privacy = on;
  if (!on) board.dark = false;
  T.refresh();
  V.redraw();
}
function moreMenu(a) {
  const p = !!T.current(), off = { disabled: !p };
  menu(a, [
    ["Suche", P.openSearch, { icon: "search" }], ["Übersicht", P.overview, { icon: "grid", disabled: !state.book }], ["Klassenansicht", () => privacy(true), { icon: "people", ...off }], ["Klassenansicht in eigenem Tab", () => window.open("/app/#klasse", "notizwerk-klasse"), { icon: "screen", ...off }], ["Kurse", () => location.assign("/"), { icon: "home" }], "-",
    ["Exportieren", [["Seite als PDF", () => P.exportPDF(), off], ["Heft als PDF", () => P.exportPDF(true), off], ["Seite als Bild", P.exportPNG, off], ["Text der Seite", P.exportText, off]]],
    ["Drucken", [["Diese Seite", () => P.print(), off], ["Ganzes Heft", () => P.print(true), off]]], "-",
    ["Vorlagen …", () => P.templates(a), { icon: "copy", ...off }], ["Versionen …", () => P.versions(a), { icon: "clock", ...off }], ["Archiv …", P.openArchive, { icon: "archive" }], ["Lernkarten", P.study, { icon: "cards", disabled: !state.book }], "-",
    ["Unterrichtstimer", () => timerMenu(a), { icon: "timer" }], ["Objekte entsperren", T.unlockAll, { icon: "unlock", ...off }], ["Kurzbefehle", P.help, { icon: "help" }], ["Konto und Abgleich", () => P.account(signOut), { icon: "sync" }],
  ]);
}
const line = () => h("hr");
const toolBtn = (name, i, label = name) => btn(i, label, () => T.tool(name), { on: board.tool === name });
const swatch = () => colorDot("Farbe", T.ink().color, (color) => T.setInk({ color }));
function widthRow() {
  const v = T.ink().width, out = h("output", {}, v.toFixed(1).replace(".", ",") + " pt");
  // Equal steps change the width by equal ratios.
  return [h("input", { type: "range", class: "width", "aria-label": "Strichbreite", min: Math.log(0.5), max: Math.log(96), step: 0.01, value: Math.log(v), oninput: (e) => (out.textContent = Math.exp(+e.target.value).toFixed(1).replace(".", ",") + " pt"), onchange: (e) => T.setInk({ width: Math.round(Math.exp(+e.target.value) * 10) / 10 }) }), out];
}
const spotTool = (n) => () => T.tool(n);
const insertMenu = (a) => menu(a, [["Bild", I.choosePicture, { icon: "image" }], ["PDF", I.choosePDF, { icon: "pdf" }], ["Datei", I.chooseFile, { icon: "clip" }], ["Tabelle", () => I.newTable(V.spot()), { icon: "table" }], ["Link", I.insertLink, { icon: "link" }], ["Formel", () => editFormula(), { icon: "formula" }], ["Sticker", () => I.stickers(a), { icon: "smile" }], [board.recording ? "Aufnahme beenden" : "Aufnahme", I.record, { icon: "mic" }]]);
const shapeMenu = (a) => menu(a, [...shapes.map((n) => [n, spotTool(n), { checked: board.tool === n }]), "-", ...["Raute", "Parallelogramm", "Koordinatensystem"].map((n) => [n, () => T.place(n, V.spot())]), ["Chemie", g.chemistry.map((n) => [n, () => T.place(n, V.spot())])], "-", ["Formen beim Zeichnen erkennen", () => T.set({ recognize: !board.recognize }), { checked: board.recognize }]]);
function eraserMenu(a) {
  menu(a, ["Radierer", ...["Alles", "Teilstück", "Handschrift", "Textmarker", "Formen"].map((n) => [n, () => (T.set({ erase: n }), T.tool("Radierer")), { checked: board.erase === n }]), "-", ["Nach Typ entfernen · Seite", Object.keys(T.types).map((n) => [n, () => T.clearType(n)])], ["Nach Typ entfernen · ganzes Heft", Object.keys(T.types).map((n) => [n, async () => (await confirmed("Aus dem ganzen Heft entfernen", `${n} auf allen Seiten von „${S.title(state.book)}“ entfernen?`, "Entfernen", true)) && T.clearType(n, true)])]]);
}
const basic = () => [
  toolBtn("Auswahl", "select"), toolBtn("Lasso", "lasso"), toolBtn("Hand", "hand"), toolBtn("Stift", "pen"), toolBtn("Textmarker", "marker"),
  btn("eraser", "Radierer · noch einmal für Arten", (e) => (board.tool === "Radierer" ? eraserMenu(e.currentTarget) : T.tool("Radierer")), { on: board.tool === "Radierer" }), btn("", "Text", () => T.tool("Text"), { text: "Aa", on: board.tool === "Text", cls: "aa" }),
  btn("shapes", "Formen", (e) => shapeMenu(e.currentTarget), { on: shapes.includes(board.tool) }), btn("insert", "Einfügen", (e) => insertMenu(e.currentTarget)), toolBtn("Laser", "laser"),
];
const named = (i, label, run, o) => btn(i, label, run, { text: label, cls: "named", ...o });
const rows = {
  Zeichnen: () => [...basic(), line(), swatch(), widthRow(), line(),
    Object.entries(T.pens).map(([n, [kind, , i]]) => {
      const on = board.pen === n && board.tool === kind;
      return btn(i, n, () => T.usePen(n), { cls: "pen", on, style: { "--ink": "#" + (on ? board.inks[kind].color : T.penInk(n).color) } });
    }), btn("brush", "Pinselstudio", toggleStudio, { on: studioOpen }), line(), toolBtn("Pipette", "pipette"), toolBtn("Fläche füllen", "fill"), toolBtn("Verformen", "warp"), toolBtn("Platz einfügen", "space")],
  Einfügen: () => [toolBtn("Auswahl", "select"), line(), named("image", "Bild", I.choosePicture), named("pdf", "PDF", I.choosePDF), named("table", "Tabelle", () => I.newTable(V.spot())), named("shapes", "Formen", (e) => shapeMenu(e.currentTarget), { on: shapes.includes(board.tool) }), named("", "Text", () => T.tool("Text"), { on: board.tool === "Text" }), named("formula", "Formel", () => editFormula()), named("link", "Link", I.insertLink), named("smile", "Sticker", (e) => I.stickers(e.currentTarget)), named("clip", "Datei", I.chooseFile), named(board.recording ? "stop" : "mic", board.recording ? "Beenden" : "Aufnahme", I.record, { on: !!board.recording }), named("frame", "Druckrahmen", () => T.tool("Druckrahmen"), { on: board.tool === "Druckrahmen" }), named("space", "Platz", () => T.tool("Platz einfügen"), { on: board.tool === "Platz einfügen" })],
  Start: () => {
    const s = looks(), hold = { onpointerdown: (e) => e.preventDefault() };
    return [toolBtn("Auswahl", "select"), btn("", "Text", () => T.tool("Text"), { text: "Aa", on: board.tool === "Text", cls: "aa" }), line(),
      drop(s.face ?? "System", () => faces.map((f) => [f, () => format({ face: f }), { checked: f === s.face }]), hold), drop(Math.round(s.size ?? 17) + " pt", () => sizes.map((n) => [String(n), () => format({ size: n }), { checked: n === s.size }]), hold),
      ["bold", "italic", "underline"].map((k, i) => btn(k, ["Fett", "Kursiv", "Unterstreichen"][i], () => format({ [k]: !s[k] }), { on: !!s[k], ...hold })), colorDot("Textfarbe", s.color ?? "000000", (color) => format({ color })), line(),
      btn("copy", "Kopieren", () => clip()), btn("clip", "Einfügen aus Notizwerk", () => T.pasteItems(V.spot()) || toast("Die Ablage ist leer. Bilder und Text mit ⌘V einfügen.")), line(),
      named("bolt", "Schnellnotiz", quick), named("star", "Favorit", () => T.edit((p) => ({ ...p, star: !p.star })), { on: !!T.current()?.star }), named("tag", "Tags", P.tags, { on: !!T.current()?.tags?.length })];
  },
  Ansicht: () => {
    const p = T.current();
    return [named("center", "Zentrieren", V.standard), named("full", "Ganze Seite", () => V.fit()), named("paper", "Breite", V.fitWidth), line(),
      drop("Raster: " + (p?.grid ?? "–"), () => ["Blanko", "Punkte", "Karos", "Linien"].map((n) => [n, () => (T.set({ grid: n }), T.edit((s) => ({ ...s, grid: n }))), { checked: p?.grid === n }]), { icon: "grid" }), drop("Papier: " + (p?.paper ?? "–"), () => ["Endlos", "A4 Hoch", "A4 Quer"].map((n) => [n, () => (T.set({ paper: n }), T.edit((s) => ({ ...s, paper: n })) && V.standard()), { checked: p?.paper === n }]), { icon: "paper" }),
      h("label", { class: "row" }, colorDot("Blattfarbe", p?.tint ?? "FFFFFF", (c) => T.edit(({ tint, ...s }) => (c && c !== "FFFFFF" ? { ...s, tint: c } : s)), { none: "Weißes Blatt" }), "Blatt"), drop("Ebenen", layerMenu, { icon: "layers" }), line(),
      named("grid", "Einrasten", () => T.set({ snap: !board.snap }), { on: board.snap }), named("hand", "Finger", () => T.set({ penOnly: !board.penOnly }), { on: !board.penOnly, title: "Mit dem Finger zeichnen" }), named("eye", "Fokus", focus, { on: board.focus }), named("sun", { "": "Automatisch", light: "Hell", dark: "Dunkel" }[board.theme], () => (T.set({ theme: { "": "light", light: "dark", dark: "" }[board.theme] }), theme())), named("home", "Seitenkopf", () => T.set({ headings: !board.headings }), { on: board.headings, title: "Neue Seiten mit Titel und Datum" }), named("grid", "Übersicht", P.overview), named("print", "Drucken", () => P.print())];
  },
};
export const theme = () => (document.documentElement.dataset.theme = board.theme || (matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"));
export const focus = () => (T.finishEdit(), (board.focus = !board.focus), T.refresh());
const quick = guard(async () => {
  const text = await ask("Schnellnotiz", "", { lines: 5, action: "Als neue Seite" });
  if (!text?.trim()) return;
  newPage(place(), { name: text.trim().split("\n")[0].slice(0, 60) });
  T.add([sized(g.make("Text", [[40, 90], [420, 30]], { value: text.trim(), textWidth: 420, ink: { width: 17 } }))], { choose: false });
});
const layerMenu = () => {
  const p = T.current();
  return [...T.layers().map((n) => [n + (p?.off?.includes(n) ? " · ausgeblendet" : ""), [["Auf dieser Ebene schreiben", () => (p.off?.includes(n) && T.toggleLayer(n), T.set({ layer: n })), { checked: board.layer === n }], [p?.off?.includes(n) ? "Einblenden" : "Ausblenden", () => T.toggleLayer(n), { icon: "eye" }], ["Auswahl hierher verschieben", () => T.changeItems(T.selected(), (t) => ({ ...t, layer: n })), { disabled: !selection.size }]], { checked: board.layer === n }]), "-", ["Neue Ebene …", async () => {
    const n = await ask("Name der Ebene");
    if (n?.trim()) T.set({ layer: n.trim().slice(0, 60) });
  }, { icon: "plus" }]];
};
export function toggleStudio() {
  T.finishEdit();
  studioOpen = !studioOpen;
  T.refresh();
}
let toolKey = "";
function drawTools() {
  const box = $(".tools"), s = board.tab === "Start" ? looks() : 0, p = T.current();
  // Rebuilding under the pointer would break sliders and focus.
  const key = JSON.stringify([board.tab, board.tool, board.inks, board.pen, s, board.erase, board.snap, board.theme, board.focus, board.penOnly, board.headings, !!board.recording, studioOpen, p?.grid, p?.paper, p?.tint, p?.star, p?.tags, board.layer]);
  if (key === toolKey) return;
  toolKey = key;
  const at = [...box.children].indexOf(document.activeElement), left = box.scrollLeft;
  box.replaceChildren(...rows[board.tab]().flat(9).filter(Boolean));
  box.scrollLeft = left;
  if (at >= 0) box.children[at]?.focus({ preventScroll: true });
}

// MARK: Bars over the sheet

let floatKey = "";
function drawFloat() {
  const box = $(".float.top"), ed = board.editor, list = T.selected();
  box.hidden = !(ed || (list.length && !board.privacy));
  if (box.hidden) return void (floatKey = "");
  if (ed) {
    const key = ed.table ? "" : JSON.stringify(["text", ed.now, ed.runs?.()]);
    if (key && key === floatKey) return;
    floatKey = key;
    if (box.contains(document.activeElement) && document.activeElement.matches("input")) return;
    box.replaceChildren(...(ed.table ? ed.bar() : textBar()).filter(Boolean));
    // The bar must not cover what is being written.
    const place = $(".edit,.grid")?.getBoundingClientRect(), low = box.getBoundingClientRect().bottom + 22;
    if (place && ed.shown !== true && place.top < low) V.panBy(0, low - place.top, true);
    ed.shown = true;
    return;
  }
  const key = JSON.stringify([list.map((t) => [t.id, t.hidden, t.index, t.group, t.ink.color, t.angle, t.sx]), I.playing()]);
  if (key === floatKey) return;
  floatKey = key;
  const one = list.length === 1 ? list[0] : null, texts = list.filter((t) => g.isText(t) || t.kind === "Tabelle");
  const openWord = one && { Link: "Öffnen", Datei: "Sichern", Audio: I.playing() === one.id ? "Stopp" : "Abspielen", Tabelle: "Bearbeiten", Text: "Bearbeiten" }[one.kind];
  const all = list.every((t) => t.group && t.group === list[0].group);
  box.replaceChildren(h("div", { class: "row" },
    h("b", {}, list.length + " ausgewählt"), openWord && say(openWord, { onclick: () => (one.formula ? editFormula(one) : I.open(one)) }),
    one?.pdfCount > 1 && [btn("left", "Vorige PDF-Seite", () => I.turnPDF(one, -1), { disabled: one.index <= 1 }), h("span", {}, `${one.index} / ${one.pdfCount}`), btn("right", "Nächste PDF-Seite", () => I.turnPDF(one, 1), { disabled: one.index >= one.pdfCount })],
    btn("center", "Auswahl einpassen", I.zoomSelection), texts.length > 0 && "speechSynthesis" in window && btn("speak", "Vorlesen", () => I.readAloud(texts)),
    colorDot("Farbe", list[0].ink.color, (c) => {
      const plain = list.filter((t) => !g.isText(t)), words = list.filter(g.isText);
      if (words.length) format({ color: c });
      if (plain.length) T.changeItems(plain, (t) => ({ ...t, ink: { ...t.ink, color: c } }), words.length > 0);
    }),
    btn("rotl", "Nach links drehen", () => T.turn(-Math.PI / 2)), btn("rotr", "Nach rechts drehen", () => T.turn(Math.PI / 2)),
    drop("Transformieren", () => [["Horizontal spiegeln", () => T.flip(false)], ["Vertikal spiegeln", () => T.flip(true)], ["Originalform", T.straighten], one && g.isMedia(one) && ["Zuschneiden …", () => I.crop(one), { icon: "crop" }], ["Als Sticker sichern …", I.saveSticker, { icon: "smile" }]]),
    btn("copy", "Duplizieren", () => T.duplicate()), btn("lock", "Sperren", T.lockItems), btn(list.every((t) => t.hidden) ? "eye" : "eyeoff", list.every((t) => t.hidden) ? "Nicht mehr privat" : "Privat · fehlt in Klassenansicht und PDF", T.hide),
    drop("Anordnen", () => [["Ganz nach vorn", () => T.order("front")], ["Eine Ebene nach vorn", () => T.order("up")], ["Eine Ebene nach hinten", () => T.order("down")], ["Ganz nach hinten", () => T.order("back")], "-", list.length > 1 && !all && ["Gruppieren", T.group], list.some((t) => t.group) && ["Gruppe lösen", T.ungroup], list.length > 1 && ["Ausrichten", T.arrangements.map((n) => [n, () => T.arrange(n)])], ["Ebene", T.layers().map((n) => [n, () => T.changeItems(T.selected(), (t) => ({ ...t, layer: n })), { checked: list.every((t) => (t.layer ?? "Notizen") === n) }])]]),
    btn("trash", "Löschen", T.removeSelected, { cls: "danger" })));
}
function drawChip() {
  const l = state.book ? S.tree(state.book).treePages() : [], i = l.indexOf(state.page), chip = $(".chip");
  if (!chip) return; // Another tab took over.
  chip.hidden = !T.current();
  chip.children[1].textContent = Math.round(V.view.z * 100) + " %";
  chip.children[2].disabled = i <= 0;
  chip.children[3].textContent = `${i + 1} / ${l.length}`;
  chip.children[4].disabled = i >= l.length - 1;
}

// MARK: Timer

let ends = 0, ticking;
const timerMenu = (a) => menu(a, ["Unterrichtstimer", ...[1, 3, 5, 10, 15].map((m) => [m === 1 ? "1 Minute" : m + " Minuten", () => runTimer(m)]), ends > 0 && ["Timer beenden", () => runTimer(0)]]);
function runTimer(m) {
  clearInterval(ticking);
  ends = m ? Date.now() + m * 60000 : 0;
  const box = $(".timer"), tick = () => {
    const left = Math.max(0, Math.ceil((ends - Date.now()) / 1000));
    box.hidden = !ends;
    box.lastChild.textContent = `${String(Math.floor(left / 60)).padStart(2, "0")}:${String(left % 60).padStart(2, "0")}`;
    box.classList.toggle("over", !left);
    if (!left) clearInterval(ticking);
  };
  tick();
  if (m) ticking = setInterval(tick, 250);
}
export const clip = (cut) => {
  const text = T.copy(cut);
  if (text) navigator.clipboard?.writeText(text).catch(() => {});
  else toast("Wähle zuerst etwas aus.");
};

// MARK: Everything together

export function draw() {
  document.body.classList.toggle("focus", board.focus || board.privacy);
  document.body.classList.toggle("class", board.privacy);
  board.editor?.check();
  for (const id of selection) if (!T.current()?.items.some((t) => t.id === id)) selection.delete(id);
  if (state.page && !S.page(state.page)) {
    const next = state.book && S.entries.get(state.book)?.body ? state.book : S.library()[0];
    state.page = state.book = null;
    if (next) return openBook(next);
  }
  drawTop();
  drawTools();
  drawRail();
  drawSide();
  drawFloat();
  drawChip();
  const box = $(".studio");
  box.hidden = !studioOpen || board.focus || board.privacy;
  if (!box.hidden && !(box.contains(document.activeElement) && document.activeElement.type === "range" && document.activeElement.matches(":active"))) {
    const top = box.scrollTop;
    box.replaceChildren(...studio(toggleStudio).flat(9).filter(Boolean));
    box.scrollTop = top;
  }
  const reason = T.current() && !board.privacy && S.lock(state.page), note = $(".locked");
  note.hidden = !reason;
  note.textContent = reason || "";
  $(".empty").hidden = !!T.current();
  $(".leave").hidden = !(board.focus || board.privacy);
  $(".leave .dark").hidden = !board.privacy;
  $(".blackout").hidden = !board.dark;
  V.redraw();
}
export function build() {
  board.formula = editFormula;
  $(".menu-side").replaceWith(btn("side", "Spalte ein- oder ausklappen", () => T.set({ side: !board.side })));
  $(".starfilter").replaceWith(btn("star", "Nur Favoriten", () => ((starOnly = !starOnly), T.refresh()), { cls: "starfilter" }));
  $(".find").addEventListener("input", (e) => ((query = e.target.value), T.refresh()));
  $(".bookfind").addEventListener("input", (e) => ((bookQuery = e.target.value), T.refresh()));
  $(".directory header").append(btn("close", "Heftauswahl schließen", () => ((directory = false), T.refresh())));
  $(".directory footer").append(btn("plus", "Neues Heft", newBook, { text: "Neues Heft" }), btn("sync", "Konto und Abgleich", () => P.account(signOut), { text: "Abgleich …" }), btn("archive", "Archiv", P.openArchive, { text: "Archiv …" }));
  $(".outline footer").append(btn("cards", "Lernkarten", P.study, { text: "Lernkarten" }), h("div", { class: "split" }, btn("plus", "Neue Seite", () => newPage(), { text: "Neue Seite" }), btn("down", "Papier der neuen Seite", (e) => menu(e.currentTarget, ["Neue Seite", ...["Endlos", "A4 Hoch", "A4 Quer"].map((n) => [n, () => newPage(place(), { paper: n })]), "-", ["Neuer Abschnitt", () => add("Abschnitt", holder())], ["Neuer Ordner", () => add("Ordner", holder())]]))));
  const zoom = say("100 %", { title: "Auf 100 % · lange drücken für die ganze Seite", "aria-label": "Zoom", onclick: () => (Date.now() - held > 500 && held ? V.fit() : V.zoomTo(1)), onpointerdown: () => (held = Date.now()) });
  let held = 0;
  $(".chip").append(btn("center", "Ansicht zentrieren", V.standard, { cls: "center" }), zoom, btn("left", "Vorige Seite", () => neighbor(-1)), h("span", {}), btn("right", "Nächste Seite", () => neighbor(1)));
  $(".saved").addEventListener("click", () => P.account(signOut));
  $(".path").addEventListener("click", () => T.current() && S.mayWrite() && (T.set({ side: true }), (renaming = state.page), (directory = false), T.refresh()));
  $(".veil").addEventListener("click", () => T.set({ side: false }));
  $(".empty").append(say("Neue Seite", { class: "main", onclick: () => newPage() }));
  $(".timer").append(btn("close", "Timer beenden", () => runTimer(0)), h("b", {}));
  $(".leave").append(btn("left", "Vorige Seite", () => neighbor(-1)), btn("right", "Nächste Seite", () => neighbor(1)), btn("laser", "Laser", () => ((board.tool = board.tool === "Laser" ? "Hand" : "Laser"), T.refresh())), btn("sun", "Abdunkeln oder einblenden", () => ((board.dark = !board.dark), T.refresh()), { cls: "dark" }), say("Beenden", { onclick: () => (board.privacy ? privacy(false) : focus()) }));
  $(".blackout").addEventListener("click", () => ((board.dark = false), T.refresh()));
  V.hooks.moved = () => {
    drawChip();
    board.editor?.locate();
  };
  theme();
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", theme);
  $(".tree").addEventListener("scroll", paintThumbs, { passive: true });
}
