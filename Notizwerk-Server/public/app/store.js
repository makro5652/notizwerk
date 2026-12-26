// Notebooks of the signed-in person: a copy in the browser, kept in step with the server.
// A page is the JSON of the app. What this code does not know stays in it untouched.
export const low = (id) => String(id ?? "").toLowerCase();
export const uid = () => crypto.randomUUID().toUpperCase();

export async function api(op, data) {
  const r = await fetch("/api", {
    method: "POST",
    headers: { "X-Notizwerk": "1", "Content-Type": "application/json" },
    body: stringify({ op, api: 2, ...data }),
  }).catch(() => {
    throw Error("Keine Verbindung zum Server.");
  });
  const v = await r.json().catch(() => ({ error: "Der Server antwortet gerade nicht." }));
  if (!r.ok) throw Object.assign(Error(v.error), { status: r.status, code: v.code });
  return v;
}
// The app cannot read a page in which a number is missing.
const stringify = (x) => JSON.stringify(x, (_, v) => (typeof v === "number" && !Number.isFinite(v) ? 0 : v));
const hex = (buffer) => [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
const sha = async (data) => hex(await crypto.subtle.digest("SHA-256", data));

// MARK: Database of this browser, one for each account

let db;
const stores = ["books", "entries", "files", "names", "trash", "own"];
const wait = (r) => new Promise((ok, no) => ((r.onsuccess = () => ok(r.result)), (r.onerror = () => no(r.error))));
function open(name) {
  const r = indexedDB.open(name, 1);
  r.onupgradeneeded = () => stores.forEach((s) => r.result.createObjectStore(s));
  return wait(r);
}
function write(d, name, f) {
  return new Promise((ok, no) => {
    const t = d.transaction(name, "readwrite", { durability: "strict" });
    f(t.objectStore(name));
    t.oncomplete = () => ok();
    t.onerror = t.onabort = () => no(t.error);
  });
}
const read = (name, key) => (db ? wait(db.transaction(name).objectStore(name).get(key)) : Promise.resolve());
const rows = (name) => (db ? wait(db.transaction(name).objectStore(name).getAll()) : Promise.resolve([]));
const put = (name, key, value) => (db ? write(db, name, (s) => s.put(value, key)) : Promise.resolve());
const drop = (name, key) => (db ? write(db, name, (s) => s.delete(key)) : Promise.resolve());

// Leaves nothing of a person on a shared computer but what is not on the server yet.
async function forget(name) {
  const d = await open(name);
  const [entries, trash] = await Promise.all(["entries", "trash"].map((s) => wait(d.transaction(s).objectStore(s).getAll())));
  if (entries.some(dirty) || trash.length) {
    await write(d, "entries", (s) => entries.filter((e) => !dirty(e)).forEach((e) => s.delete(e.id)));
    await write(d, "books", (s) => s.clear());
    d.close();
  } else {
    d.close();
    indexedDB.deleteDatabase(name);
  }
}
export async function forgetOthers(me) {
  for (const { name } of (await indexedDB.databases?.().catch(() => [])) ?? [])
    if (name.startsWith("notizwerk-") && name !== "notizwerk-" + me) await forget(name).catch(() => {});
}

// MARK: State

export const state = { user: null, license: null, status: "", failed: null, warning: "" };
export const books = new Map(); // id -> {id, born, cursor, title}
export const entries = new Map(); // id -> {id, book, kind, rev, base, body, files}
export const names = new Map(); // file name -> content hash
let trees = new Map(), hear = () => {}, account = "";
export const onChange = (f) => (hear = f);
function dirty(e) {
  return e.body !== e.base && !(e.body === null && !e.rev) && !same(e.body, e.base);
}
export const unsaved = () => [...entries.values()].some((e) => e.changed);
export const can = (feature) => !state.license || state.license.features.includes(feature);
export const page = (id) => entries.get(id)?.body?.page ?? null;
export const mayWrite = () => can("webapp");
// Why a page can only be looked at, or null.
export function lock(id) {
  const e = entries.get(id);
  if (!mayWrite()) return "Mit diesem Tarif lassen sich Hefte im Browser nur ansehen.";
  if (e?.body?.v > 1) return "Diese Seite wurde mit einer neueren App geschrieben und lässt sich hier nur ansehen.";
  if (e?.body?.page?.assignment || e?.body?.page?.course) return "Aufgaben lassen sich hier nur ansehen.";
  return null;
}

export async function start(user, license) {
  Object.assign(state, { user, license });
  account = user.id;
  try {
    db = await open("notizwerk-" + account);
    // Another window that upgrades or deletes must not hang.
    db.onversionchange = () => db.close();
    for (const b of await rows("books")) books.set(b.id, b);
    for (const e of await rows("entries")) {
      // Structured clones lose the identity that says "not changed".
      if (!dirty(e)) e.body = e.base;
      e.changed = dirty(e);
      entries.set(e.id, e);
      for (const f of e.files) names.set(f.name, f.hash);
    }
    for (const id of books.keys()) orders.set(id, await orderID(id));
    for (const n of await rows("names")) names.set(n.name, n.hash);
    for (const t of await rows("trash"))
      if (t.kind === "Heft" && t.at < Date.now() - 30 * 864e5) await drop("trash", t.id);
  } catch {
    db = null;
    state.warning = "Dieser Browser speichert keine Entwürfe. Bitte das Fenster erst schließen, wenn alles gesichert ist.";
  }
  // Without their book nothing of it can be shown.
  for (const e of entries.values()) if (!books.has(e.book) && !e.changed) entries.delete(e.id);
}

// MARK: Tree of a notebook

export function tree(book) {
  let t = trees.get(book);
  if (t) return t;
  const list = [...entries.values()].filter((e) => e.book === book && e.body);
  const root = entries.get(book)?.body?.node;
  const order = list.find((e) => e.kind === "order")?.body.order ?? [];
  const rank = new Map(order.map((id, i) => [low(id), i]));
  const by = (a, b) => (rank.get(a) ?? 1e9) - (rank.get(b) ?? 1e9);
  const nodes = new Map(list.filter((e) => e.kind === "node" && e.body.node).map((e) => [e.id, { ...e.body.node, id: e.id, parent: low(e.body.node.parent), color: e.body.color }]));
  const top = nodes.get(book);
  if (top) top.parent = "";
  // Missing parents and rings lead to the notebook itself.
  for (const n of nodes.values()) {
    if (n.id === book) continue;
    if (!nodes.has(n.parent)) n.parent = book;
    const seen = new Set([n.id]);
    for (let p = n.parent; p && p !== book; p = nodes.get(p)?.parent) {
      if (seen.has(p)) {
        n.parent = book;
        break;
      }
      seen.add(p);
    }
  }
  const children = Map.groupBy([...nodes.keys()].filter((id) => id !== book).sort(by), (id) => nodes.get(id).parent);
  const pages = Map.groupBy(
    list.filter((e) => e.kind === "page" && e.body.page).map((e) => e.id).sort(by),
    (id) => (nodes.has(low(page(id).node)) ? low(page(id).node) : book),
  );
  const branch = (id) => [id, ...(children.get(id) ?? []).flatMap(branch)];
  const all = top ? branch(book) : [];
  t = {
    root, nodes, branch, order: [...all, ...all.flatMap((id) => pages.get(id) ?? [])],
    children: (id) => children.get(id) ?? [],
    pages: (id) => pages.get(id) ?? [],
    treePages: (id = book) => branch(id).flatMap((n) => pages.get(n) ?? []),
    chain(id) {
      const path = [];
      for (let n = nodes.get(id); n; n = nodes.get(n.parent)) path.unshift(n);
      return path;
    },
  };
  trees.set(book, t);
  return t;
}
export const library = () =>
  [...books.keys()].filter((id) => entries.get(id)?.body?.node).sort((a, b) => title(a).localeCompare(title(b), "de"));
export const title = (id) => entries.get(id)?.body?.node?.title ?? entries.get(id)?.body?.page?.name ?? "";
const palette = ["6852C9", "167C78", "BC4D65", "346DB8", "A0621B", "7B4598", "34734C", "3B6582"];
export const colorOf = (id) =>
  entries.get(id)?.body?.color ?? palette[[...id.toUpperCase()].reduce((h, c) => (h * 31 + c.charCodeAt(0)) % palette.length, 0)];
export const cards = (book) => [...entries.values()].filter((e) => e.book === book && e.kind === "card" && e.body);

// MARK: Changes, with undo

export const past = [], future = [];
function set(book, id, kind, body) {
  let e = entries.get(id);
  if (!e) entries.set(id, (e = { id, book, kind, rev: 0, base: null, body: null, files: [] }));
  e.book = book;
  e.body = body;
  e.changed = dirty(e);
  keep(e);
}
// bodies: [id, kind, new content or null]. With `join` it belongs to the step before.
export function change(book, bodies, join) {
  const step = [];
  if (!mayWrite()) return hear(null, "Mit diesem Tarif lassen sich Hefte im Browser nur ansehen.");
  for (const [id, kind, body] of bodies) {
    const old = entries.get(id), before = old?.body ?? null, home = old?.body ? old.book : book;
    if (before === body || before?.v > 1) continue;
    step.push({ book: home, id, kind, before, after: body });
    set(home, id, kind, body);
  }
  // The list the app would write: every container before its contents.
  for (const s of step)
    if (s.kind === "order" && s.after) {
      trees = new Map();
      s.after = { ...s.after, order: tree(s.book).order.map((x) => x.toUpperCase()) };
      set(s.book, s.id, s.kind, s.after);
    }
  if (!step.length) return;
  const last = join && past.at(-1);
  if (last)
    for (const s of step) {
      const old = last.find((x) => x.id === s.id);
      if (old) old.after = s.after;
      else last.push(s);
    }
  else past.push(step);
  if (past.length > 60) past.shift();
  future.length = 0;
  touched();
}
// Undoing is a new change. What came from other devices in the meantime stays.
export function undo(redo) {
  const [from, to] = redo ? [future, past] : [past, future];
  const step = from.pop();
  if (!step) return null;
  const back = [];
  for (const s of step) {
    if (!books.has(s.book)) continue;
    const now = entries.get(s.id)?.body ?? null;
    let next = s.before;
    if (now !== s.after && !same(now, s.after)) {
      if (!now) continue;
      if (!s.after) next = now;
      else if (s.before) next = combine(s.after, s.before, now, s.kind).body;
      else bin({ id: s.id, kind: "Seite", title: title(s.id), book: s.book, entries: [{ id: s.id, kind: s.kind, body: now }] });
    }
    back.push({ ...s, before: now, after: next });
    set(s.book, s.id, s.kind, next);
  }
  to.push(back);
  touched();
  return step.filter((s) => s.kind === "page" && page(s.id)).map((s) => s.id);
}
export const editPage = (id, f, join) => {
  const e = entries.get(id);
  const next = f(e.body.page);
  if (next && next !== e.body.page) change(e.book, [[id, "page", { ...e.body, page: next }]], join);
};
function touched() {
  trees = new Map();
  clearTimeout(timer);
  if (state.failed?.code !== "license") timer = setTimeout(sync, 1200);
  state.status = "Sichere …";
  hear();
}

// Every change goes to the browser's database first, the server follows.
const waiting = new Set(), learned = [];
let saver;
// Which content belongs to a file name. Also needed when the page lies in the archive.
export function learn(name, hash) {
  if (names.get(name) === hash) return;
  names.set(name, hash);
  learned.push({ name, hash });
  saver ??= setTimeout(flush, 250);
}
function keep(e) {
  waiting.add(e);
  saver ??= setTimeout(flush, 250);
}
export async function flush() {
  clearTimeout(saver);
  saver = null;
  if (!db) return waiting.clear();
  if (learned.length) {
    const list = learned.splice(0);
    await write(db, "names", (s) => list.forEach((n) => s.put(n, n.name))).catch(() => learned.push(...list));
  }
  if (!waiting.size) return;
  const list = [...waiting];
  waiting.clear();
  try {
    await write(db, "entries", (s) => list.forEach((e) => (entries.get(e.id) === e ? s.put(e, e.id) : s.delete(e.id))));
    if (state.warning) state.warning = "";
  } catch {
    list.forEach((e) => waiting.add(e));
    state.warning = "Der Speicher dieses Browsers ist voll. Bitte das Fenster erst schließen, wenn alles gesichert ist.";
    hear();
  }
}

// MARK: Order, new things, moving

export async function orderID(book) {
  const h = (await sha(new TextEncoder().encode("Reihenfolge|" + book.toUpperCase()))).slice(0, 32);
  return h.replace(/^(.{8})(.{4})(.{4})(.{4})/, "$1-$2-$3-$4-");
}
const orders = new Map();
// The list with `ids` in front of `before`, or behind `after`, or at the end.
function sorted(book, ids, { before, after } = {}) {
  const old = entries.get(orders.get(book))?.body;
  const list = tree(book).order.filter((id) => !ids.includes(id));
  const at = before ? list.indexOf(before) : after ? list.indexOf(after) + 1 : list.length;
  list.splice(at < 0 ? list.length : at, 0, ...ids);
  return [orders.get(book), "order", { ...(old ?? { v: 1 }), order: list.map((x) => x.toUpperCase()) }];
}
const node = (id, parent, kind, name) => ({
  v: 1, node: { id: id.toUpperCase(), kind, title: name, ...(parent ? { parent: parent.toUpperCase() } : {}) },
});
export function addPage(sheet, after) {
  const { book } = state, id = low(sheet.id);
  change(book, [[id, "page", { v: 1, page: sheet }], sorted(book, [id], { after })]);
  return id;
}
export function addPages(sheets, after) {
  const ids = sheets.map((s) => low(s.id));
  change(state.book, [...sheets.map((s, i) => [ids[i], "page", { v: 1, page: s }]), sorted(state.book, ids, { after })]);
  return ids;
}
export function addNode(kind, name, parent, sheet) {
  const { book } = state, id = low(uid());
  const list = [[id, "node", node(id, parent, kind, name)]];
  if (sheet) list.push([low(sheet.id), "page", { v: 1, page: { ...sheet, node: id.toUpperCase() } }]);
  change(book, [...list, sorted(book, list.map((x) => x[0]))]);
  return id;
}
// Counts for the license, so the server is asked first.
export async function addBook(name, sheet) {
  const id = low(uid());
  await openBook(id, name);
  const first = low(sheet.id);
  const list = [
    [id, "node", node(id, null, "Heft", name)],
    [first, "page", { v: 1, page: { ...sheet, node: id.toUpperCase() } }],
    [orders.get(id), "order", { v: 1, order: [id, first].map((x) => x.toUpperCase()) }],
  ];
  for (const [e, kind, body] of list) set(id, e, kind, body);
  touched();
  return id;
}
async function openBook(id, name) {
  const { born } = await api("bookOn", { book: id, title: name.slice(0, 300) });
  const b = { id, born, cursor: 0, title: name };
  books.set(id, b);
  orders.set(id, await orderID(id));
  await put("books", id, b);
}
const relabel = (id, name) => {
  const link = "notizwerk://" + id.toUpperCase(), list = [];
  for (const e of entries.values())
    if (e.kind === "page" && e.id !== id && e.body?.page?.items.some((t) => t.value === link && t.label !== name))
      list.push([e.id, "page", { ...e.body, page: { ...e.body.page, items: e.body.page.items.map((t) => (t.value === link ? { ...t, label: name } : t)) } }]);
  return list;
};
export function rename(id, name, more = (p) => p) {
  const e = entries.get(id);
  const body = e.kind === "node" ? { ...e.body, node: { ...e.body.node, title: name } } : { ...e.body, page: more({ ...e.body.page, name }) };
  change(e.book, [[id, e.kind, body], ...relabel(id, name)]);
}
export const paintNode = (id, color) => {
  const e = entries.get(id);
  change(e.book, [[id, "node", { ...e.body, color }]]);
};
export function canMove(id, parent) {
  const t = tree(state.book), kind = t.nodes.get(parent)?.kind;
  if (!kind || id === state.book) return false;
  return !t.nodes.has(id) || (kind !== "Abschnitt" && !t.chain(parent).some((n) => n.id === id));
}
export function move(id, parent, before) {
  if (id === before || !canMove(id, parent)) return false;
  const e = entries.get(id), P = parent.toUpperCase();
  const body = e.kind === "node" ? { ...e.body, node: { ...e.body.node, parent: P } } : { ...e.body, page: { ...e.body.page, node: P } };
  change(state.book, [[id, e.kind, body], sorted(state.book, [id], { before })]);
  return true;
}
export function shift(id, by) {
  const t = tree(state.book), isPage = !!page(id);
  const parent = isPage ? low(page(id).node) : t.nodes.get(id).parent;
  const list = isPage ? t.pages(t.nodes.has(parent) ? parent : state.book) : t.children(parent);
  const other = list[list.indexOf(id) + by];
  if (other) change(state.book, [sorted(state.book, [id], by < 0 ? { before: other } : { after: other })]);
}
// Pages into another notebook. They keep their identity only within one.
export function movePageTo(id, book, parent) {
  const copy = { ...page(id), id: uid(), node: parent.toUpperCase() };
  change(book, [[id, "page", null], [low(copy.id), "page", { v: 1, page: copy }], sorted(book, [low(copy.id)])]);
  return low(copy.id);
}

// Copies with new identities. Links inside lead to the copies.
export function copies(ids) {
  const map = new Map(ids.map((id) => [id, uid()]));
  const swap = (id) => map.get(low(id)) ?? id;
  return ids.map((id) => {
    const { kind, body } = entries.get(id);
    if (kind === "node") {
      const { key, course, deleted, ...n } = body.node;
      return [low(map.get(id)), kind, { ...body, node: { ...n, id: map.get(id), ...(n.parent ? { parent: swap(n.parent) } : {}) } }];
    }
    const { assignment, course, ...p } = body.page;
    const items = p.items.map((t) => (t.value?.startsWith("notizwerk://") ? { ...t, value: "notizwerk://" + swap(t.value.slice(12)) } : t));
    return [low(map.get(id)), kind, { ...body, page: { ...p, id: map.get(id), ...(p.node ? { node: swap(p.node) } : {}), items } }];
  });
}
export function duplicate(id) {
  const t = tree(state.book), ids = page(id) ? [id] : [...t.branch(id), ...t.treePages(id)];
  const list = copies(ids), [first, kind, body] = list[0];
  if (kind === "node") body.node.title += " Kopie";
  else body.page.name += " Kopie";
  change(state.book, [...list, sorted(state.book, list.map((x) => x[0]), page(id) ? { after: id } : {})]);
  return list.find((x) => x[1] === "page")?.[0] ?? first;
}

// MARK: Archive of this browser

async function bin(record) {
  const r = { at: Date.now(), bookTitle: title(record.book), ...record };
  await put("trash", r.id, r);
  // The server forgets files that no page uses any more.
  for (const e of r.entries) for (const n of e.body.page ? media(e.body.page) : []) fileOf(n).catch(() => {});
}
const binPage = (id) => bin({ id, kind: "Seite", title: title(id), book: entries.get(id).book, entries: [{ id, kind: "page", body: entries.get(id).body }] });
export async function remove(id) {
  const e = entries.get(id), book = e.book;
  if (e.kind === "page") {
    await binPage(id);
    return change(book, [[id, "page", null], sorted(book, [])]);
  }
  const t = tree(book);
  const ids = id === book ? [...entries.values()].filter((x) => x.book === book && x.body).map((x) => x.id) : [...t.branch(id), ...t.treePages(id)];
  const list = ids.map((x) => entries.get(x));
  await bin({ id, kind: e.body.node.kind, title: title(id), book, entries: list.map((x) => ({ id: x.id, kind: x.kind, body: x.body })) });
  change(book, [...list.map((x) => [x.id, x.kind, null]), ...(id === book ? [] : [sorted(book, [])])]);
}
export const archive = async () => (await rows("trash")).filter((t) => !entries.get(t.id)?.body).sort((a, b) => b.at - a.at);
export const erase = (id) => drop("trash", id);
export async function restore(t) {
  let list = t.entries, { book } = t;
  if (t.kind === "Heft" && t.id === book) {
    if (!books.has(book)) {
      await openBook(book, t.title);
      await fetchAll();
    }
  } else {
    if (!entries.get(book)?.body) {
      book = state.book;
      if (!book) throw Error("Öffne zuerst ein Heft.");
    }
    // The place may be gone, then it lands in the notebook itself.
    const known = new Set([...tree(book).nodes.keys(), ...list.map((e) => e.id)]);
    list = list.map((e) => {
      const key = e.kind, at = e.kind === "node" ? "parent" : "node", x = e.body[key];
      return known.has(low(x[at])) ? e : { ...e, body: { ...e.body, [key]: { ...x, [at]: book.toUpperCase() } } };
    });
  }
  // The same identity must not live in two notebooks.
  const taken = list.some((e) => entries.has(e.id) && entries.get(e.id).book !== book);
  if (taken) {
    const map = new Map(list.map((e) => [e.id.toUpperCase(), uid()]));
    list = JSON.parse(JSON.stringify(list), (_, v) => (typeof v === "string" ? (map.get(v) ?? (map.has(v.toUpperCase()) ? low(map.get(v.toUpperCase())) : v)) : v));
  }
  change(book, [...list.map((e) => [e.id, e.kind, e.body]), ...(t.id === book ? [] : [sorted(book, list.map((e) => e.id))])]);
  await drop("trash", t.id);
  return book;
}
// Things the app also keeps on the device only: pens, templates, versions, stickers.
export const own = async (key, fallback) => (await read("own", key)) ?? fallback;
export const setOwn = (key, value) => put("own", key, value);

// MARK: Comparing and combining

export function same(a, b) {
  if (a === b) return true;
  if (!a || !b || typeof a !== "object" || typeof b !== "object" || Array.isArray(a) !== Array.isArray(b)) return false;
  const k = Object.keys(a);
  return k.length === Object.keys(b).length && k.every((x) => Object.hasOwn(b, x) && same(a[x], b[x]));
}
function fields(b, m, t) {
  const r = { ...t };
  for (const k of new Set([...Object.keys(m), ...Object.keys(t)]))
    if (b ? !same(m[k], b[k]) && same(t[k], b[k]) : t[k] === undefined) {
      if (m[k] === undefined) delete r[k];
      else r[k] = m[k];
    }
  return r;
}
// Two versions of one entry with a common origin, like SyncScan.merge of the app.
export function combine(base, mine, theirs, kind) {
  if (kind === "order") {
    const [b, m, r] = [base?.order ?? [], mine.order, [...theirs.order]];
    if (same(b, theirs.order)) return { body: mine, clash: false };
    m.forEach((id, i) => {
      if (!r.includes(id) && !b.includes(id)) r.splice(r.indexOf(m[i - 1]) + 1 || r.length, 0, id);
    });
    return { body: { ...theirs, order: r }, clash: false };
  }
  const body = fields(base, mine, theirs), [b, m, t] = [base?.[kind], mine[kind], theirs[kind]];
  if (!m || !t) return { body: theirs, clash: !!m };
  const inner = fields(b, m, t);
  let clash = false;
  if (kind === "page") {
    const table = (p) => new Map((p?.items ?? []).map((x) => [x.id, x]));
    const [bt, mt, tt] = [table(b), table(m), table(t)];
    inner.items = [];
    for (const x of t.items) {
      const before = bt.get(x.id), own = mt.get(x.id);
      if (!own) {
        // New there, or changed there after it was deleted here.
        if (!before || !same(before, x)) inner.items.push(x);
      } else if (same(own, x) || same(own, before)) inner.items.push(x);
      else if (same(x, before)) inner.items.push(own);
      else {
        clash = true;
        inner.items.push(x);
      }
    }
    for (const x of m.items) if (!tt.has(x.id) && !(bt.has(x.id) && same(bt.get(x.id), x))) inner.items.push(x);
  }
  return { body: { ...body, [kind]: inner }, clash };
}

// MARK: Server

let timer, running, again = 0, stopped = false;
// Another tab goes on. Nothing may be written from here afterwards.
export async function stop() {
  stopped = true;
  clearTimeout(timer);
  await running;
  await flush();
}
export function sync() {
  clearTimeout(timer);
  if (stopped) return Promise.resolve();
  return (running ??= round().finally(() => (running = null)));
}
async function round() {
  const before = state.failed;
  try {
    if (!can("sync")) throw Object.assign(Error("Der Abgleich ist in diesem Tarif nicht enthalten."), { code: "license" });
    for (let n = 0; n < 6; n++) {
      await fetchAll();
      if (await send(n > 1)) break;
    }
    state.failed = null;
    again = 0;
    state.status = unsaved() ? "Sichere …" : "Gesichert";
  } catch (e) {
    state.failed = e;
    state.status = unsaved() ? "Nicht gesichert" : e.status ? "Abgleich pausiert" : "Ohne Verbindung";
  }
  await flush();
  // What was written in the meantime goes at once, after an error later and later.
  // A plan that is used up does not change within seconds.
  if (state.failed) again = state.failed.code === "license" || state.failed.status === 507 ? 600 : Math.min(60, again * 2 || 4);
  clearTimeout(timer);
  // A window in the background does not ask for news.
  if (!stopped && (!document.hidden || unsaved())) timer = setTimeout(sync, (state.failed ? again : unsaved() ? 1.2 : 20) * 1000);
  hear(state.failed && state.failed.message !== before?.message ? state.failed : null);
}
async function fetchAll() {
  const { books: list } = await api("books");
  for (const b of list) {
    const old = books.get(b.id);
    if (old?.born === b.born) continue;
    // Switched off and on again somewhere: a new start on the server.
    if (old) leave(b.id);
    books.set(b.id, { id: b.id, born: b.born, cursor: 0, title: b.title });
  }
  for (const id of books.keys()) if (!orders.has(id)) orders.set(id, await orderID(id));
  let moved = false, copied = 0;
  // shortcut: 500 notebooks, the limit of the server for one call; ask in parts when somebody has more.
  for (let more = books.size > 0; more; ) {
    const d = await api("pull", { books: [...books.values()].slice(0, 500).map((b) => ({ id: b.id, since: b.cursor, born: b.born })) });
    more = d.more && d.books.some((b) => b.entries?.length);
    for (const b of d.books) {
      if (b.gone) {
        leave(b.id);
        moved = true;
        continue;
      }
      for (const row of b.entries) copied += take(b.id, row);
      books.get(b.id).cursor = b.since;
      moved ||= b.entries.length > 0;
    }
    // So does the notebook it is in.
    for (const e of [...entries.values()])
      if (e.changed && e.body?.page && !entries.get(e.book)?.body) set(e.book, e.book, "node", node(e.book, null, "Heft", books.get(e.book).title));
    if (d.books.length) await flush();
    if (db) await write(db, "books", (s) => books.forEach((b) => s.put(b, b.id)));
    if (moved) {
      trees = new Map();
      hear();
    }
  }
  if (copied)
    hear(null, copied === 1
      ? "Eine Seite wurde an zwei Geräten geändert. Dein Stand liegt als Kopie daneben"
      : copied + " Seiten wurden an zwei Geräten geändert. Dein Stand liegt jeweils als Kopie daneben");
}
// One entry from the server. Own changes always survive. Returns 1 if a copy was needed.
function take(book, row) {
  let e = entries.get(row.id);
  if (e && e.book === book && row.rev <= e.rev) return 0;
  const theirs = row.body === null ? null : JSON.parse(row.body);
  for (const f of row.files) learn(f.name, f.hash);
  if (!e || e.book !== book) entries.set(row.id, (e = { id: row.id, book, kind: row.kind, base: null, body: null, files: [] }));
  const { base, body: mine, changed } = e;
  Object.assign(e, { kind: row.kind, rev: row.rev, base: theirs, files: row.files, body: theirs });
  let copy = 0;
  if (changed && mine) {
    if (!theirs) {
      // Deleted there, but changed here: it stays.
      e.body = mine;
    } else if (theirs.v > 1) copy = 1;
    else {
      const r = combine(base, mine, theirs, e.kind);
      e.body = r.body;
      copy = r.clash ? 1 : 0;
    }
    if (copy && mine.page) {
      const { assignment, course, ...p } = mine.page, id = uid();
      set(book, low(id), "page", { ...mine, page: { ...p, id, name: p.name + " · Stand vom Browser" } });
    } else copy = 0;
  }
  if (same(e.body, e.base)) e.body = e.base;
  e.changed = dirty(e);
  keep(e);
  return copy;
}
// The notebook is no longer on the server. What was not saved goes to the archive.
function leave(id) {
  const name = title(id) || books.get(id)?.title;
  const list = [...entries.values()].filter((e) => e.book === id);
  const left = list.filter((e) => e.changed && e.body?.page);
  for (const e of left) bin({ id: e.id, kind: "Seite", title: e.body.page.name, book: id, bookTitle: name, entries: [{ id: e.id, kind: "page", body: e.body }] });
  for (const e of list) {
    entries.delete(e.id);
    keep(e);
  }
  books.delete(id);
  drop("books", id);
  hear(null, `„${name}“ wird nicht mehr abgeglichen` + (left.length ? ". Deine ungesicherten Seiten liegen im Archiv" : ""));
}

export function media(p) {
  const walk = (items) => items.flatMap((t) => [t.asset, t.recordingID, ...Object.values(t.marks ?? {}).flatMap(walk)]);
  return [...new Set(walk(p.items ?? []))].filter((n) => n && n !== "kurslink" && !n.includes("/") && !n.startsWith("."));
}
const rank = (e) => (!e.body ? 4 : { node: 0, card: 1, page: 2, order: 3 }[e.kind]);
// False if something changed on the server in the meantime.
async function send(stuck) {
  let clean = true, problem;
  if (!mayWrite()) return true;
  for (const b of [...books.values()]) {
    const list = [...entries.values()].filter((e) => e.book === b.id && e.changed && !(e.body?.v > 1));
    if (!list.length) continue;
    list.sort((x, y) => rank(x) - rank(y));
    const files = new Map(list.map((e) => [e, e.body?.page ? media(e.body.page).filter((n) => names.has(n)).map((n) => ({ name: n, hash: names.get(n) })) : []]));
    const { failed, error } = await upload([...new Set([...files.values()].flat().map((f) => f.hash))]);
    problem ??= error;
    const ready = list.filter((e) => !files.get(e).some((f) => failed.has(f.hash)));
    while (ready.length) {
      const part = [];
      for (let size = 0; ready.length && part.length < 1000 && (size < 6e6 || !part.length); ) {
        const e = ready.shift(), text = e.body && stringify(e.body);
        // Too large together with the others: next round.
        if (part.length && size + (text?.length ?? 0) > 2e7) {
          ready.unshift(e);
          break;
        }
        size += text?.length ?? 0;
        part.push({ e, sent: e.body, text });
      }
      const { before, results } = await api("push", {
        book: b.id, born: b.born, title: (title(b.id) || b.title).slice(0, 300),
        entries: part.map(({ e, text }) => ({ id: e.id, kind: e.kind, base: e.rev, body: text, files: files.get(e) })),
      });
      let all = true, last = 0;
      results.forEach((r, i) => {
        const { e, sent } = part[i];
        if (r.conflict) return (all = false);
        Object.assign(e, { rev: r.rev, base: sent, files: files.get(e) });
        e.changed = dirty(e);
        last = Math.max(last, r.rev);
        keep(e);
      });
      // Nothing from others in between: there is no need to fetch the own entries again.
      if (all && before <= b.cursor) b.cursor = Math.max(b.cursor, last);
      if (!all && stuck) b.cursor = 0;
      clean &&= all;
      await put("books", b.id, b);
    }
  }
  if (problem) throw problem;
  return clean;
}

// MARK: Files

async function upload(hashes) {
  const failed = new Set();
  let error;
  for (let i = 0; i < hashes.length; i += 2000) {
    const { missing, chunk } = await api("blobs", { hashes: hashes.slice(i, i + 2000) });
    for (let { hash, offset } of missing) {
      try {
        const blob = await read("files", hash) ?? loose.get(hash);
        if (!blob) throw Error("Eine Datei fehlt in diesem Browser und auf dem Server.");
        do {
          const r = await fetch(`/blob?hash=${hash}&offset=${offset}&size=${blob.size}`, { method: "POST", headers: { "X-Notizwerk": "1" }, body: blob.slice(offset, offset + chunk) });
          if (!r.ok) {
            const v = await r.json();
            throw Object.assign(Error(v.error), { status: r.status, code: v.code });
          }
          offset += chunk;
        } while (offset < blob.size);
      } catch (e) {
        failed.add(hash);
        error = e;
      }
    }
  }
  return { failed, error };
}
const loose = new Map(); // Files while the browser has no database.
export async function addFile(blob, ending, name = uid() + "." + (/^[A-Za-z0-9]{1,10}$/.test(ending) ? ending.toLowerCase() : "bin")) {
  const hash = await sha(await blob.arrayBuffer());
  if (db) {
    await put("files", hash, blob);
    await put("names", name, { name, hash });
  } else loose.set(hash, blob);
  names.set(name, hash);
  return name;
}
const loading = new Map();
export function fileOf(name) {
  const hash = names.get(name);
  if (!hash) return Promise.reject(Error("Diese Datei fehlt."));
  if (!loading.has(hash))
    loading.set(hash, (async () => {
      const old = (await read("files", hash)) ?? loose.get(hash);
      if (old) return old;
      const r = await fetch("/blob?hash=" + hash, { headers: { "X-Notizwerk": "1" } });
      if (!r.ok) throw Error("Eine Datei fehlt auf dem Server.");
      const blob = await r.blob();
      put("files", hash, blob).catch(() => {});
      return blob;
    })().finally(() => loading.delete(hash)));
  return loading.get(hash);
}
export async function signOut() {
  await sync();
  if (unsaved()) throw Error("Es ist noch nicht alles gesichert. Bitte später abmelden.");
  await api("logout");
  db?.close();
  await forget("notizwerk-" + account).catch(() => {});
}
