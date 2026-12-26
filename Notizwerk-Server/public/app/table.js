// Tables: a grid of cells, each with its own look, like CellGrid of the app.
import { $, btn, colorDot, drop, h, say } from "./dom.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
import { gridOf, measure } from "./render.js";
import { font } from "./text.js";
import { faces, sizes, speak } from "./write.js";
import { setSkip, view } from "./canvas.js";
const { board } = T;

const plain = { face: "System", size: 14, fg: "000000", bg: "FFFFFF", bold: false, italic: false, underline: false, align: 0 };
const cell = (style, value = "") => ({ value, style: { ...plain, ...style } });
const look = (e, s) => Object.assign(e.style, { font: font(s), lineHeight: "1.18", textDecoration: s.underline ? "underline" : "none", color: "#" + s.fg, textAlign: ["left", "center", "right"][s.align] });
const heights = (c) => c.data.map((row) => measure({ kind: "Tabelle", cells: { widths: c.widths, data: [row] } })[1]);
function sized(t, c) {
  const at = g.origin(t);
  return g.pinned({ ...t, cells: c, value: c.data.map((r) => r.map((x) => x.value).join(" | ")).join("\n"), box: [t.box[0], [c.widths.reduce((a, b) => a + b, 0), heights(c).reduce((a, b) => a + b, 0)]] }, at);
}
export function newTable([x, y]) {
  let t = sized(T.fresh(g.make("Tabelle", [[x, y], [0, 0]], { ink: T.shapeInk() })), gridOf({ value: "", box: [[0, 0], [0, 0]], ink: { color: "000000" } }));
  t = g.shifted(t, -t.box[1][0] / 2, -t.box[1][1] / 2);
  if (T.add([t])) edit(T.current().items.at(-1));
}
export function edit(t, at) {
  if (T.locked() || t.locked) return;
  T.finishEdit();
  let c = structuredClone(gridOf(t)), row = 0, col = 0, last = t, pending = false, joinNext = false, saver, done = false;
  if (at) {
    const p = g.apply(g.inverse(g.matrix(t)), at), hs = heights(c);
    let x = p[0] - t.box[0][0], y = p[1] - t.box[0][1];
    while (col < c.widths.length - 1 && x > c.widths[col]) x -= c.widths[col++];
    while (row < hs.length - 1 && y > hs[row]) y -= hs[row++];
  }
  const box = h("div", { class: "grid" });
  $(".stage").append(box);
  const areas = [];
  const ed = {
    item: t, table: true, scope: "Zelle", extend: false,
    locate() {
      const m = g.matrix(ed.item), z = view.z, o = g.origin(ed.item);
      box.style.transform = `translate(${o[0] * z + view.x}px,${o[1] * z + view.y}px) matrix(${m[0] * z},${m[1] * z},${m[2] * z},${m[3] * z},0,0)`;
    },
    build() {
      const hs = heights(c);
      box.style.gridTemplateColumns = c.widths.map((w) => w + "px").join(" ");
      box.style.gridTemplateRows = hs.map((x) => x + "px").join(" ");
      areas.length = 0;
      box.replaceChildren(...c.data.flatMap((r, i) => r.map((x, j) => {
        const a = h("textarea", { value: x.value, rows: 1, spellcheck: true, "aria-label": `Zelle ${String.fromCharCode(65 + (j % 26))}${i + 1}`,
          onfocus: () => ((row = i), (col = j), T.refresh()),
          oninput: () => {
            c.data[i][j] = { ...c.data[i][j], value: a.value };
            box.style.gridTemplateRows = heights(c).map((y) => y + "px").join(" ");
            touch();
          },
          onkeydown: (e) => {
            if (e.key === "Escape") e.preventDefault(), ed.done();
            else if (e.key === "Tab") {
              e.preventDefault();
              tab(e.shiftKey);
            }
            e.stopPropagation();
          },
        });
        look(a, x.style);
        a.style.background = "#" + x.style.bg;
        areas.push(a);
        return a;
      })));
      ed.locate();
    },
    draft() {
      clearTimeout(saver);
      saver = null;
      if (T.current()?.items.find((x) => x.id === t.id) !== last) return ed.collide();
      const next = sized(last, structuredClone(c));
      if (T.items((l) => l.map((x) => (x.id === t.id ? next : x)), joinNext)) {
        joinNext = true;
        pending = false;
        last = ed.item = T.current().items.find((x) => x.id === t.id);
      }
    },
    collide() {
      const typed = pending;
      ed.close();
      if (typed) T.add([g.shifted({ ...sized(last, c), id: crypto.randomUUID().toUpperCase() }, 0, last.box[1][1] + 12)], { choose: false });
    },
    check() {
      if (!done && T.current()?.items.find((x) => x.id === t.id) !== last) T.current() ? ed.collide() : ed.close();
    },
    done() {
      if (pending) ed.draft();
      if (!done) ed.close();
    },
    close() {
      done = true;
      clearTimeout(saver);
      box.remove();
      board.editor = null;
      setSkip([]);
      T.refresh();
    },
    bar() {
      const s = c.data[row][col].style, b = (i, label, k, v) => btn(i, label, () => modify({ [k]: v ?? !s[k] }), { on: v === undefined ? s[k] : s[k] === v });
      return [
        h("div", { class: "row" }, h("b", {}, "Tabelle " + String.fromCharCode(65 + (col % 26)) + (row + 1)), drop("Tab: " + (ed.extend ? "Spalte" : "Zeile"), () => [["Zeile am Ende", () => ((ed.extend = false), T.refresh())], ["Neue Spalte", () => ((ed.extend = true), T.refresh())]]),
          "speechSynthesis" in window && btn("speak", "Zelle vorlesen", () => speak(c.data[row][col].value)), say("+ Zeile", { onclick: () => insert(false) }), say("+ Spalte", { onclick: () => insert(true) }),
          drop("Entfernen", () => [["Zeile entfernen", () => remove(false), { disabled: c.data.length < 2 }], ["Spalte entfernen", () => remove(true), { disabled: c.widths.length < 2 }]]), say("Fertig", { class: "main", onclick: () => ed.done() })),
        h("div", { class: "row" }, drop("Für: " + ed.scope, () => ["Zelle", "Zeile", "Spalte", "Tabelle"].map((x) => [x, () => ((ed.scope = x), T.refresh()), { checked: x === ed.scope }])),
          drop(s.face, () => faces.map((f) => [f, () => modify({ face: f })])), drop(String(s.size), () => sizes.filter((n) => n <= 72).map((n) => [String(n), () => modify({ size: n })])),
          b("bold", "Fett", "bold"), b("italic", "Kursiv", "italic"), b("underline", "Unterstreichen", "underline"), ["al", "ac", "ar"].map((i, n) => b(i, ["Links", "Zentriert", "Rechts"][n], "align", n)),
          h("label", {}, "Text", colorDot("Textfarbe", s.fg, (x) => modify({ fg: x }))), h("label", {}, "Füllung", colorDot("Füllfarbe", s.bg, (x) => modify({ bg: x }))),
          h("label", {}, "Breite", h("input", { type: "number", min: 45, max: 600, step: 10, value: Math.round(c.widths[col]), "aria-label": "Spaltenbreite", onchange: (e) => {
            c.widths[col] = Math.min(600, Math.max(45, +e.target.value || 138));
            rebuilt();
          } }))),
      ];
    },
  };
  const touch = () => {
    pending = true;
    saver ??= setTimeout(ed.draft, 1000);
  };
  const focus = () => areas[row * c.widths.length + col]?.focus({ preventScroll: true });
  const rebuilt = () => {
    ed.build();
    focus();
    touch();
    T.refresh();
  };
  function modify(v) {
    const all = ed.scope;
    c.data = c.data.map((r, i) => r.map((x, j) => ((all === "Tabelle" || (all === "Zeile" && i === row) || (all === "Spalte" && j === col) || (i === row && j === col)) ? { ...x, style: { ...x.style, ...v } } : x)));
    rebuilt();
  }
  function insert(column) {
    if (column) {
      c.widths.splice(col + 1, 0, c.widths[col]);
      for (const r of c.data) r.splice(col + 1, 0, cell(r[col].style));
      col++;
    } else {
      c.data.splice(row + 1, 0, c.data[row].map((x) => cell({ ...x.style, ...(row ? {} : { bold: false, bg: "FFFFFF" }) })));
      row++;
    }
    rebuilt();
  }
  function remove(column) {
    if (column) {
      c.widths.splice(col, 1);
      for (const r of c.data) r.splice(col, 1);
    } else c.data.splice(row, 1);
    row = Math.min(row, c.data.length - 1);
    col = Math.min(col, c.widths.length - 1);
    rebuilt();
  }
  function tab(back) {
    const n = c.widths.length, at = row * n + col + (back ? -1 : 1);
    if (at < 0) return;
    if (!back && col === n - 1 && ed.extend) return insert(true);
    if (at >= n * c.data.length) {
      row = c.data.length - 1;
      col = 0;
      return insert(false);
    }
    row = Math.floor(at / n);
    col = at % n;
    focus();
  }
  board.editor = ed;
  T.selection.clear();
  setSkip([t.id]);
  ed.build();
  focus();
  T.refresh();
}
