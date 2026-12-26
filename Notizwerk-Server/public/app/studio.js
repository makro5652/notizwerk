// Brush studio and formula editor.
import { ask, btn, colorDot, h, menu, say, sheet, toast } from "./dom.js";
import { own, setOwn, uid } from "./store.js";
import { finish, drawItem, measure } from "./render.js";
import { formula } from "./formula.js";
import { spot } from "./canvas.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
const { board } = T;

const tips = { Tusche: 6, Bandzug: 14, Borsten: 20, Kohle: 14, Kreide: 12, Lasur: 36, Airbrush: 42, Sprühfarbe: 38, Perlen: 12, Striche: 8, Schraffur: 12, Welle: 14, Doppelspur: 10, Kreuze: 12, Sterne: 24, Licht: 21 };
const groups = { Malen: Object.keys(tips).slice(0, 8), Muster: Object.keys(tips).slice(8) };
const tipInk = (tip) => ({
  color: board.inks.Stift.color, end: board.inks.Stift.end, gradient: false, enabled: true, tip, width: tips[tip], smooth: 36, nib: "studio", presetTool: "Stift", pressure: true,
  opacity: { Lasur: 0.47, Airbrush: 0.72 }[tip] ?? 1, spacing: { Striche: 1.32, Sterne: 1.32, Perlen: 1.32, Kreuze: 1.32, Schraffur: 0.46 }[tip] ?? 0.17, texture: 0.58, taper: tip === "Tusche" ? 0.65 : 0,
});
export function sample(ink, w, hh) {
  const c = h("canvas", { width: w * 2, height: hh * 2, style: { width: w + "px", height: hh + "px" } }), k = c.getContext("2d");
  const width = Math.min(hh * 0.48, ink.width), pad = width * 0.65 + 3;
  k.scale(2, 2);
  drawItem(k, finish(g.make("Stift", [[0, 0], [0, 0]], { ink: { ...ink, width }, points: Array.from({ length: 65 }, (_, i) => [pad + (i / 64) * (w - 2 * pad), hh / 2 + Math.sin((i / 64) * 6.28) * hh * 0.19]) })), null);
  return c;
}
let group = "Malen", mine = null;
export const choose = (ink) => {
  board.inks = { ...board.inks, Stift: ink };
  T.set({ tool: "Stift", pen: "" });
};
export function studio(close) {
  const ink = board.inks.Stift;
  if (mine === null) {
    mine = [];
    own("brushes", []).then((l) => ((mine = l), T.refresh()));
  }
  const setInk = (v) => {
    board.inks = { ...board.inks, Stift: { ...board.inks.Stift, ...v } };
    T.set({});
  };
  const slider = (label, key, min, max, fallback, show) => {
    const v = ink[key] ?? fallback, out = h("output", {}, show(v));
    return h("label", { class: "slide" }, h("span", {}, label, out), h("input", { type: "range", min, max, step: (max - min) / 200, value: v, oninput: (e) => (out.textContent = show(+e.target.value)), onchange: (e) => setInk({ [key]: +e.target.value }) }));
  };
  const pc = (v) => Math.round(v * 100) + " %", pt = (v) => v.toFixed(1).replace(".", ",") + " pt";
  const list = group === "Eigene" ? mine : groups[group].map((n) => ({ name: n, ink: tipInk(n) }));
  return [
    h("header", {}, h("h2", {}, "Pinselstudio"), btn("close", "Pinselstudio schließen", close)),
    h("div", { class: "row" }, btn("brush", "Pinsel", () => (ink.tip ? T.tool("Stift") : choose(tipInk("Tusche"))), { on: board.tool === "Stift" }), [["Pipette", "pipette"], ["Fläche füllen", "fill"], ["Verformen", "warp"], ["Radierer", "eraser"]].map(([n, i]) => btn(i, n, () => T.tool(n), { on: board.tool === n }))),
    board.tool === "Verformen" && h("label", { class: "slide" }, h("span", {}, "Verformen · Radius"), h("input", { type: "range", min: 8, max: 160, value: board.warp, onchange: (e) => T.set({ warp: +e.target.value }) })),
    board.tool === "Fläche füllen" && h("p", { class: "dim" }, "In eine geschlossene Form klicken. Mit ⌥ die Füllung entfernen."),
    h("div", { class: "well" }, sample(ink, 236, 54)),
    h("div", { class: "row" }, colorDot("Farbe", ink.color, (color) => setInk({ color })), h("label", { class: "row" }, h("input", { type: "checkbox", checked: ink.gradient, onchange: (e) => setInk({ gradient: e.target.checked }) }), "Farbverlauf"), ink.gradient && colorDot("Endfarbe", ink.end, (end) => setInk({ end }))),
    h("div", { class: "tabs" }, [...Object.keys(groups), "Eigene"].map((n) => say(n, { class: n === group ? "on" : "", "aria-pressed": String(n === group), onclick: () => ((group = n), T.refresh()) }))),
    h("div", { class: "brushes" }, list.map((b, i) => h("button", { type: "button", class: ink.tip === b.ink.tip && group !== "Eigene" ? "on" : "", onclick: () => choose({ ...b.ink, ...(group === "Eigene" ? {} : { color: ink.color }) }), oncontextmenu: (e) => {
      e.preventDefault();
      if (group === "Eigene") menu(e.currentTarget, [["Pinsel löschen", () => ((mine = mine.filter((_, j) => j !== i)), setOwn("brushes", mine), T.refresh()), { danger: true, icon: "trash" }]]);
    } }, h("div", { class: "well" }, sample({ ...b.ink, color: "20404A" }, 104, 36)), b.name)), group === "Eigene" && !mine.length && h("p", { class: "dim" }, "Unten kannst du deinen Pinsel speichern.")),
    slider("Größe", "width", 0.5, 96, 6, pt), slider("Deckkraft", "opacity", 0.02, 1, 1, pc),
    ink.tip && [slider("Abstand", "spacing", 0.06, 3, 0.17, pc), slider("Verjüngung", "taper", 0, 1, 0, pc), slider("Körnung", "texture", 0, 1, 0.58, pc)],
    slider("Glättung", "smooth", 0, 100, 36, (v) => Math.round(v) + " %"),
    h("label", { class: "row" }, h("input", { type: "checkbox", checked: !!ink.pressure, onchange: (e) => setInk({ pressure: e.target.checked }) }), "Stiftdruck"),
    h("label", { class: "slide" }, h("span", {}, "Spiegeln"), h("select", { onchange: (e) => T.set({ mirror: e.target.value }) }, ["Aus", "Links/rechts", "Oben/unten", "Vierfach"].map((n) => h("option", { selected: n === board.mirror }, n)))),
    say("Pinsel speichern …", { onclick: async () => {
      const name = await ask("Name des Pinsels", ink.tip ?? "", { action: "Speichern" });
      if (!name) return;
      mine = [...mine.filter((b) => b.name !== name), { name, ink: board.inks.Stift }];
      await setOwn("brushes", mine);
      group = "Eigene";
      T.refresh();
    } }),
  ];
}

const samples = { Bruch: "{a + b} over {c + d}", Wurzel: "sqrt {a^2 + b^2}", "Potenz und Index": "x_1^2 + x_2^2", Lösungsformel: "x_{1,2} = {-b +- sqrt {b^2 - 4 a c}} over {2 a}", Summe: "sum from {i=1} to n i^2", Integral: "int from 0 to 1 x^2 dx = 1 over 3", Matrix: "( matrix {a # b ## c # d} )", Trigonometrie: "sin (%alpha) = a over c", Chemie: "2 H_2 + O_2 rightarrow 2 H_2 O", Reaktionsgleichung: "Ca^{2+} + 2 Cl^- rightarrow CaCl_2", "N-te Wurzel": "nroot 3 {x + 1}", Mehrzeilig: "a^2 + b^2 = c^2 newline c = sqrt {a^2 + b^2}" };
export function editFormula(t) {
  if (T.locked()) return toast(T.locked());
  const source = h("textarea", { rows: 3, value: t?.value ?? "", "aria-label": "Term" }), size = h("input", { type: "number", min: 8, max: 96, value: t?.ink.width ?? 22, "aria-label": "Schriftgröße" });
  const view = h("canvas", { class: "formula" }), note = h("p", { class: "dim", role: "status" });
  const draw = () => {
    const W = 420, H = 130, k = view.getContext("2d");
    view.width = W * 2;
    view.height = H * 2;
    try {
      const f = formula(source.value, +size.value || 22), z = Math.min(2, ((W - 12) * 2) / f.width, ((H - 8) * 2) / f.height);
      k.setTransform(z, 0, 0, z, W - (f.width * z) / 2, H - (f.height * z) / 2);
      k.fillStyle = k.strokeStyle = "#000";
      k.textBaseline = "alphabetic";
      f.paint(k, 0, 0);
      note.textContent = "";
      return true;
    } catch (e) {
      note.textContent = e.message;
      return false;
    }
  };
  const save = () => {
    if (!draw()) return;
    const base = t ?? g.make("Text", [spot(), [0, 0]], { ink: { color: board.text.color } });
    const next = { ...base, formula: true, value: source.value, ink: { ...base.ink, width: Math.min(96, Math.max(8, +size.value || 22)) } }, c = g.middle(base), m = measure(next);
    next.box = [[c[0] - m[0] / 2, c[1] - m[1] / 2], m];
    d.close();
    t ? T.changeItems([t], () => next) : T.add([{ ...next, id: uid() }]);
  };
  source.addEventListener("input", draw);
  size.addEventListener("input", draw);
  const d = sheet("Formel", [h("div", { class: "well" }, view), note, source, h("div", { class: "row" }, h("label", { class: "row" }, "Größe", size), h("button", { type: "button", class: "drop", onclick: (e) => menuIn(e.currentTarget) }, "Vorlagen")), h("div", { class: "samples", hidden: true }, Object.entries(samples).map(([n, s]) => say(n, { onclick: () => ((source.value = source.value.trim() ? source.value + " " + s : s), draw()) }))), h("footer", {}, say(t ? "Ändern" : "Einfügen", { class: "main", onclick: save }))]);
  const menuIn = (b) => (b.parentElement.nextSibling.hidden = !b.parentElement.nextSibling.hidden);
  draw();
  source.focus();
}
