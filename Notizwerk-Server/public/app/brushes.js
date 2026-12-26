// Brush strokes: the same samples, random numbers and grain as Brushes.swift, BrushTexture.swift and Drawing.swift.
import { StrokeCurve, color, filtered } from "./format.js";

// 64 bit arithmetic on two halves, BigInt is too slow for thousands of grains.
let hi = 0, lo = 0;
function mul(bh, bl) {
  const al = lo & 0xffff, ah = lo >>> 16, cl = bl & 0xffff, ch = bl >>> 16;
  const low = al * cl, m1 = ah * cl + (low >>> 16), m2 = al * ch + (m1 & 0xffff);
  const top = ah * ch + (m1 >>> 16) + (m2 >>> 16);
  hi = (top + Math.imul(hi, bl) + Math.imul(lo, bh)) >>> 0;
  lo = ((m2 << 16) | (low & 0xffff)) >>> 0;
}
function next() {
  mul(0x5851f42d, 0x4c957f2d);
  const sum = lo + 0xf767814f;
  hi = (hi + 0x14057b7e + (sum > 0xffffffff ? 1 : 0)) >>> 0;
  lo = sum >>> 0;
  return (hi >>> 8) / 16777216;
}
export function seed(index) {
  const n = index + 1;
  hi = Math.floor(n / 4294967296) >>> 0;
  lo = n >>> 0;
  mul(0x9e3779b9, 0x7f4a7c15);
  let l = (lo ^ ((lo >>> 30) | (hi << 2))) >>> 0;
  hi = (hi ^ (hi >>> 30)) >>> 0;
  lo = l;
  mul(0xbf58476d, 0x1ce4e5b9);
  l = (lo ^ ((lo >>> 27) | (hi << 5))) >>> 0;
  hi = (hi ^ (hi >>> 27)) >>> 0;
  lo = l;
  return next;
}
// Smooth random curve, the same for every piece of a stroke.
function drift(x, lane) {
  const i = Math.floor(x), f = x - i, s = f * f * (3 - 2 * f);
  return seed(i * 8191 + lane * 131)() * (1 - s) + seed((i + 1) * 8191 + lane * 131)() * s;
}

// A virtual slanted nib keeps direction-sensitive strokes available with a mouse.
export function strokeWidths(t, pts) {
  if (t.kind !== "Stift" || pts.length < 2) return null;
  const { nib, width } = t.ink, pressure = t.tiltWidths?.length === pts.length ? t.tiltWidths : null;
  if (nib !== "fountain" && nib !== "brush") return pressure;
  const way = [0];
  for (let i = 1; i < pts.length; i++) way.push(way[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  const end = way.at(-1), taper = Math.max(0.001, Math.min(end * 0.35, width * 2.5));
  const raw = pts.map((_, i) => {
    const p = pts[Math.max(0, i - 1)], q = pts[Math.min(pts.length - 1, i + 1)], a = Math.atan2(q[1] - p[1], q[0] - p[0]);
    return nib === "fountain" ? 0.5 + 0.78 * Math.abs(Math.sin(a - 0.42)) : 0.65 + 0.66 * Math.abs(Math.sin(a));
  });
  return pts.map((_, i) => {
    // Mouse positions are whole pixels. Without an average the width would flicker.
    const near = raw.slice(Math.max(0, i - 3), i + 4);
    const factor = ((pressure?.[i] ?? 1) * near.reduce((a, b) => a + b, 0)) / near.length;
    if (nib === "fountain") return factor;
    return factor * (0.2 + 0.8 * Math.sin((Math.min(1, Math.min(way[i], end - way[i]) / taper) * Math.PI) / 2));
  });
}
// Everything that is more than a line of constant width.
export const isBrush = (t) =>
  t.kind === "Stift" && (t.ink.tip != null || ["pencil", "fountain", "brush"].includes(t.ink.nib) || (t.tiltWidths != null && t.tiltWidths.length === t.points.length));

// Points of a pen along its curve, close enough together to look round.
function penSamples(t) {
  const pts = filtered(t);
  if (!pts.length) return [];
  const widths = strokeWidths(t, pts), radius = (i) => (t.ink.width / 2) * (widths?.[i] ?? 1);
  const out = [{ x: pts[0][0], y: pts[0][1], angle: 0, radius: radius(0), distance: 0, index: 0 }], curve = new StrokeCurve(pts);
  for (let i = 1; i < pts.length; i++) {
    if (pts[i][0] === pts[i - 1][0] && pts[i][1] === pts[i - 1][1]) continue;
    const n = curve.pieces(i);
    for (let k = 1; k <= n; k++) {
      const f = k / n, [x, y, angle] = curve.at(i, f);
      out.push({ x, y, angle, radius: radius(i - 1) * (1 - f) + radius(i) * f, distance: 0, index: out.length });
    }
  }
  return out;
}
// Sampled by distance, independent of the event rate.
const discrete = ["Perlen", "Striche", "Kreuze", "Sterne", "Sprühfarbe", "Schraffur"];
export function brushSamples(t) {
  const pts = filtered(t), { ink } = t;
  if (!pts.length) return [];
  const w = Math.max(0.001, ink.width), step = Math.max(w * Math.max(0.05, ink.spacing ?? 0.17), 0.24), way = [0];
  for (let i = 1; i < pts.length; i++) way.push(way[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  const length = way.at(-1);
  if (!Number.isFinite(length)) return [];
  if (length < 0.00001) return [{ x: pts[0][0], y: pts[0][1], angle: 0, radius: w * 0.5, distance: 0, index: 0 }];
  // Pieces of an erased stroke keep sampling on the grid of the original stroke.
  const offset = t.strokeStart ?? 0, total = Math.max(t.strokeLength ?? 0, offset + length), interval = Math.max(step, total / 4096);
  const epsilon = interval * 0.0001, stops = [];
  if (discrete.includes(ink.tip)) {
    for (let n = Math.ceil((offset - epsilon) / interval); n * interval <= offset + length + epsilon; n++) stops.push([Math.min(length, Math.max(0, n * interval - offset)), n]);
  } else {
    let n = Math.floor((offset + epsilon) / interval);
    stops.push([0, n++]);
    for (; n * interval < offset + length - epsilon; n++) stops.push([n * interval - offset, n]);
    stops.push([length, n]);
  }
  const pressure = t.tiltWidths?.length === pts.length ? t.tiltWidths : null, taperLength = Math.max(0.001, Math.min(total * 0.36, w * 3));
  const curve = new StrokeCurve(pts);
  let i = 1;
  return stops.map(([d, index]) => {
    while (i + 1 < pts.length && (way[i] < d || way[i] === way[i - 1])) i++;
    const f = Math.min(1, Math.max(0, (d - way[i - 1]) / Math.max(0.000001, way[i] - way[i - 1])));
    const [x, y, angle] = curve.at(i, f), force = (pressure?.[i - 1] ?? 1) * (1 - f) + (pressure?.[i] ?? 1) * f, distance = offset + d;
    const edge = Math.min(1, Math.max(0, Math.min(distance, total - distance)) / taperLength), taper = 1 - (1 - edge) * (ink.taper ?? 0);
    return { x, y, angle, radius: w * 0.5 * Math.max(0.05, Math.min(1.5, force)) * Math.max(0.05, taper), distance, index };
  });
}

// Paper grain and soft dabs, computed once and shared by all strokes.
const side = 256, images = new Map();
function field(octaves, low) {
  hi = 0;
  lo = low;
  const sum = new Float64Array(side * side);
  for (const [cells, weight] of octaves) {
    const grid = Float64Array.from({ length: cells * cells }, next), f = cells / side;
    for (let y = 0, at = 0; y < side; y++)
      for (let x = 0; x < side; x++) {
        const i = Math.floor(x * f), j = Math.floor(y * f), a = x * f - i, b = y * f - j;
        const s = a * a * (3 - 2 * a), t = b * b * (3 - 2 * b), k = (i + 1) % cells, l = (j + 1) % cells;
        const top = grid[j * cells + i] * (1 - s) + grid[j * cells + k] * s, under = grid[l * cells + i] * (1 - s) + grid[l * cells + k] * s;
        sum[at++] += weight * (top * (1 - t) + under * t);
      }
  }
  // Even distribution: a threshold of 0.4 covers exactly 40 percent of the area.
  const out = new Float32Array(sum.length);
  Uint32Array.from(sum.keys()).sort((a, b) => sum[a] - sum[b]).forEach((i, rank) => (out[i] = rank / sum.length));
  return out;
}
let tooth, cloud;
function image(key, size, [r, g, b], alpha) {
  let found = images.get(key);
  if (found) return found;
  if (images.size > 400) images.clear();
  found = new OffscreenCanvas(size, size);
  const c = found.getContext("2d"), data = c.createImageData(size, size);
  for (let y = 0, i = 0; y < size; y++)
    for (let x = 0; x < size; x++, i += 4) data.data.set([r, g, b, Math.floor(Math.min(1, Math.max(0, alpha(x, y))) * 255)], i);
  c.putImageData(data, 0, 0);
  images.set(key, found);
  return found;
}
// Finer grain than pixels has to be averaged, a pattern would only pick single grains.
function reduced(key, image, size) {
  let found = images.get(key + "/" + size);
  if (found) return found;
  found = new OffscreenCanvas(size, size);
  const c = found.getContext("2d");
  c.imageSmoothingQuality = "high";
  c.drawImage(image, 0, 0, size, size);
  images.set(key + "/" + size, found);
  return found;
}
const clamp = (v) => Math.min(1, Math.max(0, v));
// Paper that takes colour on the given share of its surface, with its name.
function paper(coverage) {
  const step = Math.round(clamp(coverage) * 40), level = (step / 40) * 1.16 - 0.08;
  tooth ??= field([[256, 0.3], [128, 0.45], [32, 0.25]], 7);
  return ["p" + step, image("p" + step, side, [0, 0, 0], (x, y) => (level - tooth[y * side + x]) / 0.16 + 0.5)];
}
// Pigment that dried unevenly.
function pigment(strength) {
  const step = Math.round(clamp(strength) * 20);
  cloud ??= field([[8, 0.4], [20, 0.3], [64, 0.2], [256, 0.1]], 11);
  return ["w" + step, image("w" + step, side, [0, 0, 0], (x, y) => 1 - (step / 20) * 0.62 * cloud[y * side + x])];
}
const dab = (rgb) =>
  image("d" + rgb, 128, rgb, (x, y) => {
    const d = Math.hypot(x - 63.5, y - 63.5) / 63.5;
    return d >= 1 ? 0 : (Math.exp(-3.2 * d * d) - Math.exp(-3.2)) / (1 - Math.exp(-3.2));
  });
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(color(hex).slice(i, i + 2), 16));

// One coat of colour. Paper lets it through only in part, lifting takes colour away again.
function recipe(ink) {
  const texture = ink.texture ?? 0.58, more = 1.35 - 0.6 * texture, steps = [1, 2, 3, 4, 5, 6, 7, 8];
  const plain = (...alphas) => alphas.map((alpha) => ({ scale: 1, alpha }));
  if (ink.tip == null && ink.nib === "pencil") return { grain: 0.3125, coats: [{ scale: 1.12, alpha: 0.62, paper: 0.55 }, { scale: 0.74, alpha: 0.8, paper: 0.8 }] };
  switch (ink.tip) {
    case "Kreide":
      return { coats: [[1, 0.26], [0.88, 0.52], [0.7, 0.72]].map(([scale, p]) => ({ scale, alpha: 1, paper: p * more })) };
    case "Kohle":
      return { coats: [{ scale: 0.94, alpha: 0.42, paper: 0.85 }, ...[[1, 0.2], [0.8, 0.4], [0.52, 0.58]].map(([scale, p]) => ({ scale, alpha: 0.85, paper: p * more }))] };
    // Pigment gathers at the rim, so the inside is thinned step by step.
    case "Lasur":
      return { mottle: texture, coats: [{ scale: 1, alpha: 1 }, ...steps.map((k) => ({ scale: 1 - k * 0.045, alpha: 0.075, lift: true }))] };
    case "Borsten":
      return { coats: plain(0.2, 0.45, 0.7, 0.95) };
    case "Sprühfarbe":
      return { coats: plain(0.35, 0.65, 0.95) };
    case "Licht":
      return { coats: [{ scale: 0.38, alpha: 0.85 }, { scale: 0.17, alpha: 1, white: true }] };
    case "Airbrush":
      return { coats: [] };
    default:
      return { coats: plain(1) };
  }
}

const ground = 99; // Paint between the bristles. Its ends are straight.
function build(t) {
  const { ink } = t, { tip } = ink, { coats, grain = 0.5, mottle = 0 } = recipe(ink), texture = ink.texture ?? 0.58;
  const samples = tip == null ? penSamples(t) : brushSamples(t);
  const layers = coats.map(() => []), paths = coats.map(() => null), lanes = new Map();
  const on = (k) => (paths[k] ??= new Path2D());
  const disk = (k, x, y, r) => {
    const p = on(k);
    p.moveTo(x + r, y);
    p.arc(x, y, r, 0, 2 * Math.PI);
  };
  const shape = (k, ...points) => {
    const p = on(k);
    points.forEach((q, i) => (i ? p.lineTo(q[0], q[1]) : p.moveTo(q[0], q[1])));
    p.closePath();
  };
  let section = false;
  // A band of changing width with round ends. Neighbours share their edge.
  function strand(lane, layer, x, y, r) {
    const a = lanes.get(lane);
    if (!a) return void lanes.set(lane, { x, y, r, layer, angle: null });
    if (Math.hypot(x - a.x, y - a.y) <= 0.0001) return;
    const angle = Math.atan2(y - a.y, x - a.x), nx = Math.sin(angle), ny = -Math.cos(angle);
    const d = a.angle == null ? Infinity : angle - a.angle, turn = Math.abs(d === Infinity ? d : d - 2 * Math.PI * Math.round(d / (2 * Math.PI)));
    if (turn > 0.4) {
      a.left = [a.x + nx * a.r, a.y + ny * a.r];
      a.right = [a.x - nx * a.r, a.y - ny * a.r];
    }
    if (section || (turn > 0.4 && (lane !== ground || a.angle != null))) disk(layer, a.x, a.y, a.r);
    const left = [x + nx * r, y + ny * r], right = [x - nx * r, y - ny * r];
    shape(layer, a.left, left, right, a.right);
    lanes.set(lane, { x, y, r, layer, angle, left, right });
  }
  let broad;
  samples.forEach((s, number) => {
    // Many short paths are filled faster than one with thousands of overlapping parts.
    section = number > 0 && number % 40 === 0;
    if (section) paths.forEach((p, k) => p && (layers[k].push(p), (paths[k] = null)));
    const { x, y, radius: r } = s, cos = Math.cos(s.angle), sin = Math.sin(s.angle), way = s.distance / Math.max(0.01, ink.width);
    const point = (along, across) => [x + r * (along * cos - across * sin), y + r * (along * sin + across * cos)];
    switch (tip ?? null) {
      case null: case "Kreide": case "Kohle": case "Licht":
        coats.forEach((c, k) => strand(k, k, x, y, r * c.scale));
        break;
      case "Airbrush":
        break;
      case "Lasur": {
        const edge = 1 - texture * 0.2 * drift(way * 1.7, 1);
        coats.forEach((c, k) => strand(k, k, x, y, r * edge * c.scale));
        break;
      }
      case "Bandzug": {
        // A flat pen held at a fixed angle.
        const a = [x + 0.8 * r, y - 0.52 * r], b = [x - 0.8 * r, y + 0.52 * r];
        if (broad) {
          const [c, d] = broad;
          if ((a[0] - d[0]) * (b[1] - c[1]) - (a[1] - d[1]) * (b[0] - c[0]) > 0) shape(0, c, a, b, d);
          else shape(0, d, b, a, c);
        }
        broad = [a, b];
        [a, [x, y], b].forEach((p, k) => strand(k, 0, ...p, r * 0.07));
        break;
      }
      case "Doppelspur":
        for (const k of [0, 1]) strand(k, 0, ...point(0, k ? 0.58 : -0.58), r * 0.19);
        break;
      case "Welle":
        strand(0, 0, ...point(0, 0.62 * Math.sin(way * 3)), r * 0.15);
        break;
      case "Borsten":
        strand(ground, 0, x, y, r * 0.86);
        for (let k = 0; k < 19; k++) {
          // Hairs run dry and take up colour again gradually.
          const wet = drift(way * 0.55 + k * 7.3, k) * 1.5 - texture * 0.75, shift = (drift(way * 0.4, k + 40) - 0.5) * 0.07;
          strand(k, 1 + ((k * 7) % 3), ...point(0, (k - 9) * 0.102 + shift), r * (0.045 + 0.055 * drift(k * 3.7, 77)) * clamp(wet * 2.5));
        }
        break;
      case "Sprühfarbe": {
        const random = seed(s.index);
        for (let k = 0; k < 26; k++) {
          const far = random() ** 0.72 * (0.72 + texture * 0.36), angle = random() * 2 * Math.PI, size = 0.014 + 0.05 * random() ** 4;
          disk(k % 3, ...point(far * Math.cos(angle), far * Math.sin(angle)), Math.max(0.22, r * size));
        }
        break;
      }
      case "Perlen":
        disk(0, x, y, r * 0.72);
        break;
      case "Sterne":
        shape(0, ...Array.from({ length: 10 }, (_, j) => {
          const a = (j * Math.PI) / 5 - Math.PI / 2, size = r * (j % 2 ? 0.43 : 1);
          return [x + Math.cos(a) * size, y + Math.sin(a) * size];
        }));
        break;
      case "Kreuze": case "Striche": case "Schraffur":
        for (const angle of tip === "Kreuze" ? [0.785, -0.785] : [tip === "Schraffur" ? -1.12 : 0]) {
          const u = Math.cos(angle) * 0.86, v = Math.sin(angle) * 0.86, w = tip === "Schraffur" ? 0.12 : 0.23;
          shape(0, point(u - v * w, v + u * w), point(u + v * w, v - u * w), point(-u + v * w, -v - u * w), point(-u - v * w, -v + u * w));
        }
        break;
      // "Tusche", and what a newer app may bring.
      default:
        strand(0, 0, x, y, r * (0.33 + 0.67 * Math.abs(Math.sin(s.angle - 0.35))));
    }
  });
  for (const [key, a] of lanes) if (key !== ground) disk(a.layer, a.x, a.y, a.r);
  paths.forEach((p, k) => p && layers[k].push(p));
  const soft = tip === "Airbrush" || tip === "Licht";
  // The regular distance. First and last step are shorter and differ after erasing.
  const gap = samples.length > 3 ? samples[2].distance - samples[1].distance : ink.width * (ink.spacing ?? 0.17);
  return {
    coats, layers, grain, mottle, dabs: soft ? samples : [],
    flow: 1 - (tip === "Airbrush" ? 0.1 : 0.16) ** Math.min(1, (gap / Math.max(0.001, ink.width)) * 2),
    // The grain belongs to the place where the stroke began. It must not swim while drawing.
    anchor: t.grain ?? t.points[0] ?? [0, 0],
  };
}

let spare;
const sheet = (w, h) => {
  spare ??= new OffscreenCanvas(1, 1);
  spare.width = w; // Also clears it.
  spare.height = h;
  return spare.getContext("2d");
};
export function gradient(c, ink, [w, h]) {
  const g = c.createLinearGradient(0, 0, w, h);
  g.addColorStop(0, color(ink.color));
  g.addColorStop(1, color(ink.end));
  return g;
}
// Fills a new canvas of the given place, density in pixels per point.
function render(t, geo, [x, y, w, h], density) {
  const size = [Math.max(1, Math.round(w * density)), Math.max(1, Math.round(h * density))];
  const picture = new OffscreenCanvas(...size), c = picture.getContext("2d"), { ink } = t, box = t.box[1];
  const place = (c) => c.setTransform(density, 0, 0, density, -x * density, -y * density);
  const tile = (c, [key, whole], unit) => {
    const pixels = Math.round(side * unit * density), small = pixels < side;
    const pattern = c.createPattern(small ? reduced(key, whole, pixels) : whole, "repeat");
    if (small) unit *= side / pixels;
    // The app draws its grain bottom up.
    pattern.setTransform(new DOMMatrix([unit, 0, 0, -unit, geo.anchor[0], geo.anchor[1]]));
    c.globalCompositeOperation = "destination-in";
    c.globalAlpha = 1;
    c.fillStyle = pattern;
    c.fillRect(x, y, w, h);
  };
  place(c);
  if (geo.dabs.length) {
    const a = rgb(ink.color), b = rgb(ink.end), square = Math.max(0.001, box[0] ** 2 + box[1] ** 2);
    c.globalAlpha = geo.flow;
    for (const s of geo.dabs) {
      if (s.x + s.radius < x || s.y + s.radius < y || s.x - s.radius > x + w || s.y - s.radius > y + h) continue;
      const f = ink.gradient ? Math.round(clamp((s.x * box[0] + s.y * box[1]) / square) * 24) / 24 : 0;
      c.drawImage(dab(a.map((v, i) => Math.round(v + (b[i] - v) * f))), s.x - s.radius, s.y - s.radius, s.radius * 2, s.radius * 2);
    }
  }
  geo.layers.forEach((sections, k) => {
    if (!sections.length) return;
    const coat = geo.coats[k], grouped = coat.paper != null || (coat.alpha < 1 && sections.length > 1), on = grouped ? sheet(...size) : c;
    c.globalAlpha = coat.alpha;
    c.globalCompositeOperation = coat.lift ? "destination-out" : "source-over";
    if (grouped) place(on);
    on.fillStyle = coat.white ? "#fff" : ink.gradient && !coat.lift ? gradient(on, ink, box) : color(ink.color);
    for (const path of sections) on.fill(path);
    if (!grouped) return;
    if (coat.paper != null) tile(on, paper(coat.paper), geo.grain);
    c.setTransform(1, 0, 0, 1, 0, 0);
    c.drawImage(spare, 0, 0);
    place(c);
  });
  if (geo.mottle > 0) tile(c, pigment(geo.mottle), 0.625);
  return picture;
}

// Geometry and pictures by object. The key notices changes in place, moving the box is none.
const known = new WeakMap(), pictures = new Set();
let held = 0;
const limit = 160e6;
export const signature = (t) => {
  const p = t.points, w = t.tiltWidths;
  return JSON.stringify([t.ink, t.kind, p.length, p[0], p[p.length >> 1], p.at(-1), w?.length, w?.at(-1), t.strokeStart, t.strokeLength, t.grain, t.box[1]]);
};
function drop(entry) {
  if (!pictures.delete(entry)) return;
  held -= entry.picture.width * entry.picture.height * 4;
  entry.picture = null;
}
function entryOf(t) {
  let entry = known.get(t);
  const key = signature(t);
  if (entry?.key === key && entry.points === t.points) return entry;
  if (entry) drop(entry);
  known.set(t, (entry = { key, points: t.points, geo: build(t), picture: null }));
  return entry;
}
// Expects the corner of the box at 0, 0.
export function drawBrush(c, t) {
  const entry = entryOf(t), { geo } = entry, { ink } = t, opacity = clamp(ink.opacity ?? 1);
  // Handwriting stays sharp as an outline. Only the elaborate brushes become images.
  if (ink.tip == null && !geo.coats.some((k) => k.paper != null) && opacity === 1) {
    c.fillStyle = ink.gradient ? gradient(c, ink, t.box[1]) : color(ink.color);
    for (const path of geo.layers[0]) c.fill(path);
    return;
  }
  const m = c.getTransform(), scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
  if (!(scale > 0) || !Number.isFinite(scale)) return;
  // The next half power of two, so zooming rarely renders again.
  const density = 2 ** (Math.ceil(Math.log2(scale) * 2 - 0.001) / 2), [ax, ay] = geo.anchor;
  // Pressure can widen pens beyond their box.
  const room = ink.width * (ink.tip == null ? 0.8 : 0.4);
  const edges = [-room, -room, t.box[1][0] + room, t.box[1][1] + room];
  // Pixels are counted from the start of the stroke, in steps of four, so erasing does not shift the grain.
  const snap = ([l, u, r, b]) => {
    const s = (v, a, up) => a + ((up ? Math.ceil : Math.floor)(((v - a) * density) / 4) * 4) / density;
    const [x, y] = [s(l, ax), s(u, ay)];
    return [x, y, s(r, ax, true) - x, s(b, ay, true) - y];
  };
  let area = snap(edges);
  // Too large at this zoom: only what is on the canvas, with some room for moving.
  if (area[2] * area[3] * density * density > 6e6 || Math.max(area[2], area[3]) * density > 8192) {
    const inv = m.inverse(), { width, height } = c.canvas;
    const seen = [[0, 0], [width, 0], [0, height], [width, height]].map(([x, y]) => inv.transformPoint({ x, y }));
    const xs = seen.map((p) => p.x), ys = seen.map((p) => p.y);
    const view = [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)];
    const cut = (more) => {
      const dx = (view[2] - view[0]) * more, dy = (view[3] - view[1]) * more;
      return [Math.max(edges[0], view[0] - dx), Math.max(edges[1], view[1] - dy), Math.min(edges[2], view[2] + dx), Math.min(edges[3], view[3] + dy)];
    };
    const need = cut(0), old = entry.area;
    if (need[0] >= need[2] || need[1] >= need[3]) return;
    const enough = entry.picture && entry.density === density && old[0] <= need[0] && old[1] <= need[1] && old[0] + old[2] >= need[2] && old[1] + old[3] >= need[3];
    area = enough ? old : snap(cut(0.25));
  }
  if (!entry.picture || entry.density !== density || entry.area.some((v, i) => v !== area[i])) {
    drop(entry);
    Object.assign(entry, { picture: render(t, geo, area, density), area, density });
    held += entry.picture.width * entry.picture.height * 4;
  }
  pictures.delete(entry); // Used last, dropped last.
  pictures.add(entry);
  for (const old of pictures) {
    if (held <= limit || old === entry) break;
    drop(old);
  }
  c.globalAlpha *= opacity;
  c.imageSmoothingQuality = "high";
  c.drawImage(entry.picture, ...entry.area);
}
