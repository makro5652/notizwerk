// The page format of the app: geometry of objects without drawing. Mirrors Model.swift and Transform.swift.
// CGPoint is [x, y], CGRect is [[x, y], [w, h]], Data is base64, marks is { "1": [items] } by page of a PDF.
export const strokes = ["Stift", "Textmarker", "Marker"];
export const papers = { Endlos: null, "A4 Hoch": [595.2755905511812, 841.8897637795276], "A4 Quer": [841.8897637795276, 595.2755905511812] };
export const isStroke = (t) => strokes.includes(t.kind);
export const isMedia = (t) => t.kind === "Bild" || (t.kind === "PDF" && t.pdfCount != null);
export const visible = (page, t) => !page.off?.includes(t.layer ?? "Notizen");
export const color = (hex) => (/^[0-9a-f]{6}$/i.test(hex ?? "") ? "#" + hex : "#000000");

// Everything drawing relies on. Damaged objects are left out instead of stopping the page.
const pair = (p) => Array.isArray(p) && Number.isFinite(p[0]) && Number.isFinite(p[1]);
export const sound = (t) => pair(t?.box?.[0]) && pair(t.box[1]) && typeof t.kind === "string" && Number.isFinite(t.ink?.width) && (t.points ?? []).every(pair);

// [a, b, c, d, e, f] like in a canvas: turned and scaled around the middle of the box.
export function matrix({ box: [[x, y], [w, h]], angle = 0, sx = 1, sy = 1 }) {
  const [cx, cy, cos, sin] = [x + w / 2, y + h / 2, Math.cos(angle), Math.sin(angle)];
  const [a, b, c, d] = [cos * sx, sin * sx, -sin * sy, cos * sy];
  return [a, b, c, d, cx - a * cx - c * cy, cy - b * cx - d * cy];
}
export const apply = ([a, b, c, d, e, f], [x, y]) => [a * x + c * y + e, b * x + d * y + f];
export function inverse([a, b, c, d, e, f]) {
  const n = a * d - b * c;
  return [d / n, -b / n, -c / n, a / n, (c * f - d * e) / n, (b * e - a * f) / n];
}
// Rectangle around points or rectangles' corners as [x, y, w, h].
export function around(points) {
  let [x, y, r, b] = [Infinity, Infinity, -Infinity, -Infinity];
  for (const [u, v] of points) (x = Math.min(x, u)), (y = Math.min(y, v)), (r = Math.max(r, u)), (b = Math.max(b, v));
  return [x, y, r - x, b - y];
}
export function bounds(t) {
  const [[x, y], [w, h]] = t.box;
  if (!t.angle && (t.sx ?? 1) === 1 && (t.sy ?? 1) === 1) return [x, y, w, h];
  const m = matrix(t);
  return around([[x, y], [x + w, y], [x + w, y + h], [x, y + h]].map((p) => apply(m, p)));
}
// Turns points of the sheet into the box and points relative to it.
export function finish(t) {
  if (!t.points?.length) return t;
  const pad = t.ink.width * (t.ink.tip == null ? 0.5 : 0.85), [x, y, w, h] = around(t.points);
  return { ...t, box: [[x - pad, y - pad], [w + 2 * pad, h + 2 * pad]], points: t.points.map((p) => [p[0] - x + pad, p[1] - y + pad]) };
}
export function filtered(t) {
  const { points = [], ink } = t;
  if (t.kind === "Linie" || !ink.enabled || !(ink.smooth > 0) || points.length < 3) return points;
  const out = points.slice();
  for (let i = 1; i < points.length - 1; i++) {
    const [px, py] = out[i - 1], [qx, qy] = points[i];
    const w = 1 - (0.88 * ink.smooth) / 100 / (1 + Math.hypot(qx - px, qy - py) / 28);
    out[i] = [px + (qx - px) * w, py + (qy - py) * w];
  }
  return out;
}

// A smooth curve through the recorded points, addressed by segment. See BrushTexture.swift.
export class StrokeCurve {
  constructor(points) {
    this.points = points;
    this.incoming = [];
    this.outgoing = [];
    points.forEach((q, i) => {
      const p = points[Math.max(0, i - 1)], r = points[Math.min(points.length - 1, i + 1)];
      const d = Math.hypot(q[0] - p[0], q[1] - p[1]), e = Math.hypot(r[0] - q[0], r[1] - q[1]);
      const u = d > 0 ? [(q[0] - p[0]) / d, (q[1] - p[1]) / d] : [0, 0];
      const v = e > 0 ? [(r[0] - q[0]) / e, (r[1] - q[1]) / e] : u;
      const turn = u[0] * v[0] + u[1] * v[1];
      // Corners of shapes stay sharp. Tight loops of fast handwriting are still rounded.
      if (d > 0 && e > 0 && (turn > 0.7 || (turn > 0 && Math.max(d, e) < 16)))
        this.incoming[i] = this.outgoing[i] = [(u[0] * e + v[0] * d) / (d + e), (u[1] * e + v[1] * d) / (d + e)];
      else (this.incoming[i] = d > 0 ? u : v), (this.outgoing[i] = v);
    });
  }
  controls(i) {
    const p = this.points[i - 1], q = this.points[i], u = this.outgoing[i - 1], v = this.incoming[i];
    const l = Math.hypot(q[0] - p[0], q[1] - p[1]) / 3;
    return [p[0] + u[0] * l, p[1] + u[1] * l, q[0] - v[0] * l, q[1] - v[1] * l];
  }
  // [x, y, angle] on the segment that ends at point i.
  at(i, f) {
    const p = this.points[i - 1], q = this.points[i], [ax, ay, bx, by] = this.controls(i), g = 1 - f;
    const mix = (p, a, b, q) => g * g * g * p + 3 * g * g * f * a + 3 * g * f * f * b + f * f * f * q;
    const slope = (p, a, b, q) => g * g * (a - p) + 2 * g * f * (b - a) + f * f * (q - b);
    return [mix(p[0], ax, bx, q[0]), mix(p[1], ay, by, q[1]), Math.atan2(slope(p[1], ay, by, q[1]), slope(p[0], ax, bx, q[0]))];
  }
  // Pieces needed so that the segment looks round.
  pieces(i) {
    const u = this.outgoing[i - 1], v = this.incoming[i];
    const turn = Math.abs(Math.atan2(u[0] * v[1] - u[1] * v[0], u[0] * v[0] + u[1] * v[1]));
    return Math.max(1, Math.min(12, Math.ceil(turn / 0.14)));
  }
  trace(path) {
    path.moveTo(...this.points[0]);
    for (let i = 1; i < this.points.length; i++) path.bezierCurveTo(...this.controls(i), ...this.points[i]);
  }
}

// Outline that can be filled, relative to the box: "rect", "oval", a list of points or null.
export function closed(t) {
  if (t.kind === "Rechteck") return "rect";
  if (t.kind === "Ellipse") return "oval";
  const p = t.points ?? [], a = p[0], b = p.at(-1);
  if (!(isStroke(t) || t.kind === "Linie") || p.length < 4 || Math.hypot(a[0] - b[0], a[1] - b[1]) > Math.max(4, t.ink.width * 0.6)) return null;
  return filtered(t);
}
function inside(t, x, y) {
  const shape = closed(t), [w, h] = t.box[1];
  if (!shape) return false;
  if (shape === "rect") return x >= 0 && y >= 0 && x <= w && y <= h;
  if (shape === "oval") return ((x / w) * 2 - 1) ** 2 + ((y / h) * 2 - 1) ** 2 <= 1;
  let winding = 0;
  shape.forEach((q, i) => {
    const p = shape.at(i - 1);
    if (p[1] <= y !== q[1] <= y && x < p[0] + ((y - p[1]) / (q[1] - p[1])) * (q[0] - p[0])) winding += q[1] > p[1] ? 1 : -1;
  });
  return winding !== 0;
}
export function touches(t, point, radius) {
  const p = apply(inverse(matrix(t)), point), [w, h] = t.box[1];
  const x = p[0] - t.box[0][0], y = p[1] - t.box[0][1];
  const near = radius / Math.max(0.01, Math.min(Math.abs(t.sx ?? 1), Math.abs(t.sy ?? 1)));
  const within = (d) => x >= -d && y >= -d && x <= w + d && y <= h + d;
  if (!within(near)) return false;
  if (t.fill != null && inside(t, x, y)) return true;
  if (t.kind === "Rechteck" || t.kind === "Druckrahmen") return !within(-near - t.ink.width);
  if (!isStroke(t) && t.kind !== "Linie" && t.kind !== "Pfeil") return true;
  const pts = filtered(t);
  return pts.some((q, i) => {
    const a = pts[Math.max(0, i - 1)], dx = q[0] - a[0], dy = q[1] - a[1];
    const f = Math.max(0, Math.min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / Math.max(0.00001, dx * dx + dy * dy)));
    return Math.hypot(x - a[0] - f * dx, y - a[1] - f * dy) < near + t.ink.width / 2;
  });
}
// The topmost object at a point of the sheet, by default without locked ones like in the app.
export const hit = (page, point, tolerance = 0, accept = (t) => !t.locked) =>
  page.items.findLast((t) => sound(t) && visible(page, t) && accept(t) && touches(t, point, tolerance)) ?? null;
