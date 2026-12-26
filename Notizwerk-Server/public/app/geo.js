// Geometry of the objects on a sheet. Points are [x, y], boxes [[x, y], [width, height]] as in the app.
import { uid } from "./store.js";
import { apply, bounds, filtered, finish, inverse, isMedia, isStroke, matrix, papers, strokes, visible } from "./format.js";
import { brushSamples, strokeWidths } from "./brushes.js";

export { apply, inverse, isMedia, isStroke, matrix, strokes, visible };
export const mm = 72 / 25.4;
export const isText = (t) => t.kind === "Text" && !t.formula;
export const sizes = papers, a4 = papers["A4 Hoch"];
export const sides = { Dreieck: 3, Quadrat: 4, Fünfeck: 5, Sechseck: 6 };
export const paperBox = (page) => (sizes[page.paper] ? [0, 0, ...sizes[page.paper]] : null);
export const baseInk = { color: "000000", end: "00A991", gradient: false, width: 2.5, smooth: 25, enabled: true };
// All fields the app needs to read an object.
export const make = (kind, box, more = {}) => ({
  id: uid(), kind, box, points: [], value: "", asset: "", index: 1, locked: false, hidden: false, ...more,
  ink: { ...baseInk, ...more.ink },
});
export const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

export const shifted = (t, dx, dy) => ({ ...t, box: [[t.box[0][0] + dx, t.box[0][1] + dy], t.box[1]] });
export const middle = (t) => [t.box[0][0] + t.box[1][0] / 2, t.box[0][1] + t.box[1][1] / 2];
export const within = ([x, y, w, h], p) => p[0] >= x && p[1] >= y && p[0] <= x + w && p[1] <= y + h;
export const touches = (a, b) => a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3];
export function union(list) {
  if (!list.length) return null;
  const x = Math.min(...list.map((b) => b[0])), y = Math.min(...list.map((b) => b[1]));
  return [x, y, Math.max(...list.map((b) => b[0] + b[2])) - x, Math.max(...list.map((b) => b[1] + b[3])) - y];
}
export const hull = (items) => union(items.map(bounds));
export const rectOf = (a, b) => [[Math.min(a[0], b[0]), Math.min(a[1], b[1])], [Math.abs(a[0] - b[0]), Math.abs(a[1] - b[1])]];
export const extent = (page) => hull(page.items.filter((t) => visible(page, t) && !t.hidden && t.kind !== "Druckrahmen"));

// Turned and scaled around a point of the sheet.
export function around(t, pivot, by = 0, factor = 1) {
  const [x, y] = middle(t), [dx, dy] = [x - pivot[0], y - pivot[1]], [cos, sin] = [Math.cos(by) * factor, Math.sin(by) * factor];
  return {
    ...shifted(t, pivot[0] + dx * cos - dy * sin - x, pivot[1] + dx * sin + dy * cos - y),
    angle: ((t.angle ?? 0) + by) % (2 * Math.PI), sx: (t.sx ?? 1) * factor, sy: (t.sy ?? 1) * factor,
  };
}
// Keeps a place of the sheet where the text starts, whatever its new size is.
export const origin = (t) => apply(matrix(t), t.box[0]);
export function pinned(t, p) {
  const [w, h] = t.box[1], [x, y] = [(w / 2) * (t.sx ?? 1), (h / 2) * (t.sy ?? 1)], a = t.angle ?? 0;
  return { ...t, box: [[p[0] + x * Math.cos(a) - y * Math.sin(a) - w / 2, p[1] + x * Math.sin(a) + y * Math.cos(a) - h / 2], [w, h]] };
}

// MARK: Frame of the selection

export class Frame {
  constructor(items, zoom) {
    if (items.length === 1) {
      const [t] = items, [x, y] = middle(t), w = t.box[1][0] * Math.abs(t.sx ?? 1), h = t.box[1][1] * Math.abs(t.sy ?? 1);
      this.rect = [x - w / 2, y - h / 2, w, h];
      this.turn = t.angle ?? 0;
    } else {
      this.rect = hull(items);
      this.turn = 0;
    }
    const [x, y, w, h] = this.rect;
    const [px, py] = [w, h].map((l) => Math.max(3 / zoom, (24 / zoom - l) / 2));
    this.rect = [x - px, y - py, w + 2 * px, h + 2 * py];
    this.single = items.length === 1;
    this.center = [x + w / 2, y + h / 2];
    this.matrix = matrix({ box: [this.rect.slice(0, 2), this.rect.slice(2)], angle: this.turn });
    const [l, t, r, b] = [this.rect[0], this.rect[1], this.rect[0] + this.rect[2], this.rect[1] + this.rect[3]];
    this.corners = [[l, t], [r, t], [r, b], [l, b]];
    this.edges = [[(l + r) / 2, t], [r, (t + b) / 2], [(l + r) / 2, b], [l, (t + b) / 2]];
    this.knob = [(l + r) / 2, t - 28 / zoom];
  }
  grip(point, zoom, touch) {
    const p = apply(inverse(this.matrix), point);
    const reach = (touch ? Math.min(22, Math.max(9, (Math.min(this.rect[2], this.rect[3]) * zoom) / 4)) : 9) / zoom;
    const near = (q) => dist(p, q) <= reach;
    if (near(this.knob)) return { kind: "rotate" };
    let i = this.corners.findIndex(near);
    if (i >= 0) return { kind: "corner", i };
    i = this.single ? this.edges.findIndex(near) : -1;
    if (i >= 0) return { kind: "edge", i };
    return within(this.rect, p) ? { kind: "move" } : null;
  }
  draw(c, zoom) {
    c.save();
    c.transform(...this.matrix);
    c.strokeStyle = "#087FE8";
    c.lineWidth = 1.5 / zoom;
    c.strokeRect(...this.rect);
    c.beginPath();
    c.moveTo(...this.knob);
    c.lineTo(...this.edges[0]);
    c.stroke();
    const s = 9 / zoom;
    c.fillStyle = "#fff";
    for (const [x, y] of [...this.corners, ...(this.single ? this.edges : [])]) {
      c.fillRect(x - s / 2, y - s / 2, s, s);
      c.strokeRect(x - s / 2, y - s / 2, s, s);
    }
    c.fillStyle = "#087FE8";
    c.beginPath();
    c.arc(...this.knob, 8 / zoom, 0, 7);
    c.fill();
    c.strokeStyle = "#fff";
    c.beginPath();
    c.arc(...this.knob, 4 / zoom, 0, 5);
    c.stroke();
    c.restore();
  }
  // The object after dragging a grip from `a` to `b`. `reflow` sets the width of a text block.
  target(t, grip, a, b, { shift, snap, reflow }) {
    const clamp = (f) => Math.min(50, Math.max(0.02, f));
    if (grip.kind === "move") {
      let [dx, dy] = [b[0] - a[0], b[1] - a[1]];
      if (snap) {
        const u = 5 * mm;
        dx = Math.round((this.rect[0] + dx) / u) * u - this.rect[0];
        dy = Math.round((this.rect[1] + dy) / u) * u - this.rect[1];
      }
      return shifted(t, dx, dy);
    }
    if (grip.kind === "rotate") {
      const [x, y] = this.center;
      let by = Math.atan2(b[1] - y, b[0] - x) - Math.atan2(a[1] - y, a[0] - x);
      if (shift) by = Math.round((this.turn + by) / (Math.PI / 12)) * (Math.PI / 12) - this.turn;
      return around(t, this.center, by);
    }
    if (grip.kind === "corner") {
      const q = apply(this.matrix, this.corners[(grip.i + 2) % 4]), [dx, dy] = [a[0] - q[0], a[1] - q[1]];
      return around(t, q, 0, clamp(((b[0] - q[0]) * dx + (b[1] - q[1]) * dy) / Math.max(1e-4, dx * dx + dy * dy)));
    }
    const back = inverse(this.matrix), [p, q] = [apply(back, a), apply(back, b)];
    if (grip.i === 1 && isText(t)) return reflow(t, Math.max(60, Math.round((t.textWidth ?? Math.max(60, t.box[1][0])) + (q[0] - p[0]) / Math.max(0.02, Math.abs(t.sx ?? 1)))));
    const anchor = this.edges[(grip.i + 2) % 4], k = grip.i % 2 ? 0 : 1;
    const f = clamp((q[k] - anchor[k]) / (p[k] - anchor[k]));
    const next = [...this.center];
    next[k] = anchor[k] + (next[k] - anchor[k]) * f;
    const to = apply(this.matrix, next);
    return { ...shifted(t, to[0] - this.center[0], to[1] - this.center[1]), ...(k ? { sy: (t.sy ?? 1) * f } : { sx: (t.sx ?? 1) * f }) };
  }
}
// The end of a line, on the next multiple of 45 degrees.
export function straight(a, b) {
  const d = dist(a, b), s = Math.round((Math.atan2(b[1] - a[1], b[0] - a[0]) * 4) / Math.PI) * (Math.PI / 4);
  return [a[0] + Math.round(Math.cos(s) * 1e9) / 1e9 * d, a[1] + Math.round(Math.sin(s) * 1e9) / 1e9 * d];
}

// MARK: Shapes

const regular = (n, [x, y], r, phase) =>
  Array.from({ length: n + 1 }, (_, i) => {
    const a = phase + (2 * Math.PI * (i % n)) / n;
    return [x + Math.cos(a) * r, y + Math.sin(a) * r];
  });
export const path = (kind, points, ink) => finish(make(kind, [[0, 0], [0, 0]], { points, ink }));
export function polygon(n, a, b, ink) {
  const r = dist(a, b), phase = n === 4 ? Math.PI / 4 : n === 6 ? 0 : -Math.PI / 2, step = Math.PI / 12;
  const angle = r > 4 ? Math.round((Math.atan2(b[1] - a[1], b[0] - a[0]) - phase) / step) * step + phase : phase;
  return path("Linie", regular(n, a, r > 4 ? r : 60, angle), { ...ink, enabled: false });
}
export function shape(name, [x, y], ink) {
  const at = (list) => list.map(([a, b]) => [x + a, y + b]);
  if (name === "Koordinatensystem") {
    const lines = [path("Pfeil", at([[-145, 0], [145, 0]]), ink), path("Pfeil", at([[0, 145], [0, -145]]), ink)];
    for (let i = -6; i <= 6; i++)
      if (i) lines.push(path("Linie", at([[i * 20, -4], [i * 20, 4]]), ink), path("Linie", at([[-4, i * 20], [4, i * 20]]), ink));
    return lines;
  }
  const p = name === "Raute" ? [[0, -65], [85, 0], [0, 65], [-85, 0]] : [[-40, -45], [90, -45], [40, 45], [-90, 45]];
  return [path("Stift", at([...p, p[0]]), { ...ink, enabled: false })];
}
export const chemistry = ["Benzol · Kreis", "Benzol · Doppelbindungen", "Cyclohexan", "Fünfring", "Doppelbindung", "Dreifachbindung", "Gleichgewichtspfeil"];
export function molecule(name, [x, y], pen) {
  const ink = { ...pen, enabled: false }, items = [];
  const line = (points, kind = "Linie") => items.push(path(kind, points, ink));
  const at = (a, b) => [x + a, y + b];
  if (name === "Doppelbindung" || name === "Dreifachbindung") for (const d of name[0] === "D" && name[1] === "o" ? [-4, 4] : [-8, 0, 8]) line([at(-35, d), at(35, d)]);
  else if (name === "Gleichgewichtspfeil") {
    line([at(-58, -6), at(58, -6)], "Pfeil");
    line([at(58, 6), at(-58, 6)], "Pfeil");
  } else {
    const n = name === "Fünfring" ? 5 : 6;
    line(regular(n, [x, y], 70, n === 5 ? -Math.PI / 2 : 0));
    if (name.endsWith("Kreis")) items.push(make("Ellipse", [at(-39, -39), [78, 78]], { ink }));
    if (name.endsWith("bindungen")) for (const i of [0, 2, 4]) line(regular(6, [x, y], 57, 0).slice(i, i + 2));
  }
  const group = uid();
  return items.length > 1 ? items.map((t) => ({ ...t, group })) : items;
}

// MARK: Strokes

// The outline of a closed object in the coordinates of its box, or null.
export function closed(t) {
  const [[x, y], [w, h]] = t.box, o = new Path2D();
  if (t.kind === "Rechteck") o.rect(x, y, w, h);
  else if (t.kind === "Ellipse") o.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, 7);
  else {
    if ((!isStroke(t) && t.kind !== "Linie") || t.points.length < 4 || dist(t.points[0], t.points.at(-1)) > Math.max(4, t.ink.width * 0.6)) return null;
    for (const p of filtered(t)) o.lineTo(x + p[0], y + p[1]);
    o.closePath();
  }
  return o;
}
// Shared bookkeeping of the points: from the sheet into a new box, keeping the place of a transformed object.
export function reshaped(t, points) {
  const old = matrix(t), next = finish({ ...t, points: points.map((p) => [p[0] + t.box[0][0], p[1] + t.box[0][1]]) });
  const c = middle(next), to = apply(old, c);
  return shifted(next, to[0] - c[0], to[1] - c[1]);
}
// What the eraser leaves of a stroke.
export function fragments(t, point, radius) {
  if (!isStroke(t) || t.points.length < 2) return [];
  const samples = filtered(t), m = matrix(t), pieces = [];
  // The visible width of every point is kept, also of nibs that follow the direction.
  const force = strokeWidths(t, samples) ?? (t.tiltWidths?.length === samples.length ? t.tiltWidths : null);
  const { nib, ...ink } = t.ink, fixed = { ...ink, enabled: false, ...(nib && nib !== "fountain" && nib !== "brush" ? { nib } : {}) };
  const world = (p) => apply(m, [t.box[0][0] + p[0], t.box[0][1] + p[1]]);
  let piece = { points: [], widths: [], start: 0 }, way = 0;
  const close = () => {
    if (piece.points.length > 1) pieces.push(piece);
    piece = { points: [], widths: [], start: 0 };
  };
  const r = radius + (t.ink.width / 2) * Math.max(Math.abs(t.sx ?? 1), Math.abs(t.sy ?? 1));
  for (let i = 1; i < samples.length; i++) {
    const [a, b] = [samples[i - 1], samples[i]], [p, q] = [world(a), world(b)];
    const [dx, dy] = [q[0] - p[0], q[1] - p[1]], [x, y] = [p[0] - point[0], p[1] - point[1]], l = dx * dx + dy * dy;
    if (l < 1e-12) continue;
    const length = dist(a, b), begin = way;
    way += length;
    const add = (f) => {
      if (!piece.points.length) piece.start = begin + length * f;
      piece.points.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
      if (force) piece.widths.push(force[i - 1] * (1 - f) + force[i] * f);
    };
    const f = -(dx * x + dy * y) / l, half = Math.sqrt(Math.max(0, r * r - (x + dx * f) ** 2 - (y + dy * f) ** 2) / l);
    const [lo, hi] = [Math.max(0, f - half), Math.min(1, f + half)];
    if (!piece.points.length && (lo >= hi || lo > 0)) add(0);
    if (lo >= hi) {
      add(1);
      continue;
    }
    if (lo > 0) add(lo);
    close();
    if (hi < 1) {
      add(hi);
      add(1);
    }
  }
  close();
  const { fill, tiltWidths, ...rest } = t, anchor = t.grain ?? t.points[0];
  return pieces.map((part) => {
    const next = reshaped({
      ...rest, id: uid(), ink: fixed, ...(force ? { tiltWidths: part.widths } : {}),
      ...(t.ink.tip ? { strokeStart: (t.strokeStart ?? 0) + part.start, strokeLength: t.strokeLength ?? way } : {}),
    }, part.points);
    // Where the original stroke began, seen from the piece.
    const [x, y] = [part.points[0][0] - next.points[0][0], part.points[0][1] - next.points[0][1]];
    return { ...next, grain: [anchor[0] - x, anchor[1] - y] };
    // A gap between two stamps of a pattern would leave an invisible object.
  }).filter((p) => !p.ink.tip || brushSamples(p).length);
}
// Moves the points near a drag of the finger along with it.
export function pushed(t, a, b, radius) {
  const m = matrix(t), back = inverse(m), [dx, dy] = [b[0] - a[0], b[1] - a[1]], l = dx * dx + dy * dy;
  let moved = false;
  const points = t.points.map((s) => {
    const p = apply(m, [s[0] + t.box[0][0], s[1] + t.box[0][1]]);
    const u = Math.min(1, Math.max(0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l));
    const d = Math.hypot(p[0] - a[0] - u * dx, p[1] - a[1] - u * dy);
    if (d >= radius) return s;
    moved = true;
    const w = (1 - d / radius) ** 2 * 0.86, q = apply(back, [p[0] + dx * w, p[1] + dy * w]);
    return [q[0] - t.box[0][0], q[1] - t.box[0][1]];
  });
  return moved ? reshaped(t, points) : t;
}
export function mirrored(t, mode, [x, y]) {
  if (!isStroke(t) || mode === "Aus") return [t];
  const list = [t];
  for (const [h, v] of [[1, 0], [0, 1], [1, 1]]) {
    if (mode !== "Vierfach" && !(mode === "Links/rechts" && h && !v) && !(mode === "Oben/unten" && v && !h)) continue;
    const [[bx, by], [w, hh]] = t.box;
    list.push({ ...t, id: uid(), box: [[h ? 2 * x - bx - w : bx, v ? 2 * y - by - hh : by], [w, hh]], ...(h ? { sx: -(t.sx ?? 1) } : {}), ...(v ? { sy: -(t.sy ?? 1) } : {}) });
  }
  return list;
}

// Freehand to line, polygon, circle or rectangle, as Polygons.swift does it.
function simplify(points, eps, depth = 0) {
  const a = points[0], b = points.at(-1);
  if (points.length <= 2 || depth >= 8) return [a, b];
  const [dx, dy] = [b[0] - a[0], b[1] - a[1]], l = Math.max(1e-5, Math.hypot(dx, dy));
  let best = eps, at = 0;
  points.forEach((p, i) => {
    const d = Math.abs((p[0] - a[0]) * dy - (p[1] - a[1]) * dx) / l;
    if (d > best) [best, at] = [d, i];
  });
  return at ? [...simplify(points.slice(0, at + 1), eps, depth + 1).slice(0, -1), ...simplify(points.slice(at), eps, depth + 1)] : [a, b];
}
function corners(p) {
  const far = (q) => p.reduce((m, x, i) => (dist(x, q) > dist(p[m], q) ? i : m), 0);
  const a = far(p[0]), b = far(p[a]), size = dist(p[a], p[b]);
  if (size <= 16 || dist(p[0], p.at(-1)) >= size * 0.22) return null;
  const [lo, hi] = [Math.min(a, b), Math.max(a, b)], eps = size * 0.052;
  let c = [...simplify(p.slice(lo, hi + 1), eps).slice(0, -1), ...simplify([...p.slice(hi), ...p.slice(0, lo + 1)], eps).slice(0, -1)];
  while (c.length > 3) {
    const n = c.length;
    const i = c.findIndex((q, k) => {
      const [o, r] = [c[(k + n - 1) % n], c[(k + 1) % n]];
      return dist(o, q) < size * 0.1 || Math.abs((q[0] - o[0]) * (r[1] - o[1]) - (q[1] - o[1]) * (r[0] - o[0])) / Math.max(1, dist(o, r)) < eps;
    });
    if (i < 0) break;
    c.splice(i, 1);
  }
  const n = c.length;
  if (n < 3 || n > 6) return null;
  const area = c.reduce((s, q, i) => s + q[0] * c[(i + 1) % n][1] - c[(i + 1) % n][0] * q[1], 0);
  if (Math.abs(area) <= 0.15 * size * size) return null;
  if (area < 0) c.reverse();
  const mid = [0, 1].map((k) => c.reduce((s, q) => s + q[k], 0) / n);
  let [x, y] = [0, 0];
  c.forEach((q, i) => {
    const w = (2 * Math.PI * i) / n, [dx, dy] = [q[0] - mid[0], q[1] - mid[1]];
    x += dx * Math.cos(w) + dy * Math.sin(w);
    y += dy * Math.cos(w) - dx * Math.sin(w);
  });
  const snap = Math.PI / 12;
  let phase = Math.atan2(y, x);
  if (Math.abs(phase - Math.round(phase / snap) * snap) < 0.11) phase = Math.round(phase / snap) * snap;
  const fit = regular(n, mid, Math.hypot(x, y) / n, phase);
  if (Math.max(...c.map((q, i) => dist(q, fit[i]))) < size * (n === 6 ? 0.155 : 0.095)) return fit;
  if (n === 4) {
    const w = (dist(c[0], c[1]) + dist(c[3], c[2])) / 4, h = (dist(c[0], c[3]) + dist(c[1], c[2])) / 4;
    const turn = Math.atan2(c[1][1] - c[0][1], c[1][0] - c[0][0]), [cos, sin] = [Math.cos(turn), Math.sin(turn)];
    const box = [[-w, -h], [w, -h], [w, h], [-w, h]].map(([a, b]) => [mid[0] + a * cos - b * sin, mid[1] + a * sin + b * cos]);
    if (c.every((q, i) => dist(q, box[i]) < size * 0.07)) return [...box, box[0]];
  }
  return [...c, c[0]];
}
export function recognized(t) {
  if (t.kind !== "Stift" || t.points.length < 4) return t;
  const { tiltWidths, ...plain } = t, [w, h] = t.box[1], a = t.points[0], b = t.points.at(-1), d = dist(a, b);
  const world = (list) => list.map((p) => [p[0] + t.box[0][0], p[1] + t.box[0][1]]);
  if (d > 35 && t.points.every((p) => Math.abs((p[0] - a[0]) * (b[1] - a[1]) - (p[1] - a[1]) * (b[0] - a[0])) / d < Math.max(2.5, d * 0.025)))
    return { ...plain, kind: "Linie", points: [a, b] };
  const c = corners(t.points);
  if (c) return finish({ ...plain, kind: "Linie", ink: { ...t.ink, enabled: false }, points: world(c) });
  if (Math.min(w, h) <= 30 || d >= Math.max(w, h) * 0.22) return t;
  const norm = t.points.map((p) => [(2 * p[0]) / w - 1, (2 * p[1]) / h - 1]);
  if (new Set(norm.map(([x, y]) => (x < 0 ? 1 : 0) + (y < 0 ? 2 : 0))).size < 4) return t;
  const off = (f) => norm.reduce((s, p) => s + Math.abs(f(p) - 1), 0) / norm.length;
  const [oval, rect] = [off(([x, y]) => Math.hypot(x, y)), off(([x, y]) => Math.max(Math.abs(x), Math.abs(y)))];
  return Math.min(oval, rect) < 0.11 ? { ...plain, kind: oval < rect ? "Ellipse" : "Rechteck", points: [] } : t;
}

// MARK: Cropping

export function whole(t) {
  const [cx, cy, cw, ch] = t.crop ? t.crop.flat() : [0, 0, 1, 1], [[x, y], [bw, bh]] = t.box, [w, h] = [bw / cw, bh / ch];
  return [x - cx * w, y - cy * h, w, h];
}
// What stays visible keeps its place on the sheet, notes keep their place on the picture.
export function cropped(t, [ux, uy, uw, uh]) {
  const [x, y, w, h] = whole(t), r = [x + ux * w, y + uy * h, uw * w, uh * h];
  const c = apply(matrix(t), [r[0] + r[2] / 2, r[1] + r[3] / 2]), [dx, dy] = [t.box[0][0] - r[0], t.box[0][1] - r[1]];
  const { crop, ...rest } = t, full = !ux && !uy && uw === 1 && uh === 1;
  return {
    ...rest, box: [[c[0] - r[2] / 2, c[1] - r[3] / 2], [r[2], r[3]]], ...(full ? {} : { crop: [[ux, uy], [uw, uh]] }),
    ...(t.marks ? { marks: Object.fromEntries(Object.entries(t.marks).map(([k, l]) => [k, l.map((m) => shifted(m, dx, dy))])) } : {}),
  };
}
// Coordinates inside a picture, for notes that belong to it.
export const inside = (t) => {
  const m = matrix(t), [x, y] = t.box[0];
  return [m[0], m[1], m[2], m[3], m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
};
