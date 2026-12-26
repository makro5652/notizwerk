// Lays out and draws text like NSAttributedString.draw: same line heights, wrapping, indents and tabs.
import { color } from "./format.js";

// Ascent, descent and leading for size 1, as macOS reports them. Lines then fit the boxes of the app everywhere.
const metrics = {
  System: [0.9668, 0.2109, 0], Mono: [0.9668, 0.2109, 0], "Times New Roman": [0.8911, 0.2163, 0.0425], "Helvetica Neue": [0.952, 0.213, 0.028], "Helvetica Neue bold": [0.975, 0.217, 0.029],
  Arial: [0.9053, 0.2119, 0.0327], Georgia: [0.917, 0.2192, 0], "Courier New": [0.8325, 0.3003, 0], Menlo: [0.9282, 0.2358, 0],
  "Avenir Next": [1, 0.366, 0], "Comic Sans MS": [1.1021, 0.2915, 0],
  Helvetica: [0.77, 0.23, 0], Times: [0.75, 0.25, 0], Verdana: [1.0054, 0.21, 0], Futura: [1.0386, 0.2598, 0.0298], Optima: [0.919, 0.268, 0.025], Didot: [0.9409, 0.299, 0.024],
  Chalkboard: [0.9801, 0.2829, 0.0133], Chalkduster: [0.9801, 0.2829, 0.0133], Monaco: [1, 0.25, 0.0835], Copperplate: [0.763, 0.248, 0.019],
};
const stacks = {
  System: '-apple-system, system-ui, "Segoe UI", Roboto, sans-serif', Mono: 'ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace',
};
let ruler;
// Not an OffscreenCanvas: Firefox leaves out the letter spacing of the system font there.
const measuring = () => (ruler ??= document.createElement("canvas").getContext("2d"));
const family = (face) => {
  if (stacks[face]) return stacks[face];
  const guess = face.replace(/-.*$/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
  const kind = /Courier|Menlo|Mono|Consolas|Andale/.test(face) ? "monospace" : /Times|Georgia|Palatino|Garamond|Baskerville|Didot|Serif|Cambria/.test(face) ? "serif" : "sans-serif";
  return [...new Set([face, guess])].map((n) => JSON.stringify(n)).join(", ") + ", " + kind;
};
export const font = (r) => `${r.italic ? "italic " : ""}${r.weight ?? (r.bold ? 700 : 400)} ${r.size}px ${family(r.face ?? "System")}`;
function height(r) {
  const face = r.face ?? "System";
  let m = (r.bold && metrics[face + " bold"]) || metrics[face];
  if (!m) {
    const c = measuring();
    c.font = font({ ...r, size: 100 });
    const { fontBoundingBoxAscent: a, fontBoundingBoxDescent: d } = c.measureText("x");
    m = metrics[face] = [(a || 95) / 100, (d || 23) / 100, 0];
  }
  return m.map((v) => v * r.size);
}
const widths = new Map();
export function width(css, text) {
  const key = css + "\n" + text;
  let w = widths.get(key);
  if (w === undefined) {
    const c = measuring();
    if (c.font !== css) c.font = css;
    w = c.measureText(text).width;
    if (widths.size > 20000) widths.clear();
    widths.set(key, w);
  }
  return w;
}

// Firefox sets the system font of the Mac up to 0.7 percent wider than the app. Lines may stick out by that much,
// so that they break at the same words. 304.1 is the width in the app.
let slack;
const wider = () => (slack ??= ((v) => (v > 1 && v < 1.02 ? v - 1 : 0))(width(font({ size: 18 }), "Größe, Übung und Maß: unterstrichen") / 304.1));

const tab = 28;
// Runs as in rtf.js. Without `limit` only line ends break. Result: { width, height, parts }.
export function layout(runs, limit = Infinity, leading = true) {
  const out = { width: 0, height: 0, parts: [] }, edge = limit * (1 + wider()) + 0.01;
  const paragraphs = [[]];
  runs.forEach((run) =>
    run.text.split("\n").forEach((text, i) => {
      // An empty line is as high as the text of its line end.
      if (i) paragraphs.at(-1).end ??= run, paragraphs.push([]);
      if (text) paragraphs.at(-1).push({ run, text });
      else if (!paragraphs.at(-1).length) paragraphs.at(-1).empty = run;
    }));
  for (const list of paragraphs) {
    const first = list[0]?.run ?? list.end ?? list.empty ?? runs.at(-1);
    if (!first) continue;
    const indent = first.indent ?? 0, rest = indent + (first.hang ?? 0), multiple = first.line ?? 1, { align } = first;
    let line = [], x = indent, start = indent;
    const finish = (last) => {
      while (!last && line.length && line.at(-1).space) line.pop();
      let up = 0, down = 0, lead = 0;
      for (const { run } of line.length ? line : [{ run: first }]) {
        const [a, d, l] = height(run), shift = 0.45 * run.size;
        up = Math.max(up, Math.round(a + (run.sup === 1 ? Math.ceil(shift) : 0)));
        down = Math.max(down, Math.round(d + (run.sup === -1 ? Math.round(shift) : 0)));
        lead = Math.max(lead, leading ? l : 0);
      }
      const end = line.findLast((p) => !p.space), used = end ? end.x + end.w : start;
      const free = Number.isFinite(limit) ? Math.max(0, limit - used) : 0;
      const spread = align === "justify" && !last ? free / Math.max(1, line.filter((p) => p.space).length) : 0;
      let shift = align === "center" ? free / 2 : align === "right" ? free : 0;
      const top = out.height, base = top + multiple * (up + down) - down;
      let before;
      for (const p of line) {
        p.x += shift;
        if (p.space) shift += spread;
        const { run } = p;
        // Neighbours are drawn together, which keeps the spacing between their letters.
        if (before?.run === run && !spread && !p.tab && !before.tab) {
          before.text += p.text;
          before.w = p.x + p.w - before.x;
        } else {
          const y = base - (run.sup === 1 ? Math.ceil(0.45 * run.size) : run.sup === -1 ? -Math.round(0.45 * run.size) : 0);
          before = { run, css: p.css, text: p.text, tab: p.tab, x: p.x, w: p.w + (p.space ? spread : 0), y, top, height: multiple * (up + down) + lead };
          out.parts.push(before);
        }
      }
      out.width = Math.max(out.width, used);
      out.height = top + multiple * (up + down) + lead;
      line = [];
      x = start = rest;
    };
    // Words may consist of parts with different looks, so breaks are searched in the whole paragraph.
    const text = list.map((p) => p.text).join(""), words = text.match(/\u2028|\t|[ \u3000]|[^\s\u3000\-–—/]*[-–—/]+|[^\s\u3000\-–—/]+|\s/g) ?? [];
    let at = 0, piece = 0, used = 0;
    for (const word of words) {
      const parts = [];
      for (let left = word.length; left; ) {
        const p = list[piece], n = Math.min(left, p.text.length - used);
        parts.push({ run: p.run, css: font(p.run), text: p.text.slice(used, used + n) });
        left -= n;
        used += n;
        if (used === p.text.length) piece++, (used = 0);
      }
      at += word.length;
      if (word === "\u2028") {
        finish(true);
        continue;
      }
      if (word === "\t") {
        const next = (Math.floor(x / tab + 0.001) + 1) * tab;
        line.push({ ...parts[0], text: "", x, w: next - x, space: true, tab: true });
        x = next;
        continue;
      }
      const space = /^\s$/.test(word) && word !== "\u00a0";
      let w = 0;
      for (const p of parts) w += p.w = width(p.css, p.text);
      if (!space && x + w > edge && line.length) finish(false);
      if (!space && x + w > edge) {
        // Longer than a line: broken between letters.
        for (const p of parts)
          for (const letter of p.text.match(/\P{M}\p{M}*/gsu) ?? []) {
            const w = width(p.css, letter);
            if (x + w > limit && line.length) finish(false);
            line.push({ ...p, text: letter, x, w });
            x += w;
          }
        continue;
      }
      for (const p of parts) {
        line.push({ ...p, x, space });
        x += p.w;
      }
    }
    finish(true);
  }
  return out;
}
export function paint(c, { parts }, x, y) {
  c.textBaseline = "alphabetic";
  c.textAlign = "left";
  for (const p of parts)
    if (p.run.back) {
      c.fillStyle = color(p.run.back);
      c.fillRect(x + p.x, y + p.top, p.w, p.height);
    }
  for (const { run, css, text, x: left, y: base, w } of parts) {
    // The app shows links in the link colour of the system.
    c.fillStyle = run.link ? "#0068da" : color(run.color);
    if (text) {
      c.font = css;
      c.fillText(text, x + left, y + base);
    }
    const thick = Math.max(0.5, run.size * 0.08);
    if (run.underline) c.fillRect(x + left, y + base + run.size * 0.03, w, thick);
    if (run.strike) c.fillRect(x + left, y + base - run.size * 0.29, w, thick);
  }
}
