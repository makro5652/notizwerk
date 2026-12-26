// Small helpers for the interface. Text of people always goes in as text, never as HTML.
export const $ = (q, root = document) => root.querySelector(q);
export function h(tag, props = {}, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props ?? {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "style") for (const [n, x] of Object.entries(v)) n.startsWith("--") ? e.style.setProperty(n, x) : (e.style[n] = x);
    else if (k === "class") e.className = v;
    else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (k in e && k !== "list" && k !== "form") e[k] = v;
    else e.setAttribute(k, v === true ? "" : v);
  }
  e.append(...children.flat(9).filter((c) => c !== null && c !== undefined && c !== false));
  return e;
}
const paths = {
  side: "M3 5h18v14H3zM9 5v14M5 8h2M5 11h2", book: "M5 4h13v16H7a2 2 0 0 1-2-2zM5 18a2 2 0 0 1 2-2h11", clock: "M12 3a9 9 0 1 0 .1 0M12 7v5l3 2",
  home: "M4 11l8-7 8 7M6 10v10h4v-6h4v6h4V10", plus: "M12 5v14M5 12h14", pen: "M9 20l1-9 2-7 2 7 1 9M10 14h4", eye: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 .1 0",
  eyeoff: "M4 4l16 16M9 6a10 10 0 0 1 3-1c6 0 10 7 10 7a18 18 0 0 1-3 3.5M6 8a18 18 0 0 0-4 4s4 7 10 7a10 10 0 0 0 4-1",
  undo: "M9 6L4 10l5 4M4 10h10a5 5 0 0 1 0 10h-3", redo: "M15 6l5 4-5 4M20 10H10a5 5 0 0 0 0 10h3", search: "M10.5 4a6.5 6.5 0 1 0 .1 0M15.5 15.5L21 21",
  screen: "M3 5h18v12H3zM9 21h6M12 17v4", more: "M12 3a9 9 0 1 0 .1 0M8 12h.01M12 12h.01M16 12h.01", select: "M7 3l11 11h-6l-2 6z", lasso: "M12 5c5 0 8 2 8 5s-3 5-8 5-8-2-8-5 3-5 8-5M8 14c-2 2 0 4 2 3s1-3-1-3-1 5-4 6",
  hand: "M8 12V6a1.5 1.5 0 0 1 3 0v5V4.5a1.5 1.5 0 0 1 3 0V11V6a1.5 1.5 0 0 1 3 0v9a6 6 0 0 1-11 3l-3-5a1.5 1.5 0 0 1 2.5-1.5L8 14",
  marker: "M5 20h14M9 15l-2 2h4l8-9-3-3-8 8zM14 7l3 3", eraser: "M4 14l9-9 6 6-9 9H8zM8 10l6 6", shapes: "M9 3a6 6 0 1 0 .1 0M10 10h11v11H10z", insert: "M12 3a9 9 0 1 0 .1 0M12 8v8M8 12h8",
  laser: "M12 5a7 7 0 1 0 .1 0M12 2v6M12 16v6M2 12h6M16 12h6", brush: "M20 4c-5 2-8 5-10 9l2 2c4-2 6-5 8-11M9 14c-3 0-3 3-5 5 3 1 7 1 7-3", ball: "M4 20l3-1L19 7l-2-2L5 17z",
  felt: "M6 20l2-6 8-10 4 4-10 8zM8 14l3 3", close: "M6 6l12 12M18 6L6 18", down: "M6 9l6 6 6-6", left: "M15 5l-7 7 7 7", right: "M9 5l7 7-7 7", up: "M6 15l6-6 6 6", star: "M12 4l2.4 5.2 5.6.7-4.1 3.9 1.1 5.7-5-2.8-5 2.8 1.1-5.7L4 9.9l5.6-.7z",
  folder: "M3 6h6l2 2h10v11H3zM3 11h18", section: "M7 4h10v16l-5-4-5 4z", page: "M6 3h8l4 4v14H6zM14 3v4h4", cards: "M5 9h14v11H5zM7 6h10M9 3h6", pin: "M9 4h6l-1 7 3 3H7l3-3zM12 14v7",
  center: "M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M12 11.5a.5.5 0 1 0 .1 0", image: "M3 5h18v14H3zM3 16l5-5 5 5 3-3 5 4M16 8h.01", pdf: "M6 3h8l4 4v14H6zM9 12h6M9 15h6M9 18h3", mic: "M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3M6 11a6 6 0 0 0 12 0M12 17v4",
  table: "M3 5h18v14H3zM3 10h18M3 14.5h18M9 5v14M15 5v14", link: "M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1", smile: "M12 3a9 9 0 1 0 .1 0M9 10h.01M15 10h.01M8 14c2 3 6 3 8 0", clip: "M8 12l6-6a3 3 0 0 1 4 4l-8 8a5 5 0 0 1-7-7l7-7",
  formula: "M17 5H8l5 7-5 7h9", trash: "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6", copy: "M8 8h12v12H8zM4 16V4h12", lock: "M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3", unlock: "M6 11h12v9H6zM8 11V8a4 4 0 0 1 7.5-2", rotl: "M9 9h11v11H9zM4 12V8a4 4 0 0 1 4-4h3M9 2L11 4 9 6",
  rotr: "M4 9h11v11H4zM20 12V8a4 4 0 0 0-4-4h-3M15 2l-2 2 2 2", speak: "M4 9h4l5-4v14l-5-4H4zM16 9a4 4 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11", bold: "M7 4h6a4 4 0 0 1 0 8H7zM7 12h7a4 4 0 0 1 0 8H7z", italic: "M10 4h8M6 20h8M14 4l-4 16", underline: "M7 4v7a5 5 0 0 0 10 0V4M6 20h12", strike: "M4 12h16M16 7c-1-4-9-4-9 0 0 5 10 4 10 9 0 4-9 5-10 0",
  al: "M4 6h16M4 10h10M4 14h16M4 18h10", ac: "M4 6h16M7 10h10M4 14h16M7 18h10", ar: "M4 6h16M10 10h10M4 14h16M10 18h10", aj: "M4 6h16M4 10h16M4 14h16M4 18h16", bullets: "M9 6h11M9 12h11M9 18h11M4 6h.01M4 12h.01M4 18h.01", numbers: "M10 6h10M10 12h10M10 18h10M4 4l1-.5V8M4 15h2l-2 3h2", checks: "M10 6h10M10 12h10M10 18h10M3 6l1.5 1.5L7 5M3 17l1.5 1.5L7 16", indent: "M4 5h16M11 10h9M11 14h9M4 19h16M4 9l3 3-3 3", outdent: "M4 5h16M11 10h9M11 14h9M4 19h16M7 9l-3 3 3 3",
  fill: "M5 13l7-8 7 8-7 6zM12 5L9 2M20 15c2 3 1 5 0 5s-2-2 0-5", pipette: "M4 20l1-4 8-8 3 3-8 8zM12 7l5 5M15 8l2-3a2 2 0 0 1 3 3l-3 2", warp: "M3 16c4 0 4-8 9-8s5 8 9 8M12 8V3M10 5l2-2 2 2", space: "M4 5h16M4 19h16M12 8v8M9.5 10.5L12 8l2.5 2.5M9.5 13.5L12 16l2.5-2.5", frame: "M6 2v16h16M2 6h16v16", layers: "M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5", grid: "M4 4h16v16H4zM4 9.3h16M4 14.7h16M9.3 4v16M14.7 4v16", paper: "M6 3h12v18H6z", print: "M7 8V3h10v5M5 8h14v9h-3M8 17H5M8 14h8v7H8z", sync: "M4 12a8 8 0 0 1 14-5l2 2M20 4v5h-5M20 12a8 8 0 0 1-14 5l-2-2M4 20v-5h5", archive: "M3 5h18v4H3zM5 9v11h14V9M10 13h4", crop: "M6 2v16h16M2 6h16v16", sun: "M12 8a4 4 0 1 0 .1 0M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19", check: "M5 12l5 5 9-10", tag: "M4 4h8l8 8-8 8-8-8zM8 8h.01", bolt: "M13 2L5 13h6l-1 9 8-11h-6z", help: "M12 3a9 9 0 1 0 .1 0M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-1 .5-1 1-1 2M12 17h.01", full: "M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5", timer: "M12 6a7.5 7.5 0 1 0 .1 0M12 10v4M9 2h6", play: "M7 4l13 8-13 8z", stop: "M6 6h12v12H6z", people: "M9 5a3 3 0 1 0 .1 0M3 20c0-9 12-9 12 0M16 6a3 3 0 0 1 0 6M17 14c3 0 4 3 4 6",
};
export function icon(name, filled) {
  const s = document.createElementNS("http://www.w3.org/2000/svg", "svg"), p = document.createElementNS(s.namespaceURI, "path");
  s.setAttribute("viewBox", "0 0 24 24");
  s.setAttribute("aria-hidden", "true");
  if (filled) s.classList.add("filled");
  p.setAttribute("d", paths[name] ?? paths.page);
  s.append(p);
  return s;
}
// A button with a symbol. `label` is what it says, `text` shows it.
export const btn = (name, label, onclick, { text, on, cls = "", ...more } = {}) =>
  h("button", { type: "button", class: "icon " + cls + (on ? " on" : ""), title: label, "aria-label": label, "aria-pressed": on === undefined ? undefined : String(!!on), onclick, ...more }, name && icon(name), text && h("span", {}, text));
export const say = (text, props = {}) => h("button", { type: "button", ...props }, text);

let toastTimer;
export function toast(text, action, run) {
  const t = $("#notice");
  t.replaceChildren(h("span", {}, text), action ? say(action, { onclick: () => ((t.hidden = true), run()) }) : "", btn("close", "Hinweis schließen", () => (t.hidden = true)));
  t.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (t.hidden = true), action ? 8000 : 6000);
}
export const fail = (e) => toast(e?.message ?? String(e));
export const guard = (f) => async (...a) => {
  try {
    return await f(...a);
  } catch (e) {
    fail(e);
  }
};

// MARK: Menus and popovers

let shut = () => {};
export const closePop = () => shut();
export function pop(anchor, content, { cls = "", keep } = {}) {
  shut();
  const box = h("div", { class: "pop " + cls }, content), back = document.activeElement;
  document.body.append(box);
  const r = anchor.getBoundingClientRect?.() ?? anchor;
  const place = () => {
    const w = box.offsetWidth, hh = box.offsetHeight, below = r.bottom + 6;
    box.style.left = Math.max(6, Math.min(innerWidth - w - 6, r.left)) + "px";
    box.style.top = Math.max(6, below + hh > innerHeight - 6 ? (r.top - hh - 6 > 6 ? r.top - hh - 6 : innerHeight - hh - 6) : below) + "px";
  };
  place();
  const size = new ResizeObserver(place);
  size.observe(box);
  const away = (e) => {
    if (!box.contains(e.target) && !e.target.closest?.(".pop,dialog")) {
      if (keep && e.target.closest?.(".stage")) return;
      shut();
    }
  };
  const key = (e) => {
    if (e.key === "Escape") {
      e.stopPropagation();
      shut();
      back?.focus?.({ preventScroll: true });
    }
    const all = [...box.querySelectorAll("[role=menuitem]:not(:disabled)")];
    if (!all.length || !["ArrowDown", "ArrowUp"].includes(e.key)) return;
    e.preventDefault();
    e.stopPropagation();
    all.at((all.indexOf(document.activeElement) + (e.key === "ArrowDown" ? 1 : -1)) % all.length)?.focus();
  };
  addEventListener("pointerdown", away, true);
  addEventListener("keydown", key, true);
  shut = () => {
    removeEventListener("pointerdown", away, true);
    removeEventListener("keydown", key, true);
    size.disconnect();
    box.remove();
    shut = () => {};
  };
  return box;
}
// items: [label, action, {icon, checked, disabled, danger}], "-" for a line, a string for a heading
// and [label, items] for a menu below.
export function menu(anchor, items) {
  const list = items.filter(Boolean).map((i) => {
    if (i === "-") return h("hr");
    if (typeof i === "string") return h("div", { class: "head" }, i);
    const [text, run, o = {}] = i, sub = Array.isArray(run);
    return h("button", {
      type: "button", role: "menuitem", class: o.danger ? "danger" : "", disabled: o.disabled || (sub && !run.length),
      onclick: () => {
        if (sub) return menu(anchor, [["‹ Zurück", () => menu(anchor, items)], "-", text, ...run]);
        shut();
        guard(run)();
      },
    }, o.checked ? icon("check") : o.icon ? icon(o.icon) : h("i"), h("span", {}, text), sub && icon("right"));
  });
  const box = pop(anchor, list, { cls: "menu" });
  box.setAttribute("role", "menu");
  box.querySelector("button:not(:disabled)")?.focus({ preventScroll: true });
  return box;
}
export const drop = (label, items, props = {}) =>
  h("button", { type: "button", class: "drop", "aria-haspopup": "menu", ...props, onclick: (e) => menu(e.currentTarget, items()) }, props.icon && icon(props.icon), h("span", {}, label), icon("down"));

// MARK: Dialogs

export function sheet(title, content, { cls = "", onclose } = {}) {
  shut();
  const d = h("dialog", { class: cls, "aria-label": title }, h("header", {}, h("h2", {}, title), btn("close", "Schließen", () => d.close())), h("div", { class: "body" }, content));
  d.addEventListener("close", () => {
    d.remove();
    onclose?.();
  });
  d.addEventListener("pointerdown", (e) => e.target === d && d.close());
  document.body.append(d);
  d.showModal();
  return d;
}
export const ask = (title, value = "", { action = "Fertig", lines, hint, type } = {}) =>
  new Promise((ok) => {
    let result = null;
    const input = lines ? h("textarea", { value, rows: lines, "aria-label": title }) : h("input", { value, type: type ?? "text", maxLength: 2000, "aria-label": title });
    const d = sheet(title, h("form", {
      onsubmit: (e) => {
        e.preventDefault();
        result = input.value;
        d.close();
      },
    }, input, hint && h("p", { class: "dim" }, hint), h("footer", {}, say("Abbrechen", { onclick: () => d.close() }), h("button", { class: "main" }, action))), { onclose: () => ok(result) });
    input.focus();
    input.select();
  });
export const confirmed = (title, text, action, danger) =>
  new Promise((ok) => {
    let yes = false;
    const d = sheet(title, [h("p", {}, text), h("footer", {}, say("Abbrechen", { onclick: () => d.close() }), say(action, { class: danger ? "danger main" : "main", onclick: () => ((yes = true), d.close()) }))], { onclose: () => ok(yes) });
  });
export const pickFiles = (accept, multiple) =>
  new Promise((ok) => {
    const f = h("input", { type: "file", accept, multiple, hidden: true, onchange: () => (ok([...f.files]), f.remove()), oncancel: () => (ok([]), f.remove()) });
    document.body.append(f);
    f.click();
  });
export function saveFile(blob, name) {
  const a = h("a", { href: URL.createObjectURL(blob), download: name.replace(/[/\\:]/g, "-") });
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}

// MARK: Colours

const solid = { "Schwarz · Pantone Black 6 C": "101820", "Pantone Cool Gray 11 C": "53565A", "Pantone Cool Gray 7 C": "97999B", "Weiß": "FFFFFF", "Pantone Classic Blue 19-4052": "0F4C81", "Pantone 286 C": "0033A0", "Pantone 300 C": "005EB8", "Pantone Process Blue C": "0085CA", "Pantone 3272 C": "00A499", "Pantone 348 C": "00843D", "Pantone 376 C": "84BD00", "Pantone Yellow C": "FEDD00", "Pantone 123 C": "FFC72C", "Pantone 151 C": "FF8200", "Pantone Warm Red C": "F9423A", "Pantone 485 C": "DA291C", "Pantone 199 C": "D50032", "Pantone Rhodamine Red C": "E10098", "Pantone 527 C": "8031A7", "Pantone 2685 C": "330072", "Pantone 469 C": "693F23" };
const pastel = { "Pastellgelb · Pantone 100 C": "F6EB61", "Pastellgrün · Pantone 365 C": "C2E189", "Pastellblau · Pantone 290 C": "B9D9EB", "Pastellrosa · Pantone 182 C": "FABBCB", "Pastellorange · Pantone 1345 C": "FDD086" };
let recent = JSON.parse(localStorage.getItem("notizwerk-farben") ?? "[]");
export function colors(anchor, value, choose, { none } = {}) {
  const pick = (c) => {
    if (c) {
      recent = [c, ...recent.filter((x) => x !== c)].slice(0, 8);
      localStorage.setItem("notizwerk-farben", JSON.stringify(recent));
    }
    choose(c);
  };
  const dot = (c, name = "#" + c) => h("button", { type: "button", class: "swatch" + (c === value ? " on" : ""), title: name, "aria-label": name, style: { background: "#" + c }, onclick: () => (shut(), pick(c)) });
  const own = h("input", { type: "color", value: "#" + (value || "000000"), "aria-label": "Eigene Farbe", onchange: () => pick(own.value.slice(1).toUpperCase()) });
  pop(anchor, [
    h("div", { class: "head" }, "Farben"), h("div", { class: "swatches" }, dot("000000", "Schwarz"), Object.entries(solid).map(([n, c]) => dot(c, n))),
    h("div", { class: "head" }, "Pastell"), h("div", { class: "swatches" }, Object.entries(pastel).map(([n, c]) => dot(c, n))),
    recent.length > 0 && [h("div", { class: "head" }, "Zuletzt"), h("div", { class: "swatches" }, recent.map((c) => dot(c)))],
    h("label", { class: "row" }, "Eigene Farbe", own), none && say(none, { onclick: () => (shut(), choose(null)) }),
    h("small", { class: "dim" }, "Pantone-Farben sind für den Bildschirm angenähert."),
  ], { cls: "colors" });
}
export const colorDot = (label, value, choose, o) =>
  h("button", { type: "button", class: "dot", title: label, "aria-label": label, onclick: (e) => colors(e.currentTarget, value, choose, o) }, h("i", { class: value ? "" : "none", style: value ? { background: "#" + value } : {} }));
