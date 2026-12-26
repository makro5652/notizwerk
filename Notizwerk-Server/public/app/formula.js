// Draws the formulas of the app, see Formula.swift. A box is { width, height, axis, paint(c, x, y) },
// axis is the common horizontal line of operators and fraction bars.
import { width } from "./text.js";

const group = (children, width, height, axis) => ({ width, height, axis, paint: (c, x, y) => children.forEach(([b, dx, dy]) => b.paint(c, x + dx, y + dy)) });
function glyph(text, size, italic = false) {
  const css = `${italic ? "italic " : ""}${size}px "Times New Roman", Tinos, "Liberation Serif", serif`, inset = size * (italic ? 0.065 : 0.03);
  return {
    width: width(css, text) + 2 * inset, height: size * 1.1499, axis: size * (0.8911 - 0.26),
    paint(c, x, y) {
      c.font = css;
      c.fillText(text, x + inset, y + Math.round(size * 0.8911));
    },
  };
}
function row(parts) {
  const axis = Math.max(0, ...parts.map((b) => b.axis)), height = axis + Math.max(0, ...parts.map((b) => b.height - b.axis));
  let x = 0;
  return group(parts.map((b) => [b, (x += b.width) - b.width, axis - b.axis]), x, height, axis);
}
function line(c, points, thickness, x, y) {
  c.beginPath();
  points.forEach(([dx, dy], i) => (i ? c.lineTo(x + dx, y + dy) : c.moveTo(x + dx, y + dy)));
  c.lineWidth = thickness;
  c.lineCap = "butt";
  c.lineJoin = "miter";
  c.stroke();
}
function over(upper, lower, em) {
  const width = Math.max(upper.width, lower.width) + em * 0.42, axis = upper.height + em * 0.1, y = axis + em * 0.1;
  const body = group([[upper, (width - upper.width) / 2, 0], [lower, (width - lower.width) / 2, y]], width, y + lower.height, axis);
  return { ...body, paint: (c, x, y) => (body.paint(c, x, y), line(c, [[em * 0.06, axis], [width - em * 0.06, axis]], em * 0.055, x, y)) };
}
function radical(inner, em, index) {
  const x = Math.max(0, (index?.width ?? 0) - em * 0.28), w = x + em * 0.72 + inner.width + em * 0.1, h = inner.height + em * 0.19;
  return {
    width: w, height: h, axis: inner.axis + em * 0.19,
    paint(c, left, top) {
      inner.paint(c, left + x + em * 0.72, top + em * 0.19);
      index?.paint(c, left, top);
      line(c, [[x, h * 0.6], [x + em * 0.15, h * 0.53], [x + em * 0.32, h * 0.93], [x + em * 0.62, em * 0.06], [w, em * 0.06]], em * 0.055, left, top);
    },
  };
}
function scripts(base, upper, lower, limits) {
  const w = Math.max(upper?.width ?? 0, lower?.width ?? 0), total = limits ? Math.max(w, base.width) : base.width + w;
  const top = Math.max(0, (upper?.height ?? 0) - (limits ? 0 : base.axis * 0.64));
  const bottom = top + (limits ? base.height : Math.max(base.axis + base.height * 0.16, base.height * 0.64));
  const items = [[base, limits ? (total - base.width) / 2 : 0, top]];
  if (upper) items.push([upper, limits ? (total - upper.width) / 2 : base.width, 0]);
  if (lower) items.push([lower, limits ? (total - lower.width) / 2 : base.width, bottom]);
  return group(items, total, Math.max(top + base.height, bottom + (lower?.height ?? 0)), top + base.axis);
}
function matrix(rows, em) {
  const n = Math.max(...rows.map((r) => r.length)), widths = Array.from({ length: n }, (_, i) => Math.max(0, ...rows.map((r) => r[i]?.width ?? 0))), items = [];
  let y = 0;
  for (const cells of rows) {
    const r = row(cells);
    let x = 0;
    cells.forEach((b, i) => {
      items.push([b, x + (widths[i] - b.width) / 2, y + r.axis - b.axis]);
      x += widths[i] + em * 0.6;
    });
    y += r.height + em * 0.2;
  }
  const h = y - em * 0.2;
  return group(items, widths.reduce((a, b) => a + b, 0) + (n - 1) * em * 0.6, h, h / 2);
}

const symbols = {
  times: "×", cdot: "·", div: "÷", plusminus: "±", minusplus: "∓", "+-": "±", "-+": "∓", "<=": "≤", ">=": "≥", "<>": "≠", "!=": "≠", approx: "≈", neq: "≠", le: "≤", ge: "≥",
  equiv: "≡", infinity: "∞", infty: "∞", in: "∈", notin: "∉", subset: "⊂", union: "∪", intersection: "∩", rightarrow: "→", leftarrow: "←", leftrightarrow: "↔", "->": "→", "=>": "⇒",
  partial: "∂", nabla: "∇", setR: "ℝ", setN: "ℕ", setZ: "ℤ", setQ: "ℚ", setC: "ℂ", sum: "∑", prod: "∏", int: "∫", "-": "−", "*": "·", pi: "π",
};
"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega".split(" ").forEach((n, i) => (symbols["%" + n] = "αβγδεζηθικλμνξοπρστυφχψω"[i]));
const padded = new Set("= + − × · ÷ ± ∓ ≤ ≥ < > ≠ ≈ → ↔ ⇒ ∈".split(" "));
const ends = ["", "}", ")", "]", "#", "##"];
const fail = (text) => {
  throw Error(text);
};
// The box of a formula. Throws a German sentence if the term is not complete.
export function formula(source, size) {
  if (!source.trim()) fail("Term eingeben");
  if (source.length > 4096) fail("Der Term ist zu lang.");
  const tokens = (source.match(/"[^"]*"|%?[A-Za-z]+|[0-9]+(?:[.,][0-9]+)?|##|<=|>=|<>|!=|\+-|-\+|->|=>|\S/gu) ?? []).filter((t) => t !== "left" && t !== "right");
  if (tokens.length > 512) fail("Bitte den Term aufteilen.");
  let pos = 0;
  const now = () => tokens[pos] ?? "", take = () => tokens[pos++] ?? "";
  function sequence(em, depth) {
    const rows = [];
    let parts = [];
    while (!ends.includes(now())) {
      if (now() === "newline") {
        if (!parts.length) fail("Leere Formelzeile");
        take();
        rows.push([row(parts)]);
        parts = [];
        continue;
      }
      let base = term(em, depth);
      if (now() === "over") take(), (base = over(base, term(em, depth), em));
      parts.push(base);
    }
    if (!parts.length) fail("Ein Ausdruck fehlt.");
    return rows.length ? matrix([...rows, [row(parts)]], em) : row(parts);
  }
  function term(em, depth) {
    const limits = ["sum", "prod", "int", "lim"].includes(now()), base = atom(em, depth);
    let upper, lower;
    while (["^", "_", "sup", "sub", "from", "to"].includes(now())) {
      const up = ["^", "sup", "to"].includes(take());
      if (up ? upper : lower) fail("Doppelter Index. Bitte mit { } gruppieren.");
      const arg = atom(Math.max(6, em * 0.68), depth + 1);
      if (up) upper = arg;
      else lower = arg;
    }
    return upper || lower ? scripts(base, upper, lower, limits) : base;
  }
  function atom(em, depth) {
    if (depth >= 36) fail("Zu viele verschachtelte Gruppen.");
    if ([...ends, "^", "_", "over", "from", "to", "sup", "sub", "newline"].includes(now())) fail("Ein Ausdruck fehlt.");
    const word = take(), close = { "{": "}", "(": ")", "[": "]" }[word];
    if (close) {
      const content = sequence(em, depth + 1);
      if (now() !== close) fail(`„${close}“ fehlt.`);
      take();
      if (word === "{") return content;
      const scale = Math.max(em, content.height * 0.95);
      return row([glyph(word, scale), content, glyph(close, scale)]);
    }
    if (word === "frac") return over(atom(em, depth + 1), atom(em, depth + 1), em);
    if (word === "sqrt") return radical(atom(em, depth + 1), em);
    if (word === "nroot") {
      const index = atom(Math.max(6, em * 0.55), depth + 1);
      return radical(atom(em, depth + 1), em, index);
    }
    if (word === "matrix" || word === "stack") {
      if (take() !== "{") fail(`Nach ${word} fehlt { … }.`);
      const rows = [];
      for (let cells = []; ; ) {
        cells.push(sequence(em, depth + 1));
        if (now() === "#" && word === "matrix") {
          take();
          continue;
        }
        if (rows.length && rows[0].length !== cells.length) fail("Die Matrixzeilen brauchen gleich viele Spalten.");
        rows.push(cells);
        cells = [];
        const sign = take();
        if (sign === "}") return matrix(rows, em);
        if (sign !== "##" && !(sign === "#" && word === "stack")) fail("„}“ fehlt.");
      }
    }
    if (word.startsWith('"')) return word.length < 2 ? fail("Anführungszeichen schließen.") : glyph(word.slice(1, -1), em);
    const greek = word.startsWith("%") && symbols[word.toLowerCase()];
    if (greek) return glyph(word === word.toUpperCase() ? greek.toUpperCase() : greek, em);
    const mapped = Object.hasOwn(symbols, word) ? symbols[word] : word;
    return glyph(padded.has(mapped) ? `\u2009${mapped}\u2009` : mapped, ["sum", "prod", "int"].includes(word) ? em * 1.5 : em, /^\p{L}$/u.test(word));
  }
  const value = sequence(size, 0);
  if (now()) fail(`Unerwartetes Zeichen „${now()}“`);
  if (!(value.width < 20000 && value.height < 20000)) fail("Die Formel ist zu groß.");
  return value;
}
