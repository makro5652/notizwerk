// Everything that comes from outside: pictures, PDF, files, recordings, stickers, links.
import { ask, closePop, h, menu, pickFiles, pop, saveFile, say, sheet, toast } from "./dom.js";
import { addFile, addPages, fileOf, own, page, setOwn, state, title, tree, uid, low } from "./store.js";
import { drawItem } from "./render.js";
import { openPDF, media } from "./media.js";
import * as g from "./geo.js";
import * as T from "./tools.js";
import { fit, spot } from "./canvas.js";
import { edit as editText, sized, speak } from "./write.js";
import { edit as editTable, newTable } from "./table.js";
const { board } = T;
export { newTable };

const ending = (name) => name.match(/\.([A-Za-z0-9]{1,10})$/)?.[1] ?? "bin";
const inside = (w, hh, W, H) => {
  const f = Math.min(1, W / w, H / hh);
  return [w * f, hh * f];
};
const around = ([x, y], [w, hh]) => [[x - w / 2, y - hh / 2], [w, hh]];
const allowed = () => {
  const reason = T.locked();
  if (reason) toast(reason);
  return !reason;
};
// Browsers do not show every format. What the app cannot count on becomes PNG.
async function picture(file) {
  const image = new Image(), url = URL.createObjectURL(file);
  image.src = url;
  try {
    await image.decode();
  } catch {
    throw Error("Dieses Bildformat kann der Browser nicht lesen. Bitte als JPEG oder PNG einfügen.");
  }
  const size = [image.naturalWidth || 400, image.naturalHeight || 300];
  if (/^image\/(png|jpeg|gif|tiff|heic)$/.test(file.type)) return { blob: file, end: { "image/png": "png", "image/jpeg": "jpg", "image/gif": "gif" }[file.type] ?? ending(file.name), size };
  const c = h("canvas", { width: size[0], height: size[1] });
  c.getContext("2d").drawImage(image, 0, 0, ...size);
  return { blob: await new Promise((ok) => c.toBlob(ok, "image/png")), end: "png", size };
}
export async function insertFiles(files, at) {
  if (!files.length || !allowed()) return;
  T.finishEdit();
  const list = [];
  let [x, y] = at ?? spot();
  for (const f of files) {
    if (f.type.startsWith("image/")) {
      const { blob, end, size } = await picture(f);
      list.push(g.make("Bild", around([x, y], inside(...size, 400, 480)), { asset: await addFile(blob, end), value: f.name }));
    } else if (f.type === "application/pdf" || /\.pdf$/i.test(f.name)) {
      if (list.length) T.add(list.splice(0));
      await insertPDF(f, [x, y]);
      continue;
    } else if (f.type.startsWith("audio/")) list.push(g.make("Audio", around([x, y], [290, 56]), { asset: await addFile(f, ending(f.name)), value: f.name }));
    else list.push(g.make("Datei", around([x, y], [304, 56]), { asset: await addFile(f, ending(f.name)), value: f.name }));
    x += 24;
    y += 24;
  }
  if (list.length) T.add(list);
}
export async function insertPDF(f, at) {
  const doc = await openPDF(f).catch(() => {
    throw Error("Diese PDF-Datei lässt sich nicht lesen.");
  });
  const name = f.name.replace(/\.pdf$/i, ""), n = doc.numPages;
  const choice = await new Promise((ok) => {
    let result = null;
    const pick = (v) => () => ((result = v), d.close());
    const d = sheet("PDF einfügen", [h("p", {}, `${name} · ${n} ${n === 1 ? "Seite" : "Seiten"}`), h("footer", {}, say("Als Objekt auf die Seite", { onclick: pick("one") }), say(n === 1 ? "Als neue Seite" : "Als neue Seiten", { class: "main", onclick: pick("pages") }))], { onclose: () => ok(result) });
  });
  if (!choice) return;
  const asset = await addFile(f, "pdf");
  const size = async (i) => {
    const v = (await doc.getPage(i)).getViewport({ scale: 1 });
    return [v.width, v.height];
  };
  if (choice === "one") return T.add([g.make("PDF", around(at ?? spot(), inside(...(await size(1)), 420, 500)), { asset, value: name, pdfCount: n, index: 1 })]);
  const sheets = [], node = page(state.page)?.node ?? state.book.toUpperCase();
  for (let i = 1; i <= n; i++) {
    const s = await size(i), paper = s[0] > s[1] ? "A4 Quer" : "A4 Hoch", [W, H] = g.sizes[paper], f2 = Math.min(W / s[0], H / s[1]);
    const text = (await (await doc.getPage(i)).getTextContent()).items.map((t) => t.str + (t.hasEOL ? "\n" : "")).join("");
    sheets.push({ id: uid(), book: "", name: `${name} · ${i}`, node, paper, grid: "Blanko", ...(text.trim() ? { pdfText: text } : {}), items: [g.make("PDF", around([W / 2, H / 2], [s[0] * f2, s[1] * f2]), { asset, index: i, locked: true, value: name })] });
  }
  T.go(addPages(sheets, state.page)[0]);
}
export const choosePicture = async () => allowed() && insertFiles(await pickFiles("image/*", true));
export const choosePDF = async () => allowed() && insertFiles(await pickFiles("application/pdf"));
export const chooseFile = async () => allowed() && insertFiles(await pickFiles("", true));

// MARK: Links

export async function insertLink() {
  if (!allowed()) return;
  const pages = tree(state.book).treePages().filter((id) => id !== state.page);
  const url = h("input", { type: "url", placeholder: "https://", "aria-label": "Adresse" }), name = h("input", { placeholder: "Beschriftung (freiwillig)", "aria-label": "Beschriftung" });
  const make = (value, label) => {
    d.close();
    T.add([g.make("Link", around(spot(), [330, 56]), { value, label })]);
  };
  const d = sheet("Link einfügen", [
    h("form", { onsubmit: (e) => {
      e.preventDefault();
      const v = /^[a-z]+:/i.test(url.value.trim()) ? url.value.trim() : "https://" + url.value.trim();
      if (!/^(https?:\/\/[^/\s]+|mailto:.+)/i.test(v)) return toast("Bitte eine Webadresse eingeben.");
      make(v, name.value.trim() || v.replace(/^https?:\/\//, ""));
    } }, url, name, h("footer", {}, h("button", { class: "main" }, "Einfügen"))),
    pages.length > 0 && [h("h3", {}, "Zu einer Seite dieses Hefts"), h("div", { class: "list" }, pages.map((id) => say(title(id), { onclick: () => make("notizwerk://" + id.toUpperCase(), title(id)) })))],
  ]);
  url.focus();
}
export function open(t, at) {
  if (t.kind === "Link") {
    if (t.value.startsWith("notizwerk://")) {
      const id = low(t.value.slice(12)), first = page(id) ? id : null;
      return first ? T.go(id) : toast("Diese Seite gibt es hier nicht.");
    }
    if (/^(https?|mailto):/i.test(t.value)) window.open(t.value, "_blank", "noopener,noreferrer");
    else toast("Dieser Link lässt sich im Browser nicht öffnen.");
  } else if (t.kind === "Tabelle") editTable(t, at);
  else if (t.kind === "Audio") play(t);
  else if (t.kind === "Datei") fileOf(t.asset).then((b) => saveFile(b, t.value)).catch((e) => toast(e.message));
  else if (t.kind === "Text") editText(t, at);
}

// MARK: Sound

const player = new Audio();
const stopSound = () => {
  player.pause();
  URL.revokeObjectURL(player.src);
  board.playing = null;
  T.refresh();
};
player.onended = stopSound;
export const playing = () => board.playing;
export async function play(t) {
  const same = board.playing === t.id;
  if (board.playing) stopSound();
  if (same) return;
  try {
    player.src = URL.createObjectURL(await fileOf(t.asset));
    await player.play();
    board.playing = t.id;
    T.refresh();
  } catch (e) {
    toast(e instanceof DOMException ? "Dieses Tonformat kann der Browser nicht abspielen." : e.message);
  }
}
// The app reads m4a and wav. A browser that records something else gives wav.
export async function record() {
  if (board.recording) return board.recording.stop();
  if (!allowed()) return;
  let stream;
  try {
    stream = await navigator.mediaDevices.getUserMedia({ audio: true });
  } catch {
    return toast("Kein Mikrofonzugriff. Bitte in den Einstellungen des Browsers prüfen.");
  }
  const mp4 = MediaRecorder.isTypeSupported("audio/mp4;codecs=mp4a.40.2") ? "audio/mp4;codecs=mp4a.40.2" : "";
  const rec = new MediaRecorder(stream, mp4 ? { mimeType: mp4, audioBitsPerSecond: 96000 } : {}), parts = [];
  const where = state.page, name = uid() + (mp4 ? ".m4a" : ".wav"), start = Date.now();
  rec.ondataavailable = (e) => parts.push(e.data);
  rec.onstop = async () => {
    stream.getTracks().forEach((t) => t.stop());
    board.recording = null;
    try {
      let blob = new Blob(parts, { type: mp4 ? "audio/mp4" : rec.mimeType });
      if (!mp4) blob = await wav(blob);
      await addFile(blob, name.slice(37), name);
      if (state.page !== where && page(where)) T.go(where);
      T.add([g.make("Audio", around(spot(), [288, 56]), { asset: name, value: "Aufnahme " + new Date(start).toLocaleString("de-DE", { dateStyle: "short", timeStyle: "short" }) })]);
    } catch (e) {
      toast("Die Aufnahme ließ sich nicht sichern. " + e.message);
    }
    T.refresh();
  };
  rec.start(1000);
  board.recording = { page: where, name, start, stop: () => rec.stop() };
  T.refresh();
}
async function wav(blob) {
  const rate = 22050, d = await new AudioContext().decodeAudioData(await blob.arrayBuffer()), off = new OfflineAudioContext(1, Math.ceil(d.duration * rate), rate), n = off.createBufferSource();
  n.buffer = d;
  n.connect(off.destination);
  n.start();
  const s = (await off.startRendering()).getChannelData(0), v = new DataView(new ArrayBuffer(44 + s.length * 2));
  const word = (at, t) => [...t].forEach((c, i) => v.setUint8(at + i, c.charCodeAt(0)));
  word(0, "RIFF"), v.setUint32(4, 36 + s.length * 2, true), word(8, "WAVEfmt "), v.setUint32(16, 16, true), v.setUint16(20, 1, true), v.setUint16(22, 1, true);
  v.setUint32(24, rate, true), v.setUint32(28, rate * 2, true), v.setUint16(32, 2, true), v.setUint16(34, 16, true), word(36, "data"), v.setUint32(40, s.length * 2, true);
  s.forEach((x, i) => v.setInt16(44 + i * 2, Math.max(-1, Math.min(1, x)) * 32767, true));
  return new Blob([v], { type: "audio/wav" });
}

// MARK: Stickers

const emoji = "✅ ❌ ⭐️ ❗️ ❓ 💡 👍 👏 😀 🙂 🤔 😮 🎯 📌 🔥 ⚠️ 🧪 ⚗️ 🔬 🧬 🌱 🌍 💧 ⚡️ 🔋 🧲 📖 ✏️ 📝 🏠 ⏰ 🎉 ❤️ 💚 💙 ➡️ ⬅️ ⬆️ ⬇️ 🔁".split(" ");
export async function stickers(anchor) {
  if (!allowed()) return;
  const mine = await own("stickers", []);
  const put = (t) => T.add([sized(g.make("Text", around(spot(), [60, 60]), { value: t, ink: { width: 48 } }))]);
  pop(anchor, [
    h("div", { class: "head" }, "Sticker"),
    h("div", { class: "stickers" }, emoji.map((e) => say(e, { onclick: () => (closePop(), put(e)) }))),
    h("div", { class: "head" }, "Eigene"),
    mine.length ? h("div", { class: "stickers wide" }, mine.map((s) => h("button", { type: "button", title: s.name, "aria-label": s.name, onclick: () => (closePop(), insertSticker(s)), oncontextmenu: (e) => {
      e.preventDefault();
      menu(e.currentTarget, [["Löschen", async () => setOwn("stickers", (await own("stickers", [])).filter((x) => x.id !== s.id)), { danger: true, icon: "trash" }]]);
    } }, preview(s.items, 84, 60)))) : h("p", { class: "dim" }, "Wähle etwas aus und sichere es als Sticker."),
    T.selection.size > 0 && say("Auswahl als Sticker sichern …", { onclick: saveSticker }),
    mine.length > 0 && h("small", { class: "dim" }, "Rechtsklick oder langes Drücken löscht einen eigenen."),
  ], { cls: "stickerpop" });
}
export async function saveSticker() {
  const items = T.selected().filter((t) => t.kind !== "Druckrahmen").map(({ recordingID, second, ...t }) => t);
  if (!items.length) return toast("Wähle zuerst etwas aus, das ein Sticker werden soll.");
  const name = await ask("Name des Stickers", "", { action: "Sichern" });
  if (!name) return;
  await setOwn("stickers", [...(await own("stickers", [])), { id: uid(), name, items }]);
  toast("Sticker gesichert");
}
function insertSticker(s) {
  const b = g.hull(s.items), [x, y] = spot(), group = s.items.length > 1 ? uid() : undefined;
  T.add(T.clones(s.items).map((t) => g.shifted({ ...t, locked: false, ...(group ? { group } : {}) }, x - b[0] - b[2] / 2, y - b[1] - b[3] / 2)));
}
export function preview(items, w, hh) {
  const c = h("canvas", { width: w * 2, height: hh * 2 }), b = g.hull(items), k = c.getContext("2d");
  if (!b) return c;
  const z = Math.min((w * 2 - 8) / Math.max(1, b[2]), (hh * 2 - 8) / Math.max(1, b[3]), 4);
  k.setTransform(z, 0, 0, z, w - (b[0] + b[2] / 2) * z, hh - (b[1] + b[3] / 2) * z);
  for (const t of items) drawItem(k, t, media);
  return c;
}

// MARK: Cropping a picture

export function crop(t) {
  const [x, y, w, hh] = g.whole(t), z = Math.min(1, (innerWidth - 90) / w, (innerHeight - 260) / hh), dpr = 2;
  let r = t.crop ? t.crop.flat() : [0, 0, 1, 1];
  const c = h("canvas", { width: w * z * dpr, height: hh * z * dpr, style: { width: w * z + "px", height: hh * z + "px" } }), k = c.getContext("2d");
  k.setTransform(z * dpr, 0, 0, z * dpr, -x * z * dpr, -y * z * dpr);
  const { crop: _, angle, sx, sy, marks, ...full } = t;
  drawItem(k, { ...full, box: [[x, y], [w, hh]] }, media);
  const frame = h("div", { class: "cropframe" }, ["nw", "ne", "se", "sw"].map((n) => h("i", { class: n })));
  const lay = () => Object.assign(frame.style, { left: r[0] * 100 + "%", top: r[1] * 100 + "%", width: r[2] * 100 + "%", height: r[3] * 100 + "%" });
  lay();
  const area = h("div", { class: "croparea", style: { width: w * z + "px" } }, c, frame);
  area.addEventListener("pointerdown", (e) => {
    const b = area.getBoundingClientRect(), at = (m) => [Math.min(1, Math.max(0, (m.clientX - b.left) / b.width)), Math.min(1, Math.max(0, (m.clientY - b.top) / b.height))];
    const p = at(e), old = [...r], near = (a, v, s) => Math.abs(a - v) * s < 24;
    const [l, rr] = [near(p[0], r[0], b.width), near(p[0], r[0] + r[2], b.width)], [u, d] = [near(p[1], r[1], b.height), near(p[1], r[1] + r[3], b.height)];
    area.setPointerCapture(e.pointerId);
    area.onpointermove = (m) => {
      const q = at(m), [dx, dy] = [q[0] - p[0], q[1] - p[1]];
      let [x1, y1, x2, y2] = [old[0], old[1], old[0] + old[2], old[1] + old[3]];
      if (!l && !rr && !u && !d) {
        const mx = Math.min(1 - x2, Math.max(-x1, dx)), my = Math.min(1 - y2, Math.max(-y1, dy));
        [x1, x2, y1, y2] = [x1 + mx, x2 + mx, y1 + my, y2 + my];
      } else {
        if (l) x1 = Math.min(x2 - 0.03, Math.max(0, x1 + dx));
        else if (rr) x2 = Math.max(x1 + 0.03, Math.min(1, x2 + dx));
        if (u) y1 = Math.min(y2 - 0.03, Math.max(0, y1 + dy));
        else if (d) y2 = Math.max(y1 + 0.03, Math.min(1, y2 + dy));
      }
      r = [x1, y1, x2 - x1, y2 - y1];
      lay();
    };
    area.onpointerup = () => (area.onpointermove = null);
  });
  const save = (v) => () => {
    d.close();
    T.changeItems([t], (o) => g.cropped(o, v ?? r));
  };
  const d = sheet("Zuschneiden", [area, h("footer", {}, say("Ganzes Bild", { onclick: save([0, 0, 1, 1]) }), say("Zuschneiden", { class: "main", onclick: save() }))]);
}
export const turnPDF = (t, by) => T.changeItems([t], (o) => ({ ...o, index: Math.min(o.pdfCount, Math.max(1, o.index + by)) }));
export const readAloud = (list) => speak(list.map((t) => t.value).join("\n"));
export const zoomSelection = () => fit(g.hull(T.selected()));
