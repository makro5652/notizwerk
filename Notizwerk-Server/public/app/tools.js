// Tools, selection and everything that changes the objects of the open page.
import { change, editPage, entries, learn, page, lock, names, rename, state, tree, uid, undo as step } from "./store.js";
import { around, hull, isStroke, isText, make, middle, molecule, shape, shifted, sizes, visible } from "./geo.js";
import { toast } from "./dom.js";

export const pens = {
  Füller: ["Stift", { color: "000000", width: 2.5, smooth: 35, pressure: true, nib: "fountain" }, "pen"],
  Kugelschreiber: ["Stift", { color: "000000", width: 1.4, smooth: 18, pressure: false, nib: "ball" }, "ball"],
  Bleistift: ["Stift", { color: "515968", width: 1.7, smooth: 8, pressure: true, nib: "pencil" }, "ball"],
  Pinsel: ["Stift", { color: "00877A", width: 5.2, smooth: 52, pressure: true, nib: "brush" }, "brush"],
  Korrekturstift: ["Stift", { color: "D33548", width: 2.2, smooth: 26, pressure: false, nib: "ball" }, "pen"],
  Filzstift: ["Marker", { color: "7743B6", width: 1.9, smooth: 22, pressure: false, nib: "felt" }, "felt"],
  Textmarker: ["Textmarker", { color: "FFCF12", width: 3.3, smooth: 12, pressure: false, nib: "marker" }, "marker"],
};
export const penInk = (name) => ({ end: "00A991", gradient: false, enabled: true, presetTool: pens[name][0], ...pens[name][1] });
export const slot = (tool) => (tool === "Marker" || tool === "Textmarker" ? tool : "Stift");

const saved = JSON.parse(localStorage.getItem("notizwerk-app") ?? "{}");
export const board = {
  tool: "Auswahl", tab: "Zeichnen", layer: "Notizen", erase: "Alles", mirror: "Aus", snap: false, recognize: false, warp: 44, side: true, previews: true, theme: "",
  paper: "Endlos", grid: "Punkte", headings: true, penOnly: false, open: {}, pins: [], recent: [], last: {},
  text: { size: 22, face: "System", color: "000000", bold: false, italic: false, underline: false },
  ...saved,
  inks: { Stift: penInk("Füller"), Marker: penInk("Filzstift"), Textmarker: penInk("Textmarker"), ...saved.inks },
  privacy: false, focus: false, recording: null, editor: null, playing: null,
};
if (["Laser", "Pipette", "Fläche füllen", "Verformen", "Druckrahmen", "Platz einfügen"].includes(board.tool)) board.tool = "Auswahl";
const temporary = ["privacy", "focus", "recording", "editor", "playing"];
export const keepPrefs = () => localStorage.setItem("notizwerk-app", JSON.stringify(Object.fromEntries(Object.entries(board).filter(([k]) => !temporary.includes(k)))));

let hear = () => {}, planned;
export const onRefresh = (f) => (hear = f);
export function refresh() {
  planned ??= requestAnimationFrame(() => {
    planned = null;
    hear();
  });
}
export const selection = new Set();
export const current = () => (state.page ? page(state.page) : null);
export const locked = () => (!current() ? "Keine Seite offen." : board.privacy ? "In der Klassenansicht wird nicht geschrieben." : lock(state.page));
export const seen = (p, t) => visible(p, t) && !(board.privacy && t.hidden);
export const free = (p, t) => seen(p, t) && !t.locked;
export const selected = () => current()?.items.filter((t) => selection.has(t.id)) ?? [];
export const select = (ids) => {
  selection.clear();
  for (const id of ids) selection.add(id);
  refresh();
};
// Whole groups are always selected together.
export function grouped(items) {
  const groups = new Set(items.map((t) => t.group).filter(Boolean)), p = current();
  return p.items.filter((t) => items.includes(t) || (t.group && groups.has(t.group) && free(p, t))).map((t) => t.id);
}
export function set(values) {
  Object.assign(board, values);
  keepPrefs();
  refresh();
}
export const finishEdit = () => board.editor?.done();
export function tool(name) {
  finishEdit();
  if (name !== "Auswahl") selection.clear();
  if (!["Pipette"].includes(name)) set({ tool: name });
  else set({ before: board.tool, tool: name });
}
export const ink = () => board.inks[slot(board.tool)];
export function setInk(values) {
  board.inks = { ...board.inks, [slot(board.tool)]: { ...ink(), ...values } };
  if (selection.size) changeItems(selected(), (t) => ({ ...t, ink: { ...t.ink, ...("color" in values ? { color: values.color } : {}), ...("width" in values && !isText(t) ? { width: values.width * factor(t.kind) } : {}) }, ...(isText(t) && t.rich ? recolored(t, values) : {}) }), true);
  set({});
}
let recolored = () => ({});
export const onRecolor = (f) => (recolored = f);
export const factor = (kind) => (kind === "Textmarker" ? 5 : kind === "Marker" ? 2.5 : 1);
export const usePen = (name) => {
  finishEdit();
  selection.clear();
  board.inks = { ...board.inks, [pens[name][0]]: penInk(name) };
  set({ tool: pens[name][0], pen: name });
};

// MARK: Changing the page

export function edit(f, join) {
  const reason = locked();
  if (reason) {
    toast(reason);
    return false;
  }
  editPage(state.page, (p) => f(p), join);
  refresh();
  return true;
}
export const items = (f, join) => edit((p) => ({ ...p, items: f(p.items) }), join);
export function changeItems(list, f, join) {
  const ids = new Set(list.map((t) => t.id));
  return ids.size > 0 && items((all) => all.map((t) => (ids.has(t.id) ? f(t) : t)), join);
}
// During a recording every new object remembers its time.
export const fresh = (t) => {
  const { role, recordingID, second, ...rest } = t;
  return { ...rest, layer: board.layer, ...(board.recording?.page === state.page ? { recordingID: board.recording.name, second: (Date.now() - board.recording.start) / 1000 } : {}) };
};
export function add(list, { choose = true, join } = {}) {
  const ready = list.map(fresh);
  const done = edit((p) => ({ ...p, ...(p.off?.includes(board.layer) ? { off: p.off.filter((x) => x !== board.layer) } : {}), items: [...p.items, ...ready] }), join);
  if (done && choose) {
    tool("Auswahl");
    select(ready.map((t) => t.id));
  }
  return done ? ready : null;
}
export function removeSelected() {
  if (selection.size && items((all) => all.filter((t) => !selection.has(t.id)))) select([]);
}
export function duplicate(list = selected(), d = 14) {
  add(clones(list).map((t) => shifted(t, d, d)));
}
export function clones(list) {
  const groups = new Map();
  return list.map((t) => ({
    ...t, id: uid(), ...(t.group ? { group: groups.get(t.group) ?? (groups.set(t.group, uid()), groups.get(t.group)) } : {}),
    ...(t.marks ? { marks: Object.fromEntries(Object.entries(t.marks).map(([k, l]) => [k, l.map((m) => ({ ...m, id: uid() }))])) } : {}),
  }));
}
export function nudge(dx, dy) {
  changeItems(selected(), (t) => shifted(t, dx, dy), nudge.last === state.page && Date.now() - nudge.at < 700);
  Object.assign(nudge, { last: state.page, at: Date.now() });
}
export function turn(by) {
  const c = hull(selected()), at = [c[0] + c[2] / 2, c[1] + c[3] / 2];
  changeItems(selected(), (t) => around(t, at, by));
}
export function flip(vertical) {
  const c = hull(selected()), at = [c[0] + c[2] / 2, c[1] + c[3] / 2];
  changeItems(selected(), (t) => {
    const [x, y] = middle(t), n = shifted(t, vertical ? 0 : 2 * (at[0] - x), vertical ? 2 * (at[1] - y) : 0);
    return { ...n, angle: -(t.angle ?? 0), ...(vertical ? { sy: -(t.sy ?? 1) } : { sx: -(t.sx ?? 1) }) };
  });
}
export const straighten = () => changeItems(selected(), ({ angle, sx, sy, ...t }) => t);
export const group = () => {
  const id = uid();
  changeItems(selected(), (t) => ({ ...t, group: id }));
};
export const ungroup = () => changeItems(selected(), ({ group: _, ...t }) => t);
export const lockItems = () => {
  if (changeItems(selected(), (t) => ({ ...t, locked: true }))) select([]);
};
export function unlockAll() {
  // The sheet of a PDF stays where it is.
  const list = current()?.items.filter((t) => t.locked && t.kind !== "PDF") ?? [];
  if (list.length) changeItems(list, (t) => ({ ...t, locked: false }));
  toast(list.length ? `${list.length} ${list.length === 1 ? "Objekt" : "Objekte"} entsperrt` : "Nichts gesperrt.");
}
export function hide() {
  const all = selected().every((t) => t.hidden);
  changeItems(selected(), (t) => ({ ...t, hidden: !all }));
}
export function order(where) {
  items((all) => {
    const mine = all.filter((t) => selection.has(t.id)), rest = all.filter((t) => !selection.has(t.id));
    if (where === "front") return [...rest, ...mine];
    if (where === "back") {
      // Not behind the locked sheet of a PDF.
      const n = rest.findIndex((t) => !t.locked);
      return n < 0 ? [...rest, ...mine] : [...rest.slice(0, n), ...mine, ...rest.slice(n)];
    }
    const list = [...all], up = where === "up";
    for (let k = 0; k < list.length; k++) {
      const i = up ? list.length - 1 - k : k, j = up ? i + 1 : i - 1;
      if (list[j] && selection.has(list[i].id) && !selection.has(list[j].id)) [list[i], list[j]] = [list[j], list[i]];
    }
    return list;
  });
}
export const arrangements = ["Links", "Horizontal zentrieren", "Rechts", "Oben", "Vertikal zentrieren", "Unten", "Horizontal verteilen", "Vertikal verteilen"];
export function arrange(how) {
  // A group moves as one.
  const units = [...Map.groupBy(selected(), (t) => t.group ?? t.id).values()].map((l) => ({ l, b: hull(l) }));
  if (units.length < 2) return toast("Wähle mindestens zwei Objekte aus.");
  const all = hull(selected()), k = /^(Links|Horizontal|Rechts)/.test(how) ? 0 : 1, moves = new Map();
  if (how.endsWith("verteilen")) {
    units.sort((a, b) => a.b[k] - b.b[k]);
    const gap = (all[k + 2] - units.reduce((s, u) => s + u.b[k + 2], 0)) / (units.length - 1);
    let at = all[k];
    for (const u of units) {
      for (const t of u.l) moves.set(t.id, at - u.b[k]);
      at += u.b[k + 2] + gap;
    }
  } else
    for (const { l, b } of units) {
      const part = how.endsWith("zentrieren") ? 0.5 : how === "Rechts" || how === "Unten" ? 1 : 0;
      for (const t of l) moves.set(t.id, all[k] + (all[k + 2] - b[k + 2]) * part - b[k]);
    }
  changeItems(selected(), (t) => shifted(t, k ? 0 : moves.get(t.id), k ? moves.get(t.id) : 0));
}
export const types = { Handschrift: ["Stift", "Marker"], Textmarker: ["Textmarker"], Formen: ["Rechteck", "Ellipse", "Linie", "Pfeil"], Bilder: ["Bild"], Text: ["Text"], Audio: ["Audio"], Tabellen: ["Tabelle"] };
export const erasable = (t) =>
  board.erase === "Teilstück" ? isStroke(t) : board.erase === "Alles" ? ["Stift", "Textmarker", "Marker", "Rechteck", "Ellipse", "Linie", "Pfeil"].includes(t.kind) : types[board.erase]?.includes(t.kind);
export function clearType(type, all) {
  let n = 0;
  const list = [];
  for (const id of all ? tree(state.book).treePages() : [state.page]) {
    if (lock(id)) continue;
    const p = page(id), left = p.items.filter((t) => t.locked || !types[type].includes(t.kind));
    n += p.items.length - left.length;
    if (left.length < p.items.length) list.push([id, "page", { ...entries.get(id).body, page: { ...p, items: left } }]);
  }
  if (!n) return toast("Nichts zu entfernen · " + type);
  selection.clear();
  change(state.book, list);
  toast(`${type} · ${n} ${n === 1 ? "Objekt" : "Objekte"} entfernt`, "Widerrufen", () => undo());
}
export let go = () => {};
export const onGo = (f) => (go = f);
export function undo(redo) {
  finishEdit();
  const pages = step(redo);
  selection.clear();
  if (pages?.length && !pages.includes(state.page)) go(pages[0]);
  refresh();
}

// MARK: Layers

export const layers = () => [...new Set([...(current()?.items ?? []).map((t) => t.layer ?? "Notizen"), "Material", "Notizen", "Lösungen", board.layer])].sort((a, b) => a.localeCompare(b, "de"));
export function toggleLayer(name) {
  selection.clear();
  edit((p) => {
    const off = p.off?.includes(name) ? p.off.filter((x) => x !== name) : [...(p.off ?? []), name];
    if (off.includes(board.layer)) set({ layer: layers().find((l) => !off.includes(l)) ?? "Neue Notizen" });
    return { ...p, off };
  });
}

// MARK: Clipboard

let clip = [];
export function copy(cut) {
  if (!selection.size) return false;
  clip = structuredClone(selected());
  // Between tabs and as text for other programs.
  localStorage.setItem("notizwerk-ablage", JSON.stringify({ items: clip, names: clip.flatMap((t) => (names.has(t.asset) ? [[t.asset, names.get(t.asset)]] : [])) }));
  if (cut) removeSelected();
  return clipText();
}
export const clipText = () => {
  try {
    return JSON.parse(localStorage.getItem("notizwerk-ablage")).items.filter((t) => t.value).map((t) => t.value).join("\n") || "Notizwerk";
  } catch {
    return null;
  }
};
export function pasteItems(at) {
  let list = clip;
  try {
    const c = JSON.parse(localStorage.getItem("notizwerk-ablage"));
    for (const [n, hash] of c.names) if (!names.has(n)) learn(n, hash);
    list = c.items;
  } catch {}
  if (!list.length) return false;
  const b = hull(list), [x, y] = at ?? [b[0] + b[2] / 2 + 14, b[1] + b[3] / 2 + 14];
  add(clones(list).map((t) => shifted({ ...t, locked: false }, x - b[0] - b[2] / 2, y - b[1] - b[3] / 2)));
  return true;
}

// MARK: New pages

export const dateText = (now = new Date()) => {
  const f = (o) => now.toLocaleDateString("de-DE", o);
  return `${f({ weekday: "long" })}, ${now.getDate()}. ${f({ month: "long" })} ${now.getFullYear()}`;
};
export function sheetFor(node, { name, paper = board.paper, grid = board.grid, tint } = {}) {
  const width = paper === "Endlos" ? 700 : sizes[paper][0] - 80, date = dateText();
  return {
    id: uid(), book: "", name: name || date, node: node?.toUpperCase(), paper, grid, ...(tint ? { tint } : {}),
    items: !board.headings ? [] : [
      make("Text", [[40, 30], [width, 17]], { ink: { width: 12 }, role: "title", bold: true, textWidth: width, value: name ?? "" }),
      make("Text", [[40, 55], [Math.min(width, 240), 11]], { ink: { width: 9, color: "5F6875" }, role: "date", value: date }),
    ],
  };
}
export const titleOf = (p) => p.items.find((t) => t.role === "title");
// The date moves out of the way of a long title.
export function dateBelow(list) {
  const t = list.find((x) => x.role === "title");
  return list.map((d) => {
    if (d.role !== "date" || !t) return d;
    const low_ = t.box[0][1] + t.box[1][1], y = d.box[0][1];
    return y < low_ + 8 && y + d.box[1][1] > t.box[0][1] ? { ...d, box: [[d.box[0][0], low_ + 8], d.box[1]] } : d;
  });
}
export function renamePage(id, name, measure) {
  rename(id, name, (p) => {
    const t = titleOf(p);
    if (!t || t.value === name) return p;
    const { rich, ...plain } = t;
    return { ...p, items: dateBelow(p.items.map((x) => (x === t ? measure({ ...plain, value: name }) : x))) };
  });
}

// MARK: Shapes put on the sheet by a button

export const shapeInk = () => {
  const { tip, nib, presetTool, texture, taper, spacing, pressure, ...plain } = board.inks.Stift;
  return plain;
};
export function place(name, at) {
  const k = shapeInk(), group_ = uid();
  if (["Raute", "Parallelogramm", "Koordinatensystem"].includes(name)) {
    const l = shape(name, at, k);
    return add(l.length > 1 ? l.map((t) => ({ ...t, group: group_ })) : l);
  }
  add(molecule(name, at, k));
}
