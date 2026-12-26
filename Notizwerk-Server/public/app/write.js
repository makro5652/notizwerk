// Writing on the sheet. The text is a list of runs, each with its own look. On the screen every
// paragraph is a block with one span for each run.
import { $, ask, btn, colorDot, drop, h, say, toast } from "./dom.js";
import { readRich, writeRich } from "./rtf.js";
import { measure } from "./render.js";
import { font } from "./text.js";
import { title } from "./store.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
import { setSkip, view, redraw } from "./canvas.js";
const { board } = T;

export const faces = ["System", "Helvetica Neue", "Georgia", "Avenir Next", "Menlo", "Chalkboard SE"];
export const sizes = [8, 9, 10, 11, 12, 14, 15, 16, 18, 20, 22, 24, 28, 32, 36, 48, 60, 72, 96];
const styles = {
  Titel: { size: 36, bold: true }, "Überschrift 1": { size: 28, bold: true }, "Überschrift 2": { size: 22, bold: true }, "Überschrift 3": { size: 18, bold: true },
  Standard: { size: 17 }, Code: { size: 15, face: "Menlo" }, Zitat: { size: 17, italic: true, color: "5A6570", indent: 24 },
};
const flags = ["bold", "italic", "underline", "strike"];
const clean = (s) => Object.fromEntries(Object.entries(s).filter(([k, v]) => k !== "text" && k !== "list" && v !== undefined && v !== null && v !== false && v !== "" && v !== 0));
const alike = (a, b) => JSON.stringify(Object.entries(clean(a)).sort()) === JSON.stringify(Object.entries(clean(b)).sort());
const joined = (runs) => {
  const out = [];
  for (const r of runs) {
    if (!r.text) continue;
    if (out.length && alike(out.at(-1), r)) out[out.length - 1] = { ...out.at(-1), text: out.at(-1).text + r.text };
    else out.push(r);
  }
  return out;
};
const plainRun = (t) => clean({ bold: t.bold, italic: t.italic, underline: t.underline, size: t.ink.width, face: t.face ?? "System", color: t.ink.color });
export const runsOf = (t) => (t.rich ? readRich(t.rich) : [{ ...plainRun(t), text: t.value }]);
export const textOf = (runs) => runs.map((r) => r.text).join("");

// MARK: Blocks on the screen

function look(e, s) {
  Object.assign(e.style, {
    font: font({ ...s, size: s.size ?? 17 }),
    textDecoration: [s.underline && "underline", s.strike && "line-through"].filter(Boolean).join(" ") || "none", color: "#" + (s.color ?? "000000"), background: s.back ? "#" + s.back : "transparent",
    verticalAlign: s.sup > 0 ? "super" : s.sup < 0 ? "sub" : "baseline",
  });
  e.dataset.s = JSON.stringify(clean(s));
  return e;
}
export function fill(root, runs, base) {
  const lines = [[]];
  for (const r of runs)
    r.text.split("\n").forEach((text, i) => {
      if (i) lines.push([]);
      lines.at(-1).push({ ...r, text });
    });
  root.replaceChildren(...lines.map((l) => {
    const s = l[0] ?? base, parts = l.filter((r) => r.text), p = h("div", {}, parts.map((r) => look(h("span", {}, r.text), r)));
    if (!parts.length) p.append(look(h("span", {}, h("br")), s));
    p.style.textAlign = ["left", "center", "right", "justify"].includes(s.align) ? s.align : "";
    p.style.paddingLeft = (s.indent || 0) + (s.hang || 0) + "px";
    p.style.textIndent = -(s.hang || 0) + "px";
    p.style.lineHeight = s.line && s.line !== 1 ? String(1.18 * s.line) : "";
    return p;
  }));
}
// Text pieces with their place in the whole text.
function pieces(root) {
  const list = [], blocks = [...root.childNodes];
  let at = 0;
  blocks.forEach((b, i) => {
    if (i) at++;
    const walk = document.createTreeWalker(b, NodeFilter.SHOW_TEXT), start = at;
    for (let n = b.nodeType === 3 ? b : walk.nextNode(); n; n = walk.nextNode()) {
      list.push({ node: n, at, block: i });
      at += n.data.length;
    }
    b.nw = [start, at];
  });
  return { list, length: at };
}
function read(root, base) {
  const runs = [];
  [...root.childNodes].forEach((b, i) => {
    const mine = [], walk = document.createTreeWalker(b, NodeFilter.SHOW_TEXT);
    for (let n = b.nodeType === 3 ? b : walk.nextNode(); n; n = walk.nextNode()) if (n.data) mine.push({ ...style(n, base), text: n.data.replace(/\u00a0/g, " ") });
    const s = b.nodeType === 1 && b.querySelector("[data-s]") ? JSON.parse(b.querySelector("[data-s]").dataset.s) : (mine[0] ?? base);
    if (i) runs.push({ ...(runs.at(-1) ?? s), text: "\n" });
    if (!mine.length) mine.push({ ...s, text: "" });
    runs.push(...mine);
  });
  return runs;
}
const style = (n, base) => {
  const s = n.parentElement.closest("[data-s]");
  return s ? JSON.parse(s.dataset.s) : base;
};
function place(root, node, offset) {
  const { list, length } = pieces(root);
  const own = list.find((p) => p.node === node);
  if (own) return own.at + offset;
  if (node === root) return offset >= root.childNodes.length ? length : root.childNodes[offset].nw[0];
  const r = document.createRange();
  r.setStart(node, offset);
  let best = null;
  for (const p of list) if (r.comparePoint(p.node, 0) >= 0) return p.at;
  for (const b of root.childNodes) if (b.contains(node)) best = b.nw[1];
  return best ?? length;
}
function range(root) {
  const s = getSelection();
  if (!s.rangeCount || !root.contains(s.anchorNode)) return null;
  const a = place(root, s.anchorNode, s.anchorOffset), b = place(root, s.focusNode, s.focusOffset);
  return [Math.min(a, b), Math.max(a, b)];
}
function choose(root, [a, b]) {
  const { list } = pieces(root);
  const spot = (n) => {
    const p = list.findLast((x) => x.at <= n && n <= x.at + x.node.data.length);
    const i = [...root.childNodes].findIndex((x) => x.nw[0] <= n && n <= x.nw[1]);
    if (p && p.block === i) return [p.node, n - p.at];
    return [root.childNodes[Math.max(0, i)]?.firstChild ?? root, 0];
  };
  getSelection().setBaseAndExtent(...spot(a), ...spot(b));
}
// Runs cut at two places, changed in between.
function mapped(runs, a, b, f) {
  let at = 0;
  return joined(runs.flatMap((r) => {
    const [x, y] = [Math.max(0, a - at), Math.min(r.text.length, b - at)];
    at += r.text.length;
    return x >= y ? [r] : [{ ...r, text: r.text.slice(0, x) }, f({ ...r, text: r.text.slice(x, y) }), { ...r, text: r.text.slice(y) }];
  }));
}

// MARK: Size

// The box follows the text, the place where it starts stays.
export function sized(t) {
  const size = measure(t);
  return t.role ? { ...t, box: [t.box[0], size] } : g.pinned({ ...t, box: [t.box[0], size] }, g.origin(t));
}
export const reflow = (t, textWidth) => sized({ ...t, textWidth });
function written(t, runs) {
  runs = joined(runs.map((r) => ({ ...r, text: r.text.replaceAll("\u200b", "") })));
  const value = textOf(runs), one = runs[0] ?? plainRun(t);
  const { rich, bold, italic, underline, face, ...rest } = t;
  const simple = runs.every((r) => alike(r, one)) && !["strike", "back", "align", "indent", "hang", "line", "link", "sup", "lossy"].some((k) => one[k]);
  const next = { ...rest, value, ink: { ...t.ink, color: one.color ?? "000000", width: one.size ?? t.ink.width } };
  for (const k of ["bold", "italic", "underline"]) if (one[k] || (t[k] === false && !one[k])) next[k] = !!one[k];
  if (one.face && (one.face !== "System" || t.face)) next.face = one.face;
  if (!simple) {
    const data = writeRich(runs);
    if (data) next.rich = data;
    else toast("Diese Formatierung lässt sich hier nicht speichern. Der Text bleibt.");
  }
  return sized(next);
}
T.onRecolor((t, { color }) => {
  const runs = color && readRich(t.rich);
  const data = runs && writeRich(runs.map((r) => ({ ...r, color })));
  return data ? { rich: data } : {};
});

// MARK: Editor

export function edit(t, at) {
  const s = T.current();
  if (T.locked()) return toast(T.locked());
  T.finishEdit();
  if (t?.locked) return;
  if (t?.formula) return board.formula?.(t);
  const isNew = !t;
  if (isNew) {
    const w = s.paper === "Endlos" ? 420 : Math.max(120, Math.min(410, g.sizes[s.paper][0] - at[0] - 6)), d = board.text;
    t = T.fresh(g.make("Text", [[at[0], at[1] - d.size * 0.6], [w, d.size * 1.3]], { ink: { color: d.color, width: d.size }, textWidth: w, face: d.face, bold: d.bold, italic: d.italic, underline: d.underline }));
  }
  const base = plainRun(t), first = runsOf(t);
  if (!first || (t.rich && !writeRich(first))) return toast("Dieser Text enthält Formatierungen, die nur die App ändern kann.");
  const isTitle = t.role === "title";
  const root = h("div", { class: "write", contentEditable: "true", spellcheck: true, role: "textbox", "aria-multiline": "true", "aria-label": isTitle ? "Titel" : "Text" });
  const grip = h("div", { class: "bar", title: "Verschieben" }, "•••••"), side = h("div", { class: "side", title: "Breite ändern" });
  const box = h("div", { class: "edit" }, grip, root, side);
  fill(root, first, base);
  $(".stage").append(box);
  let last = isNew ? null : t, pending = null, saver, joinNext = false, done = false;
  const past = [], future = [];
  const ed = {
    item: t, isTitle, active: null,
    locate() {
      const m = g.matrix(ed.item), [x, y] = ed.item.box[0], z = view.z, o = g.apply(m, [x, y]);
      box.style.transform = `translate(${o[0] * z + view.x}px,${o[1] * z + view.y}px) matrix(${m[0] * z},${m[1] * z},${m[2] * z},${m[3] * z},0,0)`;
      root.style.width = ed.item.textWidth ? ed.item.textWidth + "px" : "max-content";
    },
    runs: () => read(root, base),
    // Every second goes to the page, so a closed window loses nothing.
    draft() {
      clearTimeout(saver);
      saver = null;
      const now = T.current()?.items.find((x) => x.id === t.id);
      const runs = ed.runs(), next = written({ ...ed.item, ...(now ? { box: ed.item.box } : {}) }, runs);
      if (last && now !== last) return ed.collide(next, now);
      ed.item = next;
      if (!next.value.trim() && !next.role) return;
      const store = (p) => {
        const list = now ? p.items.map((x) => (x.id === t.id ? next : x)) : [...p.items, next];
        if (!isTitle) return { ...p, items: list };
        const name = next.value.split("\n")[0].trim().slice(0, 150);
        return { ...p, items: T.dateBelow(list), name: name || p.items.find((x) => x.role === "date")?.value || p.name };
      };
      if (T.edit(store, joinNext)) {
        joinNext = true;
        last = T.current().items.find((x) => x.id === t.id);
        pending = null;
      }
    },
    // Another device changed the same text meanwhile. Both stay.
    collide(next, now) {
      const typed = pending;
      ed.close();
      if (!typed) return;
      T.add([g.shifted({ ...next, id: crypto.randomUUID().toUpperCase() }, 0, next.box[1][1] + 12)], { choose: false });
      toast(now ? "Der Text wurde an einem anderen Gerät geändert. Deine Fassung steht darunter." : "Der Text wurde an einem anderen Gerät gelöscht. Deine Fassung bleibt.");
    },
    check() {
      if (last && !done && T.current()?.items.find((x) => x.id === t.id) !== last) {
        if (!T.current()) return ed.close();
        if (pending) ed.draft();
        else ed.close();
      }
    },
    close() {
      done = true;
      clearTimeout(saver);
      box.remove();
      board.editor = null;
      setSkip([]);
      T.refresh();
    },
    done() {
      if (done) return;
      const runs = ed.runs(), empty = !textOf(runs).trim();
      if (pending || (isNew && !empty)) ed.draft();
      if (done) return;
      ed.close();
      if (empty && !t.role && last) T.items((l) => l.filter((x) => x.id !== t.id), true);
    },
    touch(kind) {
      const now = { runs: ed.runs(), at: range(root) ?? [0, 0] };
      if (kind === "type" && ed.kind === "type" && Date.now() - ed.time < 900) past[past.length - 1] = now;
      else past.push(now);
      future.length = 0;
      Object.assign(ed, { kind, time: Date.now() });
      pending = true;
      saver ??= setTimeout(ed.draft, 1000);
      ed.state();
    },
    step(redo) {
      const [from, to] = redo ? [future, past] : [past, future];
      if (redo ? !from.length : from.length < 2) return;
      to.push(from.pop());
      const s2 = past.at(-1);
      fill(root, s2.runs, base);
      choose(root, s2.at);
      ed.kind = "";
      pending = true;
      saver ??= setTimeout(ed.draft, 1000);
      ed.state();
    },
    get marks() {
      return ed.range ?? range(root) ?? [0, 0];
    },
    replace(text, look_, [a, b] = ed.marks) {
      const runs = ed.runs(), s2 = look_ ?? ed.current();
      const whole = joined(cut(runs, a, b, [{ ...s2, text }]));
      fill(root, whole.length ? whole : [{ ...s2, text: "" }], base);
      root.focus({ preventScroll: true });
      choose(root, [a + text.length, a + text.length]);
      ed.touch("edit");
    },
    // The look of what is marked, or of the paragraphs it touches.
    format(f, paragraphs) {
      root.focus({ preventScroll: true });
      let [a, b] = ed.marks;
      const text = textOf(ed.runs()), keep = [a, b];
      if (paragraphs) {
        a = text.lastIndexOf("\n", a - 1) + 1;
        b = text.indexOf("\n", b);
        b = b < 0 ? text.length : b;
      }
      const change = typeof f === "function" ? f : (r) => ({ ...r, ...f });
      if (a === b) {
        // Nothing marked: it is for what comes next.
        if (!text || paragraphs) fill(root, text ? spanned(ed.runs(), a, change) : [change({ ...ed.current(), text: "" })], base), choose(root, keep);
        else {
          const e = look(h("span", {}, "\u200b"), change(ed.current())), r = getSelection().getRangeAt(0);
          split(r);
          r.insertNode(e);
          getSelection().collapse(e.firstChild, 1);
        }
      } else {
        fill(root, mapped(ed.runs(), a, b, change), base);
        choose(root, keep);
      }
      ed.touch("format");
    },
    current() {
      const n = getSelection().rangeCount && root.contains(getSelection().focusNode) ? getSelection().focusNode : null;
      if (n?.nodeType === 3) return style(n, base);
      const e = n?.nodeType === 1 && (n.closest("[data-s]") ?? n.querySelector?.("[data-s]"));
      return e ? JSON.parse(e.dataset.s) : base;
    },
    state() {
      const r = range(root);
      if (r) ed.range = r;
      ed.now = ed.current();
      T.refresh();
    },
  };
  const cut = (runs, a, b, insert) => {
    let at = 0, put = false;
    const out = [];
    for (const r of runs) {
      const n = r.text.length;
      if (at + n <= a && !(at + n === a && !put && r === runs.at(-1))) out.push(r);
      else {
        out.push({ ...r, text: r.text.slice(0, Math.max(0, a - at)) });
        if (!put) out.push(...insert), (put = true);
        out.push({ ...r, text: r.text.slice(Math.max(0, b - at)) });
      }
      at += n;
    }
    if (!put) out.push(...insert);
    return out;
  };
  const spanned = (runs, at, f) => {
    // An empty paragraph has no letters. Its look lives in the line break before it.
    const parts = [];
    let n = 0;
    for (const r of runs) {
      parts.push(n <= at && at <= n + r.text.length && !r.text ? f(r) : r);
      n += r.text.length;
    }
    return parts;
  };
  const split = (r) => {
    const e = r.startContainer.parentElement?.closest("[data-s]");
    if (!e || r.startContainer.nodeType !== 3) return;
    const tail = look(h("span", {}, r.startContainer.data.slice(r.startOffset)), JSON.parse(e.dataset.s));
    r.startContainer.data = r.startContainer.data.slice(0, r.startOffset);
    e.after(tail);
    r.setStartAfter(e);
    r.collapse(true);
  };
  const line = () => {
    const text = textOf(ed.runs()), [a] = ed.marks, start = text.lastIndexOf("\n", a - 1) + 1, end = text.indexOf("\n", a);
    return { start, text: text.slice(start, end < 0 ? text.length : end), a };
  };
  const listMark = /^(• |☐ |☑ |– |(\d+)\. )/;
  // A list mark is a part of the text, as in the app.
  ed.list = (kind) => {
    const text = textOf(ed.runs()), [a, b] = ed.marks, start = text.lastIndexOf("\n", a - 1) + 1;
    let end = text.indexOf("\n", b), n = 0, at = start;
    if (end < 0) end = text.length;
    const lines = text.slice(start, end).split("\n"), all = lines.every((l) => l.startsWith(kind === "1. " ? `${l.match(listMark)?.[2]}. ` : kind));
    let runs = ed.runs();
    let moved = 0;
    for (const l of lines) {
      const old = l.match(listMark)?.[0] ?? "", mark = all ? "" : kind === "1. " ? `${++n}. ` : kind;
      const s2 = runAt(runs, at);
      runs = cut(runs, at, at + old.length, [{ ...s2, text: mark }]);
      at += l.length - old.length + mark.length + 1;
      moved += mark.length - old.length;
    }
    fill(root, joined(runs).length ? joined(runs) : [{ ...base, text: "" }], base);
    root.focus({ preventScroll: true });
    choose(root, [Math.max(start, a + (lines.length > 1 ? 0 : moved)), Math.max(start, b + moved)]);
    ed.touch("list");
  };
  const runAt = (runs, at) => {
    let n = 0;
    for (const r of runs) if ((n += r.text.length) > at) return r;
    return runs.at(-1) ?? base;
  };
  root.addEventListener("beforeinput", (e) => {
    ed.range = range(root);
    if (e.inputType === "insertParagraph" || e.inputType === "insertLineBreak") {
      e.preventDefault();
      if (isTitle) return ed.done();
      const l = line(), m = l.text.match(listMark);
      // An empty entry ends the list.
      if (m && l.text === m[0]) return ed.replace("", null, [l.start, l.start + m[0].length]);
      ed.replace("\n" + (m && l.a >= l.start + m[0].length ? (m[2] ? `${+m[2] + 1}. ` : m[0] === "☑ " ? "☐ " : m[0]) : ""));
    } else if (e.inputType === "historyUndo" || e.inputType === "historyRedo") {
      e.preventDefault();
      ed.step(e.inputType === "historyRedo");
    } else if (/^format/.test(e.inputType)) e.preventDefault();
  });
  root.addEventListener("input", (e) => {
    if (e.isComposing) return;
    ed.range = range(root);
    // Firefox leaves the root without a block when everything is deleted.
    if (!root.childNodes.length || root.firstChild.nodeType === 3 || root.firstChild.nodeName === "BR") {
      const text = root.textContent;
      fill(root, [{ ...(ed.now ?? base), text }], base);
      choose(root, [text.length, text.length]);
    }
    const l = line();
    if (e.data === " " && !isTitle && l.a === l.start + 2 && /^[-*] /.test(l.text)) return ed.replace("• ", null, [l.start, l.start + 2]);
    ed.touch("type");
  });
  root.addEventListener("compositionend", () => ed.touch("type"));
  root.addEventListener("paste", (e) => {
    e.preventDefault();
    const text = e.clipboardData.getData("text/plain").replace(/\r\n?/g, "\n");
    if (text) ed.replace(isTitle ? text.replace(/\s*\n\s*/g, " ") : text);
  });
  root.addEventListener("drop", (e) => e.preventDefault());
  root.addEventListener("copy", (e) => {
    e.preventDefault();
    e.clipboardData.setData("text/plain", textOf(ed.runs()).slice(...ed.marks).replaceAll("\u200b", ""));
  });
  root.addEventListener("cut", (e) => {
    e.preventDefault();
    e.clipboardData.setData("text/plain", textOf(ed.runs()).slice(...ed.marks));
    ed.replace("");
  });
  root.addEventListener("click", () => {
    const l = line();
    if (/^[☐☑] /.test(l.text) && l.a <= l.start + 1) ed.replace(l.text[0] === "☐" ? "☑" : "☐", null, [l.start, l.start + 1]);
  });
  const watch = () => document.activeElement === root && ed.state();
  document.addEventListener("selectionchange", watch);
  const close = ed.close;
  ed.close = () => {
    document.removeEventListener("selectionchange", watch);
    close();
  };
  root.addEventListener("keydown", (e) => {
    const cmd = e.metaKey || e.ctrlKey, k = e.key.toLowerCase();
    if (e.isComposing) return;
    if (e.key === "Escape") ed.done();
    else if (e.key === "Tab" && !isTitle) ed.format((r) => ({ ...r, indent: Math.min(160, Math.max(0, (r.indent || 0) + (e.shiftKey ? -20 : 20))) }), true);
    else if (cmd && k === "z") ed.step(e.shiftKey);
    else if (cmd && "biu".includes(k)) ed.toggle({ b: "bold", i: "italic", u: "underline" }[k]);
    else if (cmd && k === "k" && !e.shiftKey) ed.link();
    else {
      if (!cmd || !["s"].includes(k)) e.stopPropagation();
      return;
    }
    e.preventDefault();
    e.stopPropagation();
  });
  ed.toggle = (k) => ed.format({ [k]: !(ed.now ?? base)[k] });
  ed.link = async () => {
    const r = ed.marks, words = textOf(ed.runs()).slice(...r), url = await ask("Link einfügen", /^https?:/.test(words) ? words : "https://");
    if (url && /^(https?|mailto|notizwerk):/i.test(url)) ed.range = r, ed.replace(words || url, { ...ed.now, link: encodeURI(decodeURI(url)), color: "0B5FCC", underline: true }, r);
  };
  for (const [e, f] of [[grip, "move"], [side, "width"]])
    e.addEventListener("pointerdown", (d) => {
      d.preventDefault();
      d.stopPropagation();
      e.setPointerCapture(d.pointerId);
      let [x, y] = [d.clientX, d.clientY];
      e.onpointermove = (m) => {
        const [dx, dy] = [(m.clientX - x) / view.z, (m.clientY - y) / view.z];
        [x, y] = [m.clientX, m.clientY];
        ed.item = f === "move" ? g.shifted(ed.item, dx, dy) : { ...ed.item, textWidth: Math.max(60, (ed.item.textWidth ?? root.offsetWidth) + dx / Math.abs(ed.item.sx ?? 1)) };
        ed.locate();
      };
      e.onpointerup = () => {
        e.onpointermove = null;
        ed.touch("move");
        root.focus({ preventScroll: true });
      };
    });
  board.editor = ed;
  T.selection.clear();
  setSkip([t.id]);
  ed.locate();
  root.focus({ preventScroll: true });
  const end = textOf(first).length;
  choose(root, [end, end]);
  if (at && !isNew) {
    // To the letter that was clicked.
    const r = $(".stage").getBoundingClientRect(), x = at[0] * view.z + view.x + r.left, y = at[1] * view.z + view.y + r.top;
    const c = document.caretPositionFromPoint?.(x, y) ?? (document.caretRangeFromPoint ? { offsetNode: document.caretRangeFromPoint(x, y)?.startContainer, offset: document.caretRangeFromPoint(x, y)?.startOffset } : null);
    if (c?.offsetNode && root.contains(c.offsetNode)) getSelection().collapse(c.offsetNode, c.offset);
  }
  past.push({ runs: first, at: [end, end] });
  if (isNew) T.set({ tool: "Text" });
  ed.state();
  redraw();
}

// MARK: Bar above the text

export function textBar() {
  const ed = board.editor, s = ed.now ?? {}, f = (x, p) => () => ed.format(x, p), hold = { onpointerdown: (e) => e.preventDefault() };
  const b = (i, label, run, on) => btn(i, label, run, { on, ...hold });
  const words = textOf(ed.runs()).replaceAll("\u200b", "").match(/[\p{L}\p{N}]+/gu)?.length ?? 0;
  const styled = (o) => (r) => ({ ...clean({ ...r, ...Object.fromEntries(flags.map((k) => [k, false])), face: "System", color: "000000", indent: 0 }), text: r.text, ...o });
  return [
    h("div", { class: "row" }, h("b", {}, ed.isTitle ? "Titel" : "Text"), h("small", { class: "dim" }, words === 1 ? "1 Wort" : words + " Wörter"), b("undo", "Text zurück", () => ed.step()), b("redo", "Text vor", () => ed.step(true)),
      "speechSynthesis" in window && b("speak", "Vorlesen", () => speak(textOf(ed.runs()).slice(...(ed.marks[0] < ed.marks[1] ? ed.marks : [0])))), say("Suchen & ersetzen", { ...hold, onclick: replaceAll }), say("Fertig", { class: "main", onclick: () => ed.done() })),
    h("div", { class: "row" },
      drop("Stile", () => Object.entries(styles).map(([n, o]) => [n, f(styled(o), true)]), hold),
      drop(s.face ?? "System", () => faces.map((n) => [n, f({ face: n }), { checked: n === (s.face ?? "System") }]), hold),
      drop(String(Math.round((s.size ?? 17) * 10) / 10), () => sizes.map((n) => [String(n), f({ size: n }), { checked: n === s.size }]), { ...hold, "aria-label": "Schriftgröße" }),
      b("bold", "Fett", () => ed.toggle("bold"), s.bold), b("italic", "Kursiv", () => ed.toggle("italic"), s.italic), b("underline", "Unterstreichen", () => ed.toggle("underline"), s.underline), b("strike", "Durchstreichen", () => ed.toggle("strike"), s.strike),
      say("A¹", { ...hold, title: "Hochgestellt", "aria-label": "Hochgestellt", onclick: f((r) => ({ ...r, sup: r.sup > 0 ? 0 : 1 })) }), say("A₁", { ...hold, title: "Tiefgestellt", "aria-label": "Tiefgestellt", onclick: f((r) => ({ ...r, sup: r.sup < 0 ? 0 : -1 })) }),
      colorDot("Textfarbe", s.color ?? "000000", (c) => ed.format({ color: c })), colorDot("Texthintergrund", s.back, (c) => ed.format({ back: c }), { none: "Ohne Hintergrund" }),
      b("link", "Link einfügen", () => ed.link())),
    !ed.isTitle && h("div", { class: "row" },
      drop("Zeilenabstand", () => [1, 1.15, 1.5, 2].map((n) => [String(n).replace(".", ","), f({ line: n === 1 ? undefined : n }, true), { checked: n === (s.line ?? 1) }]), hold),
      ["left", "center", "right", "justify"].map((a, i) => b(["al", "ac", "ar", "aj"][i], ["Links", "Zentriert", "Rechts", "Blocksatz"][i], f({ align: a === "left" ? undefined : a }, true), (s.align ?? "left") === a)),
      b("bullets", "Aufzählung", () => ed.list("• ")), b("numbers", "Nummerierung", () => ed.list("1. ")), b("checks", "Checkliste", () => ed.list("☐ ")),
      b("outdent", "Einzug kleiner", f((r) => ({ ...r, indent: Math.max(0, (r.indent || 0) - 20) }), true)), b("indent", "Einzug größer", f((r) => ({ ...r, indent: Math.min(160, (r.indent || 0) + 20) }), true)),
      btn("eraser", "Formatierung entfernen", f((r) => ({ text: r.text, size: r.size })), hold)),
  ];
}
async function replaceAll() {
  const ed = board.editor, id = ed.item.id, find = await ask("Suchen", "", { action: "Weiter" });
  if (!find) return;
  const by = await ask(`„${find}“ ersetzen durch`, "", { action: "Alle ersetzen" });
  if (by === null) return;
  if (board.editor !== ed) return edit(T.current().items.find((t) => t.id === id));
  let runs = ed.runs(), n = 0;
  for (let at = textOf(runs).toLowerCase().lastIndexOf(find.toLowerCase()); at >= 0; at = at ? textOf(ed.runs()).toLowerCase().lastIndexOf(find.toLowerCase(), at - 1) : -1) {
    ed.replace(by, null, [at, at + find.length]);
    n++;
  }
  toast(n ? n + (n === 1 ? " Stelle ersetzt" : " Stellen ersetzt") : "Nicht gefunden.");
}
export function speak(text) {
  speechSynthesis.cancel();
  if (!text.trim()) return toast("Hier ist kein Text.");
  const u = new SpeechSynthesisUtterance(text);
  u.lang = "de-DE";
  speechSynthesis.speak(u);
}

// The buttons of the Start row work on the open text, on selected ones, or on the next new one.
export function format(values) {
  if (board.editor) return board.editor.format(values);
  const list = T.selected().filter(g.isText);
  T.set({ text: { ...board.text, ...values } });
  if (list.length)
    T.changeItems(list, (t) => {
      const runs = runsOf(t);
      return runs ? written(t, runs.map((r) => ({ ...r, ...values }))) : t;
    });
}
export const looks = () => {
  if (board.editor) return board.editor.now ?? {};
  const t = T.selected().find(g.isText);
  return t ? { ...board.text, ...plainRun(t), bold: !!t.bold, italic: !!t.italic, underline: !!t.underline } : board.text;
};
export const linkName = (v) => (v.startsWith("notizwerk://") ? title(v.slice(12).toLowerCase()) : v);
