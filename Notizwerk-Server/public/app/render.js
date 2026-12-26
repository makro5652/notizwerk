// Draws a page of the app into a canvas, see Render.swift, Canvas.swift and Content.swift.
//
// media.get(asset, index) returns what the object shows, for a PDF the page with that number, first is 1:
//   { image } or { pdf, page } with something drawImage accepts, { missing: true } if the file does not exist,
//   null while it is not there yet. Whoever fills media draws the page again afterwards (media.ready).
import { StrokeCurve, apply, bounds, closed, color, filtered, inverse, isMedia, isStroke, matrix, papers, sound, visible } from "./format.js";
import { drawBrush, gradient, isBrush, signature } from "./brushes.js";
import { formula } from "./formula.js";
import { readRich } from "./rtf.js";
import { layout, paint as paintText } from "./text.js";
export { bounds, finish, hit } from "./format.js";
export { readRich, writeRich } from "./rtf.js";

const teal = "#00c3d0", orange = "#ff8d28";
// Whatever happens inside, the canvas is afterwards as before.
function within(c, draw) {
  c.save();
  try {
    draw();
  } finally {
    c.restore();
  }
}
const clip = (c, x, y, w, h) => {
  c.beginPath();
  c.rect(x, y, w, h);
  c.clip();
};
function label(c, text, x, y, size, fill, bold = false) {
  paintText(c, layout([{ text, size, color: fill.slice(1), weight: bold ? 600 : 400 }], Infinity, false), x, y);
}

// Results by object. The key notices changes in place.
const kept = new WeakMap();
function keep(t, key, make) {
  let entry = kept.get(t);
  if (entry?.key !== key) kept.set(t, (entry = { key, value: make() }));
  return entry.value;
}

const plainRun = (t) => ({ text: t.value ?? "", face: t.face ?? "System", size: t.ink.width, color: t.ink.color, bold: t.bold, italic: t.italic, underline: t.underline });
const textLayout = (t) =>
  keep(t, JSON.stringify([t.rich, t.value, t.textWidth, t.ink.width, t.ink.color, t.face, t.bold, t.italic, t.underline, t.formula]), () => {
    if (t.formula) {
      try {
        return { formula: formula(t.value, t.ink.width) };
      } catch {} // Shown as typed, like in the app.
    }
    let runs = [];
    try {
      if (t.rich) runs = readRich(t.rich);
    } catch {}
    return layout(runs.length ? runs : [plainRun(t)], t.textWidth ?? Infinity, t.textWidth != null);
  });

// Rows and columns, also of tables from times when they were lines with "|".
export function gridOf(t) {
  if (t.cells) return t.cells;
  const rows = t.value ? t.value.split("\n").map((l) => l.split("|").map((s) => s.trim())) : Array.from({ length: 3 }, () => ["", "", ""]);
  const count = Math.max(1, ...rows.map((r) => r.length)), w = t.box[1][0];
  return {
    widths: Array(count).fill(w > 0 ? Math.max(40, w / count) : 138),
    data: rows.map((row, i) =>
      Array.from({ length: count }, (_, j) => ({
        value: row[j] ?? "", style: { face: "System", size: 14, fg: t.ink.color, bg: i ? "FFFFFF" : "D8EFEC", bold: !i, italic: false, underline: false, align: 0 },
      }))),
  };
}
const tableLayout = (t) =>
  keep(t, JSON.stringify([t.cells, t.cells ? 0 : [t.value, t.ink.color, t.box[1][0]]]), () => {
    const { widths, data } = gridOf(t);
    const cells = data.map((row) =>
      widths.map((w, j) => {
        const { value = "", style: s = {} } = row[j] ?? {}, size = s.size ?? 14;
        const run = { text: value, face: s.face, size, color: s.fg, bold: s.bold, italic: s.italic, underline: s.underline, align: [null, "center", "right"][s.align] };
        return { bg: s.bg ?? "FFFFFF", size, text: layout([run], w - 14) };
      }));
    const heights = cells.map((row) => Math.max(34, ...row.map((c) => Math.max(Math.ceil(c.text.height), Math.ceil(c.size * 1.25)) + 14)));
    return { widths, heights, cells, width: widths.reduce((a, b) => a + b, 0), height: heights.reduce((a, b) => a + b, 0) };
  });
// The size the app gives the box of a text, formula or table for its content: [w, h]. Null for other objects.
export function measure(t) {
  if (t.kind === "Tabelle") return (({ width, height }) => [width, height])(tableLayout(t));
  if (t.kind !== "Text") return null;
  const l = textLayout(t);
  if (l.formula) return [l.formula.width, l.formula.height];
  const w = t.textWidth, high = Math.ceil(l.height) + 6;
  if (t.role === "title") return [w ?? 400, Math.max(t.ink.width * 1.4, high)];
  if (w == null) return [Math.ceil(l.width) + 8, Math.ceil(l.height) + 8];
  return [l.parts[0]?.run.align || /\n/.test(t.value) ? w : Math.min(w, Math.ceil(l.width) + 6), high];
}

function drawTable(c, t) {
  const l = tableLayout(t), [[left, top], [w, h]] = t.box;
  c.translate(left, top);
  c.scale(w / l.width, h / l.height);
  c.strokeStyle = "#86abac";
  c.lineWidth = 0.7;
  let y = 0;
  l.cells.forEach((row, i) => {
    let x = 0;
    row.forEach((cell, j) => {
      const place = [x, y, l.widths[j], l.heights[i]];
      c.fillStyle = color(cell.bg);
      c.fillRect(...place);
      c.strokeRect(...place);
      if (cell.text.parts.length)
        within(c, () => {
          clip(c, ...place);
          paintText(c, cell.text, x + 7, y + 6);
        });
      x += l.widths[j];
    });
    y += l.heights[i];
  });
}
function drawText(c, t) {
  const [[x, y], [w, h]] = t.box, l = textLayout(t);
  if (l.formula) {
    c.fillStyle = c.strokeStyle = color(t.ink.color);
    c.textBaseline = "alphabetic";
    return l.formula.paint(c, x, y);
  }
  if (t.role === "title") {
    c.fillStyle = "#bfc6d0";
    c.fillRect(x, y + h + 2, w, 1);
  }
  paintText(c, l, x, y);
}
const extent = (i) => [i.naturalWidth ?? i.videoWidth ?? i.displayWidth ?? i.width, i.naturalHeight ?? i.videoHeight ?? i.displayHeight ?? i.height];
function drawPicture(c, t, media) {
  const [[x, y], [w, h]] = t.box, found = media?.get(t.asset, t.index), name = t.kind === "PDF" ? "PDF" : "Bild", picture = found?.image ?? found?.page;
  if (!picture) return found?.missing ? label(c, name + " fehlt", x, y, 16, "#ff0000") : unknown(c, t, name);
  within(c, () => {
    clip(c, x, y, w, h);
    c.imageSmoothingQuality = "high";
    const [pw, ph] = extent(picture);
    if (t.kind === "PDF") {
      c.fillStyle = "#fff";
      c.fillRect(x, y, w, h);
      const z = Math.min(w / pw, h / ph);
      c.drawImage(picture, x + (w - pw * z) / 2, y + (h - ph * z) / 2, pw * z, ph * z);
    } else if (t.crop) {
      const [[cx, cy], [cw, ch]] = t.crop;
      c.drawImage(picture, Math.round(cx * pw), Math.round(cy * ph), Math.max(1, Math.round(cw * pw)), Math.max(1, Math.round(ch * ph)), x, y, w, h);
    } else c.drawImage(picture, x, y, w, h);
  });
}
// Not there yet, or from a newer app.
function unknown(c, t, text = t.kind) {
  const [[x, y], [w, h]] = t.box;
  clip(c, x, y, w, h);
  c.fillStyle = "#eef1f4";
  c.fillRect(x, y, w, h);
  c.strokeStyle = "#a3abb6";
  c.lineWidth = 1;
  c.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
  label(c, text, x + 8, y + 6, 12, "#5f6875");
}
const cards = { Audio: ["▶", () => "AUDIO"], Link: ["↗", (t) => (t.label == null ? "WEBLINK" : "NOTIZWERK")], Datei: ["↧", () => "ANHANG"] };
function drawCard(c, t, playing) {
  const [[x, y], [w, h]] = t.box, [sign, title] = cards[t.kind];
  clip(c, x, y, w, h);
  c.fillStyle = "#e3f4f1";
  c.beginPath();
  c.roundRect(x, y, w, h, 12);
  c.fill();
  label(c, playing ? "Ⅱ" : sign, x + 14, y + h / 2 - 13, 21, "#006e63", true);
  label(c, title(t), x + 49, y + 9, 10, "#006e63", true);
  label(c, t.label ?? t.value ?? "", x + 49, y + 25, 13, "#143444");
}
const outline = (t) =>
  keep(t, signature(t) + t.points.length, () => {
    const path = new Path2D(), [w, h] = t.box[1], pts = filtered(t);
    if (t.kind === "Rechteck") path.rect(0, 0, w, h);
    else if (t.kind === "Ellipse") path.ellipse(w / 2, h / 2, w / 2, h / 2, 0, 0, 2 * Math.PI);
    else if (pts.length) {
      const p = pts[0], q = pts.at(-1);
      if (isStroke(t)) new StrokeCurve(pts).trace(path);
      else pts.forEach((a, i) => (i ? path.lineTo(...a) : path.moveTo(...a)));
      if (pts.length === 1 || (pts.length === 2 && p[0] === q[0] && p[1] === q[1])) path.lineTo(p[0] + 0.01, p[1]);
      if (t.kind === "Pfeil") {
        const a = Math.atan2(q[1] - p[1], q[0] - p[0]), l = Math.max(12, t.ink.width * 4);
        for (const d of [-0.48, 0.48]) path.moveTo(...q), path.lineTo(q[0] - l * Math.cos(a + d), q[1] - l * Math.sin(a + d));
      }
    }
    return { path, closed: !!closed(t) };
  });
const lines = new Set(["Stift", "Textmarker", "Marker", "Linie", "Pfeil", "Rechteck", "Ellipse"]);
function drawLines(c, t) {
  const { ink } = t;
  c.translate(...t.box[0]);
  if (t.fill != null && outline(t).closed) {
    c.fillStyle = color(t.fill);
    c.fill(outline(t).path);
  }
  if (isBrush(t)) return drawBrush(c, t);
  c.lineCap = c.lineJoin = "round";
  c.lineWidth = ink.width;
  c.strokeStyle = ink.gradient ? gradient(c, ink, t.box[1]) : color(ink.color);
  if (t.kind === "Textmarker") {
    c.globalAlpha *= 0.45;
    c.globalCompositeOperation = "multiply";
  }
  c.stroke(outline(t).path);
}

// c is set to points of the sheet. `playing` is the id of the sound that is heard.
export function drawItem(c, t, media, { playing } = {}) {
  if (!sound(t)) return;
  within(c, () => {
    if (t.angle || t.sx != null || t.sy != null) c.transform(...matrix(t));
    if (isMedia(t)) {
      within(c, () => drawPicture(c, t, media));
      const marks = t.marks?.[t.index];
      if (!marks?.length) return;
      clip(c, ...t.box[0], ...t.box[1]);
      c.translate(...t.box[0]);
      for (const mark of marks) drawItem(c, mark, media);
    } else if (t.kind === "PDF") drawPicture(c, t, media);
    else if (t.kind === "Text") drawText(c, t);
    else if (t.kind === "Tabelle") drawTable(c, t);
    else if (cards[t.kind]) t.asset !== "kurslink" && drawCard(c, t, playing === t.id); // Course links are part of the picture below.
    else if (t.kind === "Druckrahmen") {
      c.setLineDash([7, 5]);
      c.strokeStyle = teal;
      c.lineWidth = 1;
      c.strokeRect(...t.box[0], ...t.box[1]);
    } else if (lines.has(t.kind)) drawLines(c, t);
    else unknown(c, t);
  });
}

function drawPaper(c, grid, [x, y, w, h], zoom, tint) {
  c.fillStyle = tint ? color(tint) : "#fff";
  c.fillRect(x, y, w, h);
  let step = (5 * 72) / 25.4;
  while (step * zoom < 6) step *= 5;
  const [left, top] = [Math.floor(x / step) * step, Math.floor(y / step) * step];
  c.beginPath();
  if (grid === "Punkte") {
    // Round ends of dashes without length are dots.
    c.setLineDash([0, step]);
    c.lineCap = "round";
    c.lineWidth = 1.3;
    c.strokeStyle = "#bbcbdd";
    for (let b = top; b <= y + h; b += step) c.moveTo(left, b), c.lineTo(x + w + 1, b);
  } else if (grid === "Karos" || grid === "Linien") {
    c.lineWidth = 0.5;
    c.strokeStyle = "#d9e3ed";
    if (grid === "Karos") for (let a = left; a <= x + w; a += step) c.moveTo(a, y), c.lineTo(a, y + h);
    for (let b = top; b <= y + h; b += step) c.moveTo(x, b), c.lineTo(x + w, b);
  } else return;
  c.stroke();
}
// The part [x, y, w, h] of the sheet the canvas shows.
function shown(c) {
  const { a, b, c: d, d: e, e: f, f: g } = c.getTransform(), back = inverse([a, b, d, e, f, g]), { width, height } = c.canvas;
  const p = [[0, 0], [width, 0], [0, height], [width, height]].map((q) => apply(back, q)), xs = p.map((q) => q[0]), ys = p.map((q) => q[1]);
  return [Math.min(...xs), Math.min(...ys), Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys)];
}
// Paper and objects of a rectangle [left, top, right, bottom] of the sheet.
function paintArea(c, page, media, list, [x, y, r, b], { scale, playing }) {
  const size = papers[page.paper], left = size ? Math.max(0, x) : x, top = size ? Math.max(0, y) : y;
  const w = (size ? Math.min(size[0], r) : r) - left, h = (size ? Math.min(size[1], b) : b) - top;
  if (!(w > 0 && h > 0)) return;
  within(c, () => {
    clip(c, left, top, w, h);
    within(c, () => drawPaper(c, page.grid, [left, top, w, h], scale, page.tint));
    for (const { t, frame, room } of list) {
      if (room[0] > r || room[1] > b || room[2] < x || room[3] < y) continue;
      try {
        drawItem(c, t, media, { playing });
      } catch (e) {
        console.error(e);
        within(c, () => unknown(c, t));
      }
      if (frame) label(c, `A4  ·  ${frame}`, t.box[0][0] + 5, t.box[0][1] + 4, 13 / scale, teal, true);
      if (t.hidden)
        within(c, () => {
          const [u, v, w, h] = bounds(t);
          c.strokeStyle = orange;
          c.lineWidth = 1 / scale;
          c.strokeRect(u, v, w, h);
          label(c, "Privat", u, v - 16 / scale, 12 / scale, orange, true);
        });
    }
  });
}
// Everything that decides how an object looks, also after a change in place.
const look = ({ points = [], tiltWidths, marks, ...rest }) =>
  JSON.stringify([rest, points.length, points[0], points[points.length >> 1], points.at(-1), tiltWidths?.length, tiltWidths?.at(-1), marks && Object.values(marks).map((l) => l.map(look))]);

// While the zoom stays, finished parts of the sheet are kept as tiles. Moving it then only copies pictures.
const boards = new WeakMap(), side = 512, most = 120;
function drawTiles(c, page, media, list, area, options, board, m) {
  const now = new Map(), unit = side / m.a, { tiles } = board, dirty = [];
  let last = -1;
  list.forEach(({ t, frame, room }, i) => {
    const found = t.asset && (isMedia(t) || t.kind === "PDF") ? media?.get(t.asset, t.index) : null;
    const entry = { room, order: i, points: t.points, picture: found?.image ?? found?.page ?? found?.missing, look: look(t) + frame + (options.playing === t.id) };
    const old = board.items?.get(t.id);
    now.set(t.id, entry);
    if (!old) return void dirty.push(room);
    if (old.look !== entry.look || old.points !== entry.points || old.picture !== entry.picture) dirty.push(room, old.room);
    if (old.order < last) tiles.clear(); // Another order can change every overlap.
    last = old.order;
  });
  board.items?.forEach((old, id) => now.has(id) || dirty.push(old.room));
  board.items = now;
  for (const [key, { i, j }] of tiles)
    if (dirty.some((d) => d[0] < (i + 1) * unit && d[2] > i * unit && d[1] < (j + 1) * unit && d[3] > j * unit)) tiles.delete(key);
  const [ox, oy] = [Math.round(m.e), Math.round(m.f)], size = papers[page.paper];
  const [x, y, r, b] = size ? [Math.max(0, area[0]), Math.max(0, area[1]), Math.min(size[0], area[2]), Math.min(size[1], area[3])] : area;
  within(c, () => {
    c.setTransform(1, 0, 0, 1, 0, 0);
    // The offset is rounded, so one more pixel around.
    for (let j = Math.floor((y - 1 / m.a) / unit); j * unit < b + 1 / m.a; j++)
      for (let i = Math.floor((x - 1 / m.a) / unit); i * unit < r + 1 / m.a; i++) {
        const key = i + "," + j, tile = tiles.get(key) ?? { i, j };
        if (!tile.picture) {
          tile.picture = Object.assign(document.createElement("canvas"), { width: side, height: side });
          const on = tile.picture.getContext("2d");
          on.setTransform(m.a, 0, 0, m.a, -i * side, -j * side);
          paintArea(on, page, media, list, [i * unit, j * unit, (i + 1) * unit, (j + 1) * unit], options);
        }
        tiles.delete(key); // Used last, dropped last.
        tiles.set(key, tile);
        c.drawImage(tile.picture, ox + i * side, oy + j * side);
      }
  });
  for (const key of tiles.keys()) {
    if (tiles.size <= most) break;
    tiles.delete(key);
  }
}

// Sheet with everything on it. `area` is the visible part, `scale` the zoom on screen: screen points per point.
// `skip` leaves out objects by id. `plain` is the view for others and for printing: no hidden objects and frames.
// Use a canvas element, not an OffscreenCanvas: Firefox spaces text differently there.
export function drawPage(c, page, media, { skip, area: [x, y, w, h] = shown(c), scale = 1, plain = false, playing } = {}) {
  const list = [], area = [x, y, x + w, y + h], options = { scale, playing };
  let frames = 0;
  for (const t of page.items ?? []) {
    if (!sound(t) || !visible(page, t)) continue;
    const frame = t.kind === "Druckrahmen" && ++frames;
    if (skip?.has(t.id) || (plain && (frame || t.hidden))) continue;
    const [u, v, w, h] = bounds(t), more = 24 + (t.hidden ? 20 / scale : 0);
    list.push({ t, frame, room: [u - more, v - more, u + w + more, v + h + more] });
  }
  const m = c.getTransform(), mode = JSON.stringify([m.a, scale, page.id, page.paper, page.grid, page.tint]), board = boards.get(c.canvas);
  if (board?.mode === mode && !m.b && !m.c && m.a === m.d && m.a > 0) return drawTiles(c, page, media, list, area, options, board, m);
  // First time or zooming: straight to the canvas.
  boards.set(c.canvas, { mode, tiles: new Map(), items: null });
  paintArea(c, page, media, list, area, options);
}
