// The sheet on the screen: view, drawing and what fingers, pen and mouse do.
import { $, toast } from "./dom.js";
import { state } from "./store.js";
import { bounds, drawItem, drawPage, finish, hit } from "./render.js";
import { media } from "./media.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
const { board, selection } = T;

export const view = { x: 0, y: 0, z: 1, w: 1, h: 1 };
const views = new Map(); // Where every page was left.
let stage, base, over, bc, oc, dpr = 1;
let skip = new Set(); // Objects that are drawn on the upper layer for now.
let act = null, laser = [], hover = null;
export const hooks = { text() {}, open() {}, moved() {}, reflow: (t, w) => ({ ...t, textWidth: w }) };
export const setSkip = (ids) => {
  skip = new Set(ids);
  redraw();
};
export const toPage = (x, y) => {
  const r = stage.getBoundingClientRect();
  return [(x - r.left - view.x) / view.z, (y - r.top - view.y) / view.z];
};
export const center = () => [(view.w / 2 - view.x) / view.z, (view.h / 2 - view.y) / view.z];
// Where something new belongs: the middle of what is seen, on the paper.
export function spot() {
  const c = center(), s = g.paperBox(T.current());
  return s ? [Math.min(s[2], Math.max(0, c[0])), Math.min(s[3], Math.max(0, c[1]))] : c;
}

// MARK: Drawing

let plan, late, shown = { x: 0, y: 0, z: 1 }, cost = 0, since = 0;
export function redraw() {
  plan ??= requestAnimationFrame(() => {
    plan = null;
    render();
    paint();
  });
}
function render() {
  clearTimeout(late);
  late = null;
  const p = T.current(), start = performance.now();
  bc.setTransform(1, 0, 0, 1, 0, 0);
  bc.clearRect(0, 0, base.width, base.height);
  shown = { ...view };
  base.style.transform = "";
  since = start;
  if (!p) return;
  bc.setTransform(dpr * view.z, 0, 0, dpr * view.z, dpr * view.x, dpr * view.y);
  const area = [-view.x / view.z, -view.y / view.z, view.w / view.z, view.h / view.z];
  drawPage(bc, p, media, { skip, area, scale: view.z, plain: board.privacy, playing: board.playing });
  cost = performance.now() - start;
}
let strip;
// While moving, a slow page is only shifted as a picture and drawn again when there is time.
function moved() {
  views.set(state.page, { ...view });
  hooks.moved();
  if (cost < 12) return redraw();
  const k = view.z / shown.z;
  base.style.transform = `translate(${view.x - shown.x * k}px,${view.y - shown.y * k}px) scale(${k})`;
  clearTimeout(late);
  if (k === 1 && performance.now() - since > 300 + cost * 2) redraw();
  else late = setTimeout(redraw, 100);
  repaint();
}
function repaint() {
  strip ??= requestAnimationFrame(() => {
    strip = null;
    paint();
  });
}
function paint() {
  oc.setTransform(1, 0, 0, 1, 0, 0);
  oc.clearRect(0, 0, over.width, over.height);
  const p = T.current();
  if (!p) return;
  oc.setTransform(dpr * view.z, 0, 0, dpr * view.z, dpr * view.x, dpr * view.y);
  if (act?.items) for (const t of act.items()) drawItem(oc, t, media);
  if (!board.privacy && !T.locked()) {
    const t = T.titleOf(p);
    if (t && !t.value && board.editor?.item.id !== t.id && g.visible(p, t)) {
      oc.fillStyle = "#A3ABB6";
      oc.font = `bold ${t.ink.width}px system-ui, sans-serif`;
      oc.fillText("Titel", t.box[0][0], t.box[0][1] + t.ink.width);
    }
  }
  if (selection.size && !board.editor && !board.privacy) {
    const list = act?.items && act.moves ? act.items() : T.selected();
    if (list.length) {
      if (list.length > 1)
        for (const t of list) {
          oc.strokeStyle = "#087FE866";
          oc.lineWidth = 1 / view.z;
          oc.strokeRect(...bounds(t));
        }
      new g.Frame(list, view.z).draw(oc, view.z);
    }
  }
  act?.paint?.(oc);
  if (laser.length) drawLaser();
  if (hover && !act && ["Radierer", "Verformen"].includes(board.tool)) ring(hover, board.tool === "Radierer" ? 10 / view.z : board.warp);
}
function ring(p, r) {
  oc.strokeStyle = "#5F6875";
  oc.lineWidth = 1 / view.z;
  oc.beginPath();
  oc.arc(...p, r, 0, 7);
  oc.stroke();
}
function drawLaser() {
  const now = performance.now();
  laser = laser.map((l) => l.filter((q) => !l.end || now - l.end < 700)).filter((l) => l.length);
  oc.save();
  oc.lineCap = oc.lineJoin = "round";
  for (const l of laser) {
    const alpha = l.end ? 1 - (now - l.end) / 700 : 1, line = (w, c, a) => {
      oc.globalAlpha = alpha * a;
      oc.strokeStyle = oc.fillStyle = c;
      oc.lineWidth = w / view.z;
      oc.beginPath();
      for (const q of l) oc.lineTo(...q);
      oc.stroke();
    };
    for (const w of [21, 16, 11, 7]) line(w, "#FF2D3F", 0.05);
    line(5, "#FF2D3F", 0.85);
    line(1.6, "#FFD9DC", 1);
    if (!l.end)
      for (const [r, a] of [[13, 0.12], [9.5, 0.2], [6, 1], [2.2, 1]]) {
        oc.globalAlpha = a;
        oc.fillStyle = r > 3 ? "#FF2D3F" : "#fff";
        oc.beginPath();
        oc.arc(...l.at(-1), r / view.z, 0, 7);
        oc.fill();
      }
  }
  oc.restore();
  if (laser.some((l) => l.end)) repaint();
}

// MARK: View. Above and to the left of the start view a second swipe is needed.

const wide = () => (g.paperBox(T.current()) ?? [0, 0, 700])[2];
const open = [false, false], armed = [0, 0];
function limit() {
  const p = T.current(), b = p && g.extent(p), z = view.z;
  const l = [Math.max(18, (view.w - wide() * z) / 2), 50];
  if (b) [0, 1].forEach((k) => b[k] < 0 && (l[k] = Math.max(l[k], 18 - b[k] * z)));
  return l;
}
let pull = [0, 0];
function panBegin() {
  const l = limit(), now = performance.now();
  [view.x, view.y].forEach((v, k) => (open[k] = v > l[k] + 1 || now - armed[k] < 1000));
  pull = [0, 0];
}
export function panBy(dx, dy, always) {
  const l = limit();
  [dx, dy].forEach((d, k) => {
    const key = k ? "y" : "x", old = view[key];
    let to = old + d;
    if (!always && !open[k] && to > l[k]) {
      to = Math.max(old, l[k]);
      pull[k] += d;
    }
    view[key] = Math.min(old > l[k] || to <= l[k] || always || open[k] ? to : l[k], 1e6);
  });
  moved();
}
function panEnd() {
  [0, 1].forEach((k) => {
    if (!open[k] && pull[k] > 20 && pull[k] * 2 > Math.abs(pull[1 - k])) armed[k] = performance.now();
  });
}
export function zoomTo(z, x = view.w / 2, y = view.h / 2, always) {
  z = Math.min(12, Math.max(0.05, z));
  const k = z / view.z;
  Object.assign(view, { z, x: x - (x - view.x) * k, y: y - (y - view.y) * k });
  if (!always) {
    const l = limit();
    if (!open[0]) view.x = Math.min(view.x, l[0]);
    if (!open[1]) view.y = Math.min(view.y, l[1]);
  }
  moved();
}
export function standard() {
  const p = T.current();
  if (!p) return;
  const W = wide(), z = Math.min(1.5, Math.max(0.1, (view.w - 36) / W));
  let [ox, oy] = [0, 0];
  const b = g.extent(p);
  if (!g.paperBox(p) && b && !g.touches(b, [0, 0, 700, 500])) [ox, oy] = b;
  Object.assign(view, { z, x: Math.max(18, (view.w - W * z) / 2) - ox * z, y: 50 - oy * z });
  moved();
}
export function fit(b = null) {
  const p = T.current();
  b ??= g.union([g.paperBox(p), g.extent(p)].filter(Boolean)) ?? [0, 0, 700, 500];
  const z = Math.min(2, Math.max(0.05, Math.min((view.w - 72) / Math.max(1, b[2]), (view.h - 72) / Math.max(1, b[3]))));
  Object.assign(view, { z, x: view.w / 2 - (b[0] + b[2] / 2) * z, y: view.h / 2 - (b[1] + b[3] / 2) * z });
  moved();
}
export function fitWidth() {
  const b = g.paperBox(T.current()) ?? g.extent(T.current()) ?? [0, 0, 700, 500];
  const z = Math.min(12, (view.w - 50) / b[2]);
  Object.assign(view, { z, x: view.w / 2 - (b[0] + b[2] / 2) * z, y: 25 - b[1] * z });
  moved();
}
export function show(id) {
  const old = views.get(id);
  cost = 0;
  if (old) Object.assign(view, old, { w: stage.clientWidth, h: stage.clientHeight }), moved();
  else standard();
}

// MARK: Pointers

const touches = new Map();
let pinch = null, penAt = -1e9, space = false, wheelAt = 0;
const reach = (e) => (e.pointerType === "touch" ? 14 : 8) / view.z;
// The topmost object at a place.
export function pick(p, r, ok = (t) => T.free(T.current(), t)) {
  const s = T.current();
  for (let i = s.items.length - 1; i >= 0; i--) {
    const t = s.items[i];
    if (!ok(t)) continue;
    const [x, y, w, h] = bounds(t);
    if (p[0] < x - r || p[1] < y - r || p[0] > x + w + r || p[1] > y + h + r) continue;
    if (hit({ ...s, items: [t] }, p, r)) return t;
  }
  return null;
}
function down(e) {
  if (e.target.closest(".edit,.grid,.float")) return;
  if (!T.current()) return;
  if (e.pointerType === "pen") {
    penAt = performance.now();
    if (!board.penOnly) T.set({ penOnly: true });
  }
  // The palm next to a pen.
  if (e.pointerType === "touch" && (act?.pen || performance.now() - penAt < 400)) return;
  if (board.editor) {
    const p = toPage(e.clientX, e.clientY);
    T.finishEdit();
    if (board.tool === "Text" && !pick(p, reach(e), (t) => g.isText(t) && T.free(T.current(), t))) {
      T.tool("Auswahl");
      return;
    }
  }
  document.activeElement?.blur?.();
  stage.focus({ preventScroll: true });
  stage.setPointerCapture(e.pointerId);
  e.preventDefault();
  if (e.pointerType === "touch") {
    touches.set(e.pointerId, [e.clientX, e.clientY]);
    if (touches.size === 2) {
      act?.cancel?.();
      act = null;
      T.refresh();
      setSkip([]);
      panBegin();
      pinch = spread();
      return;
    }
    if (touches.size > 2) return;
  }
  if (act) return;
  const p = toPage(e.clientX, e.clientY);
  const pan = e.button === 1 || space || board.tool === "Hand" || (e.pointerType === "touch" && board.penOnly && board.tool !== "Laser");
  if (e.button > 1) return;
  act = pan || board.privacy && board.tool !== "Laser" ? panning(e, p) : begin(e, p);
  if (act) Object.assign(act, { id: e.pointerId, pen: e.pointerType === "pen", at: [e.clientX, e.clientY], from: [e.clientX, e.clientY] });
  if (act?.follows) follow();
  repaint();
}
const spread = () => {
  const [a, b] = [...touches.values()], r = stage.getBoundingClientRect();
  return { d: Math.max(10, g.dist(a, b)), x: (a[0] + b[0]) / 2 - r.left, y: (a[1] + b[1]) / 2 - r.top };
};
function move(e) {
  hover = e.pointerType === "touch" ? null : toPage(e.clientX, e.clientY);
  if (touches.has(e.pointerId)) touches.set(e.pointerId, [e.clientX, e.clientY]);
  if (pinch && touches.size >= 2) {
    const now = spread();
    panBy(now.x - pinch.x, now.y - pinch.y);
    if (Math.abs(now.d / pinch.d - 1) > 0.002) zoomTo((view.z * now.d) / pinch.d, now.x, now.y);
    pinch = now;
    return;
  }
  if (!act) return cursor(e);
  if (act.id !== e.pointerId) return;
  if (act.pen) penAt = performance.now();
  act.at = [e.clientX, e.clientY];
  const list = act.many ? (e.getCoalescedEvents?.() ?? []) : [];
  for (const c of list.length ? list : [e]) act.move?.(toPage(c.clientX, c.clientY), c);
  repaint();
}
function up(e) {
  const cancelled = e.type === "pointercancel";
  if (touches.delete(e.pointerId) && pinch) {
    if (touches.size < 2) {
      pinch = null;
      panEnd();
      // The other finger does not start to draw.
      touches.clear();
    }
    return;
  }
  if (act?.id !== e.pointerId) return;
  const a = act;
  if (cancelled) a.cancel?.();
  act = null;
  if (!cancelled) a.end?.(toPage(e.clientX, e.clientY), e);
  if (skip.size && !board.editor) setSkip([]);
  T.refresh();
  redraw();
}
// The view runs along when an object is dragged to the edge.
function follow() {
  const a = act;
  const tick = () => {
    if (act !== a) return;
    const r = stage.getBoundingClientRect(), d = [0, 0];
    [[a.at[0] - r.left, view.w], [a.at[1] - r.top, view.h]].forEach(([v, size], k) => {
      const way = a.at[k] - a.from[k];
      if (v < 36 && way < -8) d[k] = Math.min(12, (36 - v) / 3);
      if (v > size - 36 && way > 8) d[k] = -Math.min(12, (v - size + 36) / 3);
    });
    if (d[0] || d[1]) {
      panBy(...d, true);
      a.move(toPage(...a.at), a.last ?? {});
    }
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}
function cursor(e) {
  const t = board.tool;
  let c = { Hand: "grab", Text: "text", Auswahl: "default", Radierer: "none", Laser: "none" }[t] ?? "crosshair";
  if (space) c = "grab";
  else if (t === "Auswahl" && selection.size && hover) {
    const grip = new g.Frame(T.selected(), view.z).grip(hover, view.z);
    if (grip) c = { rotate: "grab", corner: grip.i % 2 ? "nesw-resize" : "nwse-resize", edge: grip.i % 2 ? "ew-resize" : "ns-resize", move: "move" }[grip.kind];
  }
  stage.style.cursor = c;
  if (["Radierer", "Verformen"].includes(t)) repaint();
}

// MARK: What each tool does

function panning(e, p) {
  let last = [e.clientX, e.clientY], way = 0;
  panBegin();
  return {
    move(_, m) {
      const d = [m.clientX - last[0], m.clientY - last[1]];
      last = [m.clientX, m.clientY];
      way += Math.hypot(...d);
      panBy(...d);
    },
    end() {
      panEnd();
      if (way > 6 || board.privacy) return;
      const t = pick(p, 8 / view.z);
      if (t?.role === "title") hooks.text(t);
      else if (t && ["Link", "Audio", "Datei"].includes(t.kind)) hooks.open(t);
    },
  };
}
function begin(e, p) {
  const t = board.tool;
  if (t === "Laser") {
    const l = [p];
    laser.push(l);
    return { many: true, move: (q) => l.push(q), end: () => (l.end = performance.now()), cancel: () => (l.end = 0.001) };
  }
  if (t === "Auswahl") return selecting(e, p);
  if (t === "Lasso") return lasso(p);
  if (t === "Pipette") return pipette(e);
  const reason = T.locked();
  if (reason) {
    toast(reason);
    return panning(e, p);
  }
  const s = T.current();
  if (s.off?.includes(board.layer) && !["Radierer", "Verformen", "Platz einfügen"].includes(t)) {
    toast(`Die Ebene „${board.layer}“ ist ausgeblendet.`);
    return null;
  }
  if (g.strokes.includes(t)) return stroke(e, p);
  if (t === "Radierer") return erasing(p);
  if (t === "Text") return { end: () => hooks.text(pick(p, reach(e), (x) => g.isText(x) && T.free(s, x)), p) };
  if (t === "Platz einfügen") return spacing(p);
  if (t === "Verformen") return warping(p);
  if (t === "Fläche füllen") return { end: (_, u) => filling(p, u.altKey) };
  return shaping(p);
}
const force = (e) => Math.max(0.2, Math.min(1.65, e.pressure * 1.5 + 0.15));
function stroke(e, p) {
  const kind = board.tool, slot = T.ink(), k = { ...slot, width: slot.width * T.factor(kind) };
  const pressed = kind === "Stift" && slot.pressure && e.pointerType === "pen";
  let points = [p], widths = [force(e)], straight = false, cached;
  const build = () =>
    (cached ??= g.mirrored(finish(g.make(kind, [[0, 0], [0, 0]], { points: points.length > 1 ? points : [p, [p[0] + 0.01, p[1]]], ink: k, ...(pressed ? { tiltWidths: points.length > 1 ? widths : [widths[0], widths[0]] } : {}) })), board.mirror, middleOf()));
  return {
    many: true, items: build,
    move(q, m) {
      straight = m.shiftKey;
      cached = null;
      if (straight) return (points = [p, g.straight(p, q)]), (widths = [widths[0], widths[0]]);
      if (g.dist(q, points.at(-1)) * view.z < 0.7) return;
      points.push(q);
      widths.push(force(m));
    },
    end() {
      cached = null;
      T.add(build().map((t) => (board.recognize ? g.recognized(t) : t)), { choose: false });
    },
  };
}
const middleOf = () => {
  const s = g.paperBox(T.current());
  return s ? [s[2] / 2, s[3] / 2] : [350, 250];
};
function shaping(p) {
  const kind = board.tool, k = T.shapeInk();
  let q = p, shift = false;
  const build = () => {
    const tiny = g.dist(p, q) * view.z < 4;
    if (kind === "Druckrahmen") return [g.make(kind, g.rectOf(p, tiny ? [p[0] + 300, p[1] + 200] : q))];
    if (kind === "Linie" || kind === "Pfeil") return [g.path(kind, [p, tiny ? [p[0] + 120, p[1]] : shift ? g.straight(p, q) : q], k)];
    if (g.sides[kind]) return [g.polygon(g.sides[kind], p, tiny ? p : q, k)];
    let to = tiny ? [p[0] + 120, p[1] + 80] : q;
    if (shift && !tiny) {
      const d = Math.max(Math.abs(to[0] - p[0]), Math.abs(to[1] - p[1]));
      to = [p[0] + d * Math.sign(to[0] - p[0] || 1), p[1] + d * Math.sign(to[1] - p[1] || 1)];
    }
    return [g.make(kind, g.rectOf(p, to), { ink: k })];
  };
  return {
    follows: true, items: () => (g.dist(p, q) * view.z < 4 ? [] : build()),
    move: (x, m) => ((q = x), (shift = m.shiftKey ?? shift)),
    end: () => T.add(build()),
  };
}
function erasing(p) {
  let last = p, list = T.current().items, changed = false;
  const s = T.current(), whole = board.erase !== "Teilstück";
  const rub = (q) => {
    const r = 10 / view.z;
    let next = null;
    list.forEach((t, i) => {
      if (!T.free(s, t) || !T.erasable(t)) return;
      const [x, y, w, h] = bounds(t);
      if (q[0] < x - r || q[1] < y - r || q[0] > x + w + r || q[1] > y + h + r || !hit({ ...s, items: [t] }, q, r)) return;
      next ??= [...list];
      next[i] = whole ? [] : g.fragments(t, q, r);
    });
    if (next) {
      list = next.flat();
      changed = true;
      const left = new Set(list);
      skip = new Set(s.items.filter((t) => !left.has(t)).map((t) => t.id));
      redraw();
    }
  };
  rub(p);
  const old = new Set(s.items);
  return {
    many: true, items: () => list.filter((t) => !old.has(t)),
    move(q) {
      const n = Math.min(60, Math.ceil((g.dist(last, q) * view.z) / 6));
      for (let i = 1; i <= n; i++) rub([last[0] + ((q[0] - last[0]) * i) / n, last[1] + ((q[1] - last[1]) * i) / n]);
      last = q;
    },
    paint: () => ring(last, 10 / view.z),
    end: () => changed && T.items(() => list),
  };
}
function selecting(e, p) {
  const s = T.current(), touch = e.pointerType !== "mouse";
  const frame = selection.size && new g.Frame(T.selected(), view.z);
  let grip = frame && frame.grip(p, view.z, touch);
  const add = e.shiftKey || e.metaKey;
  const over_ = pick(p, reach(e));
  if (!grip || (grip.kind === "move" && (add || (over_ && !selection.has(over_.id) && selection.size === 1)))) {
    if (!over_) return marquee(p, add);
    const ids = T.grouped([over_]);
    if (add) {
      const had = selection.has(over_.id);
      for (const id of ids) had ? selection.delete(id) : selection.add(id);
      T.refresh();
      return null;
    }
    if (!selection.has(over_.id)) T.select(ids);
    grip = { kind: "move" };
  }
  if (T.locked()) return { end() {} };
  const from = T.selected(), box = new g.Frame(from, view.z);
  let now = from, far = false;
  return {
    follows: grip.kind !== "rotate", moves: true, items: () => (far ? now : []),
    move(q, m) {
      if (!far && g.dist(p, q) * view.z < (touch ? 6 : 3)) return;
      if (!far) {
        far = true;
        setSkip(selection);
      }
      now = from.map((t) => box.target(t, grip, p, q, { shift: m.shiftKey, snap: board.snap !== !!m.altKey, reflow: hooks.reflow }));
    },
    end() {
      if (!far) {
        // A second tap opens, a tap on an unselected title too.
        const t = from.length === 1 && from[0], twice = t && selecting.last === t.id && performance.now() - selecting.at < 450;
        selecting.last = t?.id;
        selecting.at = performance.now();
        if (twice || t?.role === "title") g.isText(t) ? hooks.text(t, p) : hooks.open(t, p);
        return;
      }
      const map = new Map(now.map((t) => [t.id, t]));
      T.items((l) => l.map((t) => map.get(t.id) ?? t));
    },
  };
}
function marquee(p, add) {
  let q = p;
  const box = () => g.rectOf(p, q).flat();
  return {
    follows: true, move: (x) => (q = x),
    paint(c) {
      c.fillStyle = "#087FE81A";
      c.strokeStyle = "#087FE8";
      c.lineWidth = 1 / view.z;
      c.fillRect(...box());
      c.strokeRect(...box());
    },
    end() {
      const s = T.current(), small = g.dist(p, q) * view.z < 4;
      const list = small ? [] : s.items.filter((t) => T.free(s, t) && g.touches(box(), bounds(t)));
      T.select([...(add ? selection : []), ...T.grouped(list)]);
    },
  };
}
function lasso(p) {
  const l = [p];
  return {
    many: true, move: (q) => l.push(q),
    paint(c) {
      c.strokeStyle = "#087FE8";
      c.lineWidth = 1.5 / view.z;
      c.setLineDash([6 / view.z, 4 / view.z]);
      c.beginPath();
      for (const q of l) c.lineTo(...q);
      c.stroke();
      c.setLineDash([]);
    },
    end() {
      const s = T.current(), o = new Path2D();
      for (const q of l) o.lineTo(...q);
      o.closePath();
      oc.setTransform(1, 0, 0, 1, 0, 0);
      const inside = (q) => oc.isPointInPath(o, ...q);
      const list = l.length < 3 ? [] : s.items.filter((t) => {
        if (!T.free(s, t)) return false;
        if (!g.isStroke(t)) return inside(g.middle(t));
        const m = g.matrix(t);
        return t.points.some((q) => inside(g.apply(m, [q[0] + t.box[0][0], q[1] + t.box[0][1]])));
      });
      T.set({ tool: "Auswahl" });
      T.select(T.grouped(list));
    },
  };
}
function spacing(p) {
  const s = T.current(), list = s.items.filter((t) => T.free(s, t) && t.box[0][1] >= p[1]);
  let dy = 0;
  setSkip(list.map((t) => t.id));
  return {
    follows: true, items: () => list.map((t) => g.shifted(t, 0, dy)), move: (q) => (dy = q[1] - p[1]),
    paint(c) {
      const x = -view.x / view.z, w = view.w / view.z;
      c.fillStyle = "#087FE822";
      c.fillRect(x, Math.min(p[1], p[1] + dy), w, Math.abs(dy));
      c.fillStyle = "#087FE8";
      for (const y of [p[1], p[1] + dy]) c.fillRect(x, y, w, 1 / view.z);
    },
    end: () => Math.abs(dy) > 1 && T.changeItems(list, (t) => g.shifted(t, 0, dy)),
  };
}
function warping(p) {
  const s = T.current();
  const list = selection.size ? T.selected() : s.items.filter((t) => T.free(s, t) && t.points.length > 1);
  let now = list.filter((t) => t.points.length > 1), last = p;
  const first = new Map(now.map((t) => [t.id, t]));
  return {
    items: () => now.filter((t) => t !== first.get(t.id)),
    move(q) {
      if (g.dist(last, q) * view.z < 2) return;
      now = now.map((t) => (g.touches(bounds(t), [Math.min(last[0], q[0]) - board.warp, Math.min(last[1], q[1]) - board.warp, Math.abs(q[0] - last[0]) + 2 * board.warp, Math.abs(q[1] - last[1]) + 2 * board.warp]) ? g.pushed(t, last, q, board.warp) : t));
      last = q;
      const ids = now.filter((t) => t !== first.get(t.id)).map((t) => t.id);
      if (ids.length !== skip.size) setSkip(ids);
    },
    paint: () => ring(last, board.warp),
    end() {
      const map = new Map(now.map((t) => [t.id, t]));
      if (now.some((t) => t !== first.get(t.id))) T.items((l) => l.map((t) => map.get(t.id) ?? t));
    },
  };
}
function filling(p, away) {
  const s = T.current();
  const t = s.items.findLast((x) => {
    const o = T.free(s, x) && g.closed(x);
    if (!o) return false;
    oc.setTransform(1, 0, 0, 1, 0, 0);
    return oc.isPointInPath(o, ...g.apply(g.inverse(g.matrix(x)), p));
  });
  if (!t) return toast("Hier ist keine geschlossene Form.");
  T.changeItems([t], ({ fill, ...x }) => (away ? x : { ...x, fill: board.inks.Stift.color }));
}
function pipette(e) {
  const r = stage.getBoundingClientRect();
  return {
    end(_, u) {
      const d = bc.getImageData((u.clientX - r.left) * dpr, (u.clientY - r.top) * dpr, 1, 1).data;
      const c = [...d].slice(0, 3).map((v) => v.toString(16).padStart(2, "0")).join("").toUpperCase();
      board.tool = board.before ?? "Stift";
      T.setInk({ color: c });
    },
  };
}
// Shown while keys are held.
export const holdSpace = (on) => {
  space = on;
  stage.style.cursor = on ? "grab" : "default";
};
export const busy = () => !!act || !!pinch;

export function start() {
  stage = $(".stage");
  [base, over] = stage.querySelectorAll("canvas");
  bc = base.getContext("2d");
  oc = over.getContext("2d");
  media.ready = redraw;
  const resize = () => {
    const old = view.w;
    // shortcut: at most two dots per point, more only for very sharp phones.
    dpr = Math.min(2, devicePixelRatio || 1);
    view.w = stage.clientWidth;
    view.h = stage.clientHeight;
    for (const c of [base, over]) {
      c.width = view.w * dpr;
      c.height = view.h * dpr;
      c.style.width = view.w + "px";
      c.style.height = view.h + "px";
    }
    // The sheet stays in the middle when columns come and go.
    if (old > 1 && T.current()) view.x += (view.w - old) / 2;
    if (T.current()) {
      if (!open[0]) view.x = Math.min(view.x, limit()[0]);
      hooks.moved();
      render();
      paint();
    }
  };
  new ResizeObserver(resize).observe(stage);
  resize();
  stage.addEventListener("pointerdown", down);
  stage.addEventListener("pointermove", move);
  stage.addEventListener("pointerup", up);
  stage.addEventListener("pointercancel", up);
  stage.addEventListener("pointerleave", () => ((hover = null), repaint()));
  stage.addEventListener("contextmenu", (e) => !e.target.closest(".edit,.grid") && e.preventDefault());
  let ending;
  stage.addEventListener("wheel", (e) => {
    if (e.target.closest(".scroll")) return;
    e.preventDefault();
    if (!T.current()) return;
    const now = performance.now(), r = stage.getBoundingClientRect(), k = e.deltaMode ? 20 : 1;
    if (now - wheelAt > 250) panBegin();
    wheelAt = now;
    clearTimeout(ending);
    ending = setTimeout(panEnd, 250);
    if (e.ctrlKey || e.metaKey) zoomTo(view.z * Math.exp(-e.deltaY * k * (Math.abs(e.deltaY) < 30 ? 0.01 : 0.0025)), e.clientX - r.left, e.clientY - r.top);
    else e.shiftKey && !e.deltaX ? panBy(-e.deltaY * k, 0) : panBy(-e.deltaX * k, -e.deltaY * k);
  }, { passive: false });
}
