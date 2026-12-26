// Content of a page the way the app stores it: read, change and draw what the browser knows.
// Everything else of a page stays untouched. Sizes are points, colours six hex digits.
export const strokes = ["Stift", "Textmarker", "Marker"];
export const sizes = { Endlos: [595.28, 841.89], "A4 Hoch": [595.28, 841.89], "A4 Quer": [841.89, 595.28] };
const uid = () => crypto.randomUUID().toUpperCase();
const item = (kind, box, ink, more) => ({
  id: uid(), kind, box, points: [], value: "", asset: "", index: 1, locked: false, hidden: false,
  ink: { color: "000000", end: "00A991", gradient: false, width: 2.5, smooth: 25, enabled: true, ...ink }, ...more,
});
export function stroke(kind, points, ink) {
  const xs = points.map((p) => p[0]), ys = points.map((p) => p[1]), pad = ink.width / 2;
  const min = (l) => l.reduce((a, b) => Math.min(a, b)), max = (l) => l.reduce((a, b) => Math.max(a, b));
  const x = min(xs) - pad, y = min(ys) - pad;
  return item(kind, [[x, y], [max(xs) + pad - x, max(ys) + pad - y]], ink, { points: points.map((p) => [p[0] - x, p[1] - y]) });
}
const font = (t) => `${t.italic ? "italic " : ""}${t.bold ? "bold " : ""}${t.ink.width}px system-ui, sans-serif`;
let ruler;
// The same object with another text. Its box follows, the app measures again when it is edited there.
export function worded(t, value) {
  ruler ??= document.createElement("canvas").getContext("2d");
  ruler.font = font(t);
  const lines = value.split("\n"), size = t.ink.width;
  const height = Math.ceil(lines.length * size * 1.2);
  return {
    ...t, value,
    box: [t.box[0], [t.textWidth ?? Math.ceil(Math.max(...lines.map((l) => ruler.measureText(l).width))) + 6, t.role ? Math.max(size * 1.4, height) : height + 6]],
  };
}
export const text = (at, ink) => item("Text", [at, [0, 0]], ink);
// A new page with the heading of the app: title and date.
export function page(id, node, title, paper, grid, now = new Date()) {
  const date = now.toLocaleDateString("de-DE", { weekday: "long", day: "numeric", month: "long", year: "numeric" });
  const width = paper === "Endlos" ? 700 : sizes[paper][0] - 80;
  return {
    v: 1,
    page: {
      id: id.toUpperCase(), book: "", name: title || date, node: node.toUpperCase(), paper, grid,
      items: [
        item("Text", [[40, 30], [width, 17]], { width: 12 }, { role: "title", bold: true, textWidth: width, value: title }),
        item("Text", [[40, 55], [240, 17]], { width: 9, color: "5F6875" }, { role: "date", value: date }),
      ],
    },
  };
}
export const visible = (page, t) => !t.hidden && t.kind !== "Druckrahmen" && !page.off?.includes(t.layer ?? "Notizen");
// Only what looks the same here as in the app.
export function drawable(t) {
  if (t.angle || (t.sx ?? 1) !== 1 || (t.sy ?? 1) !== 1 || t.ink.gradient) return false;
  if (t.kind === "Text") return !t.rich && !t.formula && (!t.textWidth || !!t.role);
  return strokes.includes(t.kind) && !t.ink.tip && !t.ink.nib && !t.tiltWidths && !t.fill;
}
function smooth(t) {
  const p = t.points.map((q) => [...q]);
  if (t.ink.enabled && t.ink.smooth > 0)
    for (let i = 1; i < p.length - 1; i++) {
      const [a, q] = [p[i - 1], t.points[i]];
      const w = 1 - (0.88 * t.ink.smooth) / 100 / (1 + Math.hypot(q[0] - a[0], q[1] - a[1]) / 28);
      p[i] = [a[0] + (q[0] - a[0]) * w, a[1] + (q[1] - a[1]) * w];
    }
  return p;
}
export function paint(c, t) {
  c.save();
  c.translate(...t.box[0]);
  c.fillStyle = c.strokeStyle = "#" + t.ink.color;
  if (t.kind === "Text") {
    c.font = font(t);
    t.value.split("\n").forEach((l, i) => c.fillText(l, 0, t.ink.width * (0.97 + 1.2 * i)));
    if (t.role === "title") {
      c.fillStyle = "#bfc6d0";
      c.fillRect(0, t.box[1][1] + 2, t.box[1][0], 1);
    }
  } else {
    c.lineCap = c.lineJoin = "round";
    c.lineWidth = t.ink.width;
    if (t.kind === "Textmarker") {
      c.globalAlpha = 0.45;
      c.globalCompositeOperation = "multiply";
    }
    const p = smooth(t), end = p.at(-1);
    c.beginPath();
    c.moveTo(...p[0]);
    for (let i = 1; i < p.length - 1; i++) c.quadraticCurveTo(...p[i], (p[i][0] + p[i + 1][0]) / 2, (p[i][1] + p[i + 1][1]) / 2);
    c.lineTo(end[0] + 0.01, end[1]);
    c.stroke();
  }
  c.restore();
}
export function ruled(c, grid, [x, y, w, h], tint) {
  c.fillStyle = "#" + (tint ?? "FFFFFF");
  c.fillRect(x, y, w, h);
  const step = (5 * 72) / 25.4, from = (v) => Math.ceil(v / step) * step;
  c.fillStyle = "#bbcbdd";
  c.strokeStyle = "#d9e3ed";
  c.lineWidth = 0.5;
  c.beginPath();
  if (grid === "Punkte") {
    for (let a = from(x); a < x + w; a += step) for (let b = from(y); b < y + h; b += step) c.rect(a - 0.6, b - 0.6, 1.2, 1.2);
    return c.fill();
  }
  if (grid === "Karos") for (let a = from(x); a < x + w; a += step) c.moveTo(a, y), c.lineTo(a, y + h);
  if (grid === "Karos" || grid === "Linien") for (let b = from(y); b < y + h; b += step) c.moveTo(x, b), c.lineTo(x + w, b);
  c.stroke();
}
export function hit(t, [x, y], radius) {
  const [[a, b], [w, h]] = t.box, [mx, my] = [a + w / 2, b + h / 2];
  const turn = -(t.angle ?? 0), [dx, dy] = [x - mx, y - my], [sx, sy] = [t.sx ?? 1, t.sy ?? 1];
  x = (dx * Math.cos(turn) - dy * Math.sin(turn)) / sx + w / 2;
  y = (dx * Math.sin(turn) + dy * Math.cos(turn)) / sy + h / 2;
  radius /= Math.max(0.01, Math.min(Math.abs(sx), Math.abs(sy)));
  if (x < -radius || y < -radius || x > w + radius || y > h + radius) return false;
  if (!strokes.includes(t.kind)) return true;
  return t.points.some((q, i) => {
    const p = t.points[Math.max(0, i - 1)], [ex, ey] = [q[0] - p[0], q[1] - p[1]];
    const u = Math.max(0, Math.min(1, ((x - p[0]) * ex + (y - p[1]) * ey) / Math.max(1e-5, ex * ex + ey * ey)));
    return Math.hypot(x - p[0] - u * ex, y - p[1] - u * ey) < radius + t.ink.width / 2;
  });
}
const same = (a, b) => a === b || JSON.stringify(a) === JSON.stringify(b);
// Somebody else saved the page first. Both changes stay, of a text changed twice there are two.
export function merge(base, mine, theirs) {
  const [b, m, t] = [base, mine, theirs].map((l) => new Map(l.map((x) => [x.id, x])));
  const result = [];
  for (const x of theirs) {
    const own = m.get(x.id), old = b.get(x.id);
    if (!own) {
      if (!old || !same(old, x)) result.push(x);
    } else if (old && same(x, old)) result.push(own);
    else {
      result.push(x);
      if (!same(own, x) && !(old && same(own, old))) result.push({ ...own, id: uid() });
    }
  }
  for (const x of mine) if (!t.has(x.id) && !(b.has(x.id) && same(b.get(x.id), x))) result.push(x);
  return result;
}
// Compares with what the picture shows: what to leave out of it, and what to draw on top.
export function changes(seen, page) {
  const now = new Map(page.items.filter((t) => visible(page, t)).map((t) => [t.id, t]));
  return {
    hidden: new Set([...seen].filter(([id, t]) => now.get(id) !== t).map(([id]) => id)),
    fresh: [...now.values()].filter((t) => seen.get(t.id) !== t),
  };
}
// What the picture shows. Objects that did not change since are the ones of the page itself.
export function pictured(before, page) {
  const now = new Map(page.items.map((t) => [t.id, t]));
  return new Map((before?.items ?? []).filter((t) => visible(before, t)).map((t) => [t.id, same(now.get(t.id), t) ? now.get(t.id) : t]));
}

// Leaves out single objects of a page picture. The app marks every object, in the order of `ids`.
// Only painting is skipped: colours and clipping set inside a mark are also valid after it.
const paints = ["showText", "showSpacedText", "nextLineShowText", "nextLineSetSpacingShowText", "shadingFill",
  "paintImageMaskXObject", "paintImageMaskXObjectGroup", "paintImageXObject", "paintInlineImageXObject",
  "paintInlineImageXObjectGroup", "paintImageXObjectRepeat", "paintImageMaskXObjectRepeat", "paintSolidColorImageMask", "rawFillPath"];
export function without(OPS, list, ids, hidden) {
  const painting = new Set(paints.map((n) => OPS[n]));
  let form = 0, depth = 0, n = 0, skip = false;
  return (i) => {
    const op = list().fnArray[i];
    if (op === OPS.paintFormXObjectBegin) form++;
    else if (op === OPS.paintFormXObjectEnd) form--;
    else if (form) {
      // A picture inside a picture has marks of its own.
    } else if (op === OPS.beginMarkedContentProps || op === OPS.beginMarkedContent) {
      if (!depth++) skip = hidden.has(ids[n++]);
    } else if (op === OPS.endMarkedContent && depth && !--depth) skip = false;
    if (!skip) return true;
    // A path without painting is only used for clipping.
    if (op === OPS.constructPath) return list().argsArray[i][0] === OPS.endPath;
    return !painting.has(op);
  };
}
