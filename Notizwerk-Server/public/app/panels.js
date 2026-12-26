// Search, cards, archive, versions, overview and output.
import { ask, btn, confirmed, fail, guard, h, menu, saveFile, say, sheet, toast } from "./dom.js";
import { addPage, archive, cards, change, erase, library, low, own, page, restore, setOwn, state, sync, title, tree, uid } from "./store.js";
import { drawPage } from "./render.js";
import { media } from "./media.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
import { bounds } from "./render.js";
import { fit } from "./canvas.js";
const { board } = T;

// MARK: Pictures of pages

export function pageArea(p) {
  const s = g.paperBox(p), b = g.extent(p);
  if (s) return s;
  return [Math.min(0, b?.[0] ?? 0), Math.min(0, b?.[1] ?? 0), Math.max(700, b ? b[0] + b[2] + 18 : 0) - Math.min(0, b?.[0] ?? 0), 0].map((v, i, a) => (i === 3 ? Math.max(a[2] * 1.1, b ? b[1] + b[3] + 18 - a[1] : 0) : v));
}
export function paintPage(c, p, area, z) {
  const k = c.getContext("2d");
  k.setTransform(z, 0, 0, z, -area[0] * z, -area[1] * z);
  drawPage(k, p, media, { area, scale: z, plain: true });
}
export function thumb(p, w, ratio = 1.08) {
  const [x, y, W, H] = pageArea(p), z = (w * 2) / W;
  const c = h("canvas", { width: w * 2, height: Math.min(H * z, w * 2 * ratio) });
  paintPage(c, p, [x, y, W, c.height / z], z);
  return c;
}

// MARK: Search

const norm = (s) => s.toLocaleLowerCase("de").normalize("NFD").replace(/\p{M}/gu, "");
export function textOf(p) {
  const walk = (items) => items.flatMap((t) => [t.kind === "Link" && t.value.startsWith("notizwerk:") ? "" : t.value, t.label ?? "", ...Object.values(t.marks ?? {}).flatMap(walk)]);
  return [p.name, ...(p.tags ?? []), ...walk(p.items), p.pdfText ?? ""].join("\n");
}
export function search(query, { star } = {}) {
  const words = norm(query).split(/\s+/).filter(Boolean), found = [];
  for (const book of library())
    for (const id of tree(book).treePages()) {
      const p = page(id);
      if (star && !p.star) continue;
      const text = textOf(p), flat = norm(text);
      if (!words.every((w) => flat.includes(w))) continue;
      const at = words.length ? flat.indexOf(words[0]) : 0;
      found.push({ id, book, name: p.name, inName: words.every((w) => norm(p.name).includes(w)), part: text.slice(Math.max(0, at - 30), at + 70).replace(/\s+/g, " ") });
    }
  return found.sort((a, b) => b.inName - a.inName).slice(0, 200);
}
export function reveal(id, query) {
  T.go(id);
  const w = norm(query).split(/\s+/)[0], t = w && page(id).items.find((x) => x.role !== "title" && norm(x.value ?? "").includes(w));
  if (t) {
    T.select(T.free(page(id), t) ? [t.id] : []);
    fit(g.union([bounds(t), [bounds(t)[0], bounds(t)[1], 300, 200]]));
  }
}
export function openSearch() {
  T.finishEdit();
  const list = h("div", { class: "list" }), input = h("input", { type: "search", placeholder: "In allen Heften suchen", "aria-label": "In allen Heften suchen", oninput: () => fill() });
  const fill = () => {
    const found = input.value.trim() ? search(input.value) : [];
    list.replaceChildren(...found.map((f) => h("button", { type: "button", onclick: () => (d.close(), reveal(f.id, input.value)) }, h("b", {}, f.name), h("small", {}, title(f.book) + " · " + f.part))), ...(input.value.trim() && !found.length ? [h("p", { class: "dim" }, "Nichts gefunden.")] : []));
  };
  const d = sheet("Suche", [input, list], { cls: "tall" });
  input.addEventListener("keydown", (e) => {
    if (e.key === "Enter") list.querySelector("button")?.click();
    if (e.key === "ArrowDown") e.preventDefault(), list.querySelector("button")?.focus();
  });
  input.focus();
}

// MARK: Cards

export function study() {
  T.finishEdit();
  let i = 0, open = false;
  const book = state.book, body = h("div", { class: "study" }), write = !T.locked();
  const draw = () => {
    const all = cards(book), e = all[Math.min(i, all.length - 1)], c = e?.body.card;
    const front = h("input", { placeholder: "Frage", "aria-label": "Frage" }), back = h("input", { placeholder: "Antwort", "aria-label": "Antwort" });
    body.replaceChildren(
      ...(c ? [
        h("p", { class: "dim" }, `${all.indexOf(e) + 1} / ${all.length}  ·  ${all.filter((x) => x.body.card.known).length} gewusst`),
        h("div", { class: "card", "aria-live": "polite" }, open ? c.back : c.front),
        h("footer", {}, say(open ? "Frage" : "Antwort", { onclick: () => ((open = !open), draw()) }),
          write && say(c.known ? "Wiederholen" : "Gewusst", { onclick: () => (change(book, [[e.id, "card", { ...e.body, card: { ...c, known: !c.known } }]]), draw()) }),
          write && btn("trash", "Karte löschen", () => (change(book, [[e.id, "card", null]]), (open = false), draw())),
          h("span", { class: "gap" }), say("Weiter", { class: "main", onclick: () => ((i = (all.indexOf(e) + 1) % all.length), (open = false), draw()) })),
      ] : [h("p", {}, "Lege die erste Karte für dieses Heft an.")]),
      write && h("form", { onsubmit: (x) => {
        x.preventDefault();
        if (!front.value.trim() || !back.value.trim()) return toast("Frage und Antwort ausfüllen.");
        const id = uid();
        change(book, [[low(id), "card", { v: 1, card: { id, book: "", front: front.value, back: back.value, known: false } }]]);
        i = cards(book).length - 1;
        open = false;
        draw();
      } }, h("hr"), front, back, h("footer", {}, h("button", {}, "Karte hinzufügen"))) || "",
    );
  };
  draw();
  sheet("Lernkarten · " + title(book), body);
}

// MARK: Archive, versions, templates

export async function openArchive() {
  T.finishEdit();
  const body = h("div", { class: "list" });
  const draw = async () => {
    const list = await archive();
    body.replaceChildren(h("p", { class: "dim" }, "Gelöschtes bleibt in diesem Browser. Hefte verschwinden nach 30 Tagen."), ...list.map((t) => h("div", { class: "line" }, h("span", {}, h("b", {}, t.title || "Ohne Namen"), h("small", {}, `${t.kind} · ${t.kind === "Heft" ? "" : t.bookTitle + " · "}${new Date(t.at).toLocaleDateString("de-DE")}`)),
      say("Zurückholen", { onclick: guard(async () => {
        const book = await restore(t);
        d.close();
        T.go(t.entries.find((e) => e.kind === "page" && page(e.id))?.id ?? tree(book).treePages()[0]);
      }) }),
      btn("trash", "Endgültig löschen", guard(async () => (await confirmed("Endgültig löschen", `„${t.title}“ lässt sich danach nicht mehr zurückholen.`, "Löschen", true)) && (await erase(t.id), draw()))))),
      list.length ? "" : h("p", {}, "Das Archiv ist leer."));
  };
  const d = sheet("Archiv", body, { cls: "tall" });
  await draw();
}
const copyOf = (p) => {
  const { assignment, course, ...rest } = p;
  return { ...rest, id: uid(), node: page(state.page)?.node ?? state.book.toUpperCase() };
};
export async function versions(anchor) {
  const list = await own("versions", []);
  menu(anchor, [
    ["Version sichern", async () => {
      await setOwn("versions", [...list, { ...T.current(), name: T.current().name + " · " + new Date().toLocaleString("de-DE") }].slice(-60));
      toast("Version gesichert, nur in diesem Browser");
    }, { icon: "clock" }],
    list.length > 0 && "-",
    ...list.toReversed().map((p) => [p.name, () => T.go(addPage(copyOf(p), state.page)), { disabled: !!T.locked() }]),
  ]);
}
export async function templates(anchor) {
  const list = await own("templates", []);
  menu(anchor, [
    ["Seite als Vorlage speichern", async () => {
      const name = await ask("Name der Vorlage", T.current().name, { action: "Speichern" });
      if (name) await setOwn("templates", [...list, { ...T.current(), name }]), toast("Vorlage gespeichert, nur in diesem Browser");
    }, { icon: "plus" }],
    list.length > 0 && "-",
    ...list.map((p) => [p.name, () => T.go(addPage(copyOf(p), state.page)), { disabled: !!T.locked() }]),
    list.length > 0 && "-",
    list.length > 0 && ["Vorlage löschen", list.map((p, i) => [p.name, () => setOwn("templates", list.filter((_, j) => j !== i)), { danger: true }])],
  ]);
}

// MARK: Overview

export function overview() {
  T.finishEdit();
  const list = tree(state.book).treePages();
  const d = sheet(board.privacy ? "Übersicht" : title(state.book), h("div", { class: "overview" }, list.map((id, i) => {
    const b = h("button", { type: "button", class: id === state.page ? "on" : "", onclick: () => (d.close(), T.go(id)) }, h("i", {}), h("span", {}, board.privacy ? String(i + 1) : `${i + 1} · ${page(id).name}`));
    look.observe(b);
    b.nw = id;
    return b;
  })), { cls: "wide", onclose: () => look.disconnect() });
}
const look = new IntersectionObserver((list) => {
  for (const { target, isIntersecting } of list)
    if (isIntersecting && page(target.nw)) {
      look.unobserve(target);
      const p = page(target.nw);
      media.all(p).then(() => target.isConnected && target.firstChild.replaceWith(thumb(p, 130)));
    }
});

// MARK: Output. Private objects are left out, like in the app.

export function rects(p) {
  const frames = p.items.filter((t) => t.kind === "Druckrahmen" && g.visible(p, t) && !t.hidden).map(bounds);
  if (frames.length) return frames;
  if (g.paperBox(p)) return [g.paperBox(p)];
  const b = g.extent(p);
  return [b ? [b[0] - 18, b[1] - 18, b[2] + 36, b[3] + 36] : [0, 0, ...g.a4]];
}
async function pictures(ids, type, dpi, each) {
  for (const id of ids) {
    const p = page(id);
    await media.all(p);
    for (const area of rects(p)) {
      // Browsers limit the size of a canvas.
      const z = Math.min(dpi / 72, 8000 / area[2], 8000 / area[3], Math.sqrt(3e7 / (area[2] * area[3])));
      const c = h("canvas", { width: Math.max(1, Math.round(area[2] * z)), height: Math.max(1, Math.round(area[3] * z)) });
      paintPage(c, p, area, z);
      const blob = await new Promise((ok) => c.toBlob(ok, type, 0.92));
      if (!blob) throw Error("Diese Seite ist zu groß für die Ausgabe.");
      await each(blob, area, c);
    }
  }
}
const bytes = (s) => new TextEncoder().encode(s);
// A PDF with one picture for each sheet.
// shortcut: text is not searchable in it, write real text and paths when somebody needs that.
export async function pdf(ids) {
  const parts = [bytes("%PDF-1.4\n")], at = [];
  let size = parts[0].length, n = 2;
  const kids = [];
  const obj = (id, ...data) => {
    at[id] = size;
    for (const d of [bytes(`${id} 0 obj\n`), ...data, bytes("\nendobj\n")]) parts.push(d), (size += d.length ?? d.size);
  };
  await pictures(ids, "image/jpeg", 200, (blob, [, , w, hh], c) => {
    const [pg, im, co] = [++n, ++n, ++n], draw = `q ${w.toFixed(2)} 0 0 ${hh.toFixed(2)} 0 0 cm /I Do Q`;
    kids.push(pg);
    obj(pg, bytes(`<</Type/Page/Parent 2 0 R/MediaBox[0 0 ${w.toFixed(2)} ${hh.toFixed(2)}]/Resources<</XObject<</I ${im} 0 R>>>>/Contents ${co} 0 R>>`));
    obj(im, bytes(`<</Type/XObject/Subtype/Image/Width ${c.width}/Height ${c.height}/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/DCTDecode/Length ${blob.size}>>stream\n`), blob, bytes("\nendstream"));
    obj(co, bytes(`<</Length ${draw.length}>>stream\n${draw}\nendstream`));
  });
  obj(1, bytes("<</Type/Catalog/Pages 2 0 R>>"));
  obj(2, bytes(`<</Type/Pages/Count ${kids.length}/Kids[${kids.map((k) => k + " 0 R").join(" ")}]>>`));
  parts.push(bytes(`xref\n0 ${n + 1}\n0000000000 65535 f \n${Array.from({ length: n }, (_, i) => String(at[i + 1]).padStart(10, "0") + " 00000 n \n").join("")}trailer<</Size ${n + 1}/Root 1 0 R>>\nstartxref\n${size}\n%%EOF`));
  return new Blob(parts, { type: "application/pdf" });
}
const working = async (text, f) => {
  T.finishEdit();
  const d = sheet(text, h("p", {}, "Einen Moment bitte …"));
  try {
    await f();
  } catch (e) {
    fail(e);
  } finally {
    d.close();
  }
};
export const exportPDF = (all) => working("PDF wird erstellt", async () => saveFile(await pdf(all ? tree(state.book).treePages() : [state.page]), (all ? title(state.book) : T.current().name) + ".pdf"));
export const exportPNG = () => working("Bild wird erstellt", () => pictures([state.page], "image/png", 200, (b) => saveFile(b, T.current().name + ".png")));
export const exportText = () => (T.finishEdit(), saveFile(new Blob([textOf(T.current())], { type: "text/plain" }), T.current().name + ".txt"));
export async function print(all) {
  const box = h("div", { class: "print" });
  await working("Druck wird vorbereitet", async () => {
    await pictures(all ? tree(state.book).treePages() : [state.page], "image/jpeg", 200, async (b) => {
      const i = h("img", { src: URL.createObjectURL(b), alt: "" });
      box.append(i);
      await i.decode();
    });
  });
  if (!box.childNodes.length) return;
  document.body.append(box);
  addEventListener("afterprint", () => {
    box.querySelectorAll("img").forEach((i) => URL.revokeObjectURL(i.src));
    box.remove();
  }, { once: true });
  window.print();
}

// MARK: Account, tags, help

export function account(signOut) {
  const l = state.license, mb = (n) => (n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : Math.round(n / 1e6) + " MB").replace(".", ",");
  sheet("Konto und Abgleich", [
    h("p", {}, h("b", {}, state.user.name), " · " + state.user.login),
    l && h("p", {}, `Tarif ${l.title}`, h("br"), l.books == null ? `${l.booksUsed} Hefte` : `Hefte ${l.booksUsed} von ${l.books}`, l.storage ? ` · Speicher ${mb(l.used)} von ${mb(l.storage)}` : ""),
    h("p", { role: "status" }, state.status + (state.failed ? " · " + state.failed.message : "")),
    state.warning && h("p", { class: "danger" }, state.warning),
    h("footer", {}, say("Jetzt abgleichen", { onclick: async (e) => {
      const b = e.currentTarget;
      b.disabled = true;
      T.finishEdit();
      await sync();
      b.closest(".body").querySelector("[role=status]").textContent = state.status + (state.failed ? " · " + state.failed.message : "");
      b.disabled = false;
    } }), l && h("a", { class: "button", href: "/konto" }, "Konto verwalten"), say("Abmelden", { onclick: signOut })),
  ]);
}
export async function tags() {
  const p = T.current(), v = await ask("Tags", (p.tags ?? []).join(", "), { hint: "Mehrere mit Komma trennen." });
  if (v !== null) T.edit((s) => ({ ...s, tags: [...new Set(v.split(",").map((x) => x.trim()).filter(Boolean))] }));
}
export const help = () => sheet("Kurzbefehle", h("dl", { class: "keys" }, Object.entries({
  V: "Auswahl", A: "Lasso", H: "Hand", B: "Stift", M: "Textmarker", E: "Radierer", T: "Text", L: "Laser", 6: "Sechseck", "⇧B": "Pinselstudio", Leertaste: "Ansicht verschieben, solange gedrückt", "⌘Z · ⇧⌘Z": "Zurück, vor",
  "⌘C · ⌘X · ⌘V": "Kopieren, ausschneiden, einfügen", "⌘D": "Duplizieren", "⌘G · ⇧⌘G": "Gruppieren, Gruppe lösen", "⌘A": "Alles auswählen", Pfeile: "Auswahl verschieben, mit ⇧ weiter", "⌫": "Löschen", "⌘0": "Alles einpassen", "⌘2": "Auswahl einpassen",
  "⌘K": "Link einfügen", "⇧⌘K": "Suche", "⇧⌘O": "Alle Hefte", "⌥⌘← · ⌥⌘→": "Vorige, nächste Seite", "⇧⌘F": "Fokus", "⌘P": "Drucken",
}).flatMap(([k, v]) => [h("dt", {}, k), h("dd", {}, v)])));
