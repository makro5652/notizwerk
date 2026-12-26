// Starts the web app: account, one writing tab at a time, keys, clipboard.
import { $, closePop, fail, guard, h, say, toast } from "./dom.js";
import * as S from "./store.js";
import * as T from "./tools.js";
import * as V from "./canvas.js";
import * as I from "./insert.js";
import * as P from "./panels.js";
import * as U from "./ui.js";
import { edit as editText, reflow, sized } from "./write.js";
import * as g from "./geo.js";
const { board } = T, { state } = S;

const wall = (text, action, run) => {
  document.querySelectorAll("dialog").forEach((d) => d.remove());
  document.body.replaceChildren(h("main", { class: "wall" }, h("h1", {}, "Notizwerk"), h("p", {}, text), say(action, { class: "main", onclick: run })));
};
async function begin() {
  U.theme();
  let me;
  try {
    me = await S.api("me");
  } catch (e) {
    if (e.status === 401) {
      await S.forgetOthers(null);
      return location.replace("/");
    }
    return wall(e.message, "Noch einmal", () => location.reload());
  }
  if (me.user.reset) return location.replace("/");
  const channel = new BroadcastChannel("notizwerk-" + me.user.id);
  if (location.hash === "#klasse") return watch(channel, me);
  // Two tabs writing into one store would undo each other.
  const free = await new Promise((ok) => {
    if (!navigator.locks) return ok(true);
    const held = new Promise((end) => (release = end));
    navigator.locks.request("notizwerk-" + me.user.id, { ifAvailable: true }, (l) => (ok(!!l), l && held));
  });
  if (!free)
    return wall("Notizwerk ist schon in einem anderen Tab offen.", "Hier weiterarbeiten", async (e) => {
      e.target.disabled = true;
      channel.postMessage({ take: true });
      navigator.locks.request("notizwerk-" + me.user.id, () => location.reload());
    });
  await S.forgetOthers(me.user.id);
  await S.start(me.user, me.license);
  U.build();
  V.start();
  Object.assign(V.hooks, { text: (t, at) => editText(t, at), open: I.open, reflow });
  T.onRefresh(() => {
    if (left) return;
    U.draw();
    share(channel);
  });
  S.onChange((error, note) => {
    if (error?.status === 401) return expired();
    if (error?.code === "license" || error?.status === 507) fail(error);
    if (note) toast(note);
    if (!state.book && S.library().length) U.openBook(S.library().includes(board.recent[0]) ? board.recent[0] : S.library()[0]);
    T.refresh();
  });
  channel.onmessage = async ({ data }) => {
    if (data.hello) share(channel, true);
    if (!data.take) return;
    T.finishEdit();
    left = true;
    await S.stop();
    release();
    wall("Notizwerk läuft jetzt in einem anderen Tab.", "Hier weiterarbeiten", () => location.reload());
  };
  const first = S.library();
  if (first.length) U.openBook(first.includes(board.recent[0]) ? board.recent[0] : first[0]);
  T.refresh();
  document.body.classList.add("ready");
  await S.sync();
}
let release = () => {}, left = false;
function expired() {
  toast("Die Anmeldung ist abgelaufen. Deine Änderungen bleiben in diesem Browser.", "Anmelden", () => location.assign("/"));
}
addEventListener("beforeunload", (e) => {
  if (left) return;
  board.editor?.draft?.();
  S.flush();
  if (S.unsaved()) e.preventDefault();
});
addEventListener("pagehide", () => !left && S.flush());
document.addEventListener("visibilitychange", () => {
  if (left || !state.user) return;
  if (document.hidden) board.editor?.draft?.(), S.flush();
  S.sync();
});
addEventListener("online", () => state.user && !left && S.sync());

// MARK: Class view in a tab of its own. It only shows, without private objects.

let sent;
function share(channel, always) {
  const p = T.current(), v = JSON.stringify([V.view.x, V.view.y, V.view.z, V.view.w]);
  if (!p || (!always && sent?.p === p && sent.v === v)) return;
  sent = { p, v };
  channel.postMessage({ page: { ...p, items: p.items.filter((t) => !t.hidden) }, view: { ...V.view }, names: S.media(p).map((n) => [n, S.names.get(n)]) });
}
async function watch(channel, me) {
  await S.start(me.user, me.license);
  document.body.classList.add("focus", "class", "ready");
  board.privacy = true;
  V.start();
  document.title = "Klassenansicht";
  channel.onmessage = ({ data }) => {
    if (!data.page) return;
    for (const [n, hash] of data.names) S.names.set(n, hash);
    const id = S.low(data.page.id);
    S.entries.set(id, { id, kind: "page", body: { v: 1, page: data.page } });
    state.page = id;
    // The same part of the sheet, as large as it fits.
    const k = V.view.w / data.view.w;
    Object.assign(V.view, { z: data.view.z * k, x: data.view.x * k, y: data.view.y * k });
    V.redraw();
  };
  channel.postMessage({ hello: true });
}

// MARK: Keys

const typing = (e) => e.target.closest?.("input,textarea,select,[contenteditable=true],dialog");
const plain = { v: "Auswahl", a: "Lasso", h: "Hand", b: "Stift", m: "Textmarker", e: "Radierer", t: "Text", l: "Laser", 6: "Sechseck" };
addEventListener("keydown", (e) => {
  if (left || typing(e) || document.querySelector("dialog")) return;
  const cmd = e.metaKey || e.ctrlKey, k = e.key.toLowerCase(), run = (f) => (e.preventDefault(), closePop(), guard(f)());
  if (board.privacy || board.focus) {
    if (e.key === "Escape") return run(() => (board.privacy ? U.privacy(false) : U.focus()));
    if (board.privacy) {
      if (["ArrowRight", "PageDown"].includes(e.key)) run(() => U.neighbor(1));
      if (["ArrowLeft", "PageUp"].includes(e.key)) run(() => U.neighbor(-1));
      return;
    }
  }
  if (cmd) {
    if (k === "z") return run(() => T.undo(e.shiftKey));
    if (k === "y") return run(() => T.undo(true));
    if (k === "k") return run(e.shiftKey ? P.openSearch : I.insertLink);
    if (k === "o" && e.shiftKey) return run(U.showBooks);
    if (k === "f" && e.shiftKey) return run(U.focus);
    if (k === "p") return run(() => P.print());
    if (k === "s") return run(() => S.sync());
    if (!T.current()) return;
    if (e.altKey && ["ArrowLeft", "ArrowRight"].includes(e.key)) return run(() => U.neighbor(e.key === "ArrowLeft" ? -1 : 1));
    if (k === "d") return run(() => T.duplicate());
    if (k === "g") return run(e.shiftKey ? T.ungroup : T.group);
    if (k === "a") return run(() => T.set({ tool: "Auswahl" }) ?? T.select(T.current().items.filter((t) => T.free(T.current(), t)).map((t) => t.id)));
    if (k === "0") return run(() => V.fit());
    if (k === "2" && T.selection.size) return run(I.zoomSelection);
    if (k === "+" || k === "=") return run(() => V.zoomTo(V.view.z * 1.25));
    if (k === "-") return run(() => V.zoomTo(V.view.z / 1.25));
    return;
  }
  if (e.altKey || !T.current() || e.target.closest?.(".pop,.side,.rail")) return;
  if (e.key === " " && !e.target.closest?.("button")) return e.preventDefault(), V.holdSpace(true);
  if (k === "b" && e.shiftKey) return run(U.toggleStudio);
  if (Object.hasOwn(plain, k) && !e.repeat) return run(() => T.tool(plain[k]));
  if (e.key === "Escape") return run(() => (T.selection.size ? T.select([]) : T.tool("Auswahl")));
  if (!T.selection.size) return;
  if (e.key === "Delete" || e.key === "Backspace") return run(T.removeSelected);
  const d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key], n = e.shiftKey ? 10 : 1;
  if (d) return run(() => T.nudge(d[0] * n, d[1] * n));
  if (e.key === "Enter" && T.selection.size === 1) run(() => I.open(T.selected()[0]));
});
addEventListener("keyup", (e) => e.key === " " && state.page && !left && $(".stage") && V.holdSpace(false));

for (const kind of ["copy", "cut"])
  document.addEventListener(kind, (e) => {
    if (typing(e) || !T.selection.size) return;
    e.preventDefault();
    e.clipboardData.setData("text/plain", T.copy(kind === "cut" && !T.locked()));
  });
document.addEventListener("paste", guard(async (e) => {
  if (typing(e) || !T.current()) return;
  e.preventDefault();
  const files = [...e.clipboardData.files], text = e.clipboardData.getData("text/plain");
  if (files.length) return I.insertFiles(files);
  // Own objects, as long as nothing else was copied since.
  if ((!text || text === T.clipText()) && T.pasteItems()) return;
  if (/^https?:\/\/\S+$/.test(text.trim())) return T.add([g.make("Link", [V.spot(), [330, 56]], { value: text.trim(), label: text.trim().replace(/^https?:\/\//, "") })]);
  const [x, y] = V.spot();
  if (text.trim()) T.add([sized(g.make("Text", [[x - 150, y], [420, 30]], { value: text.replace(/\r\n?/g, "\n"), textWidth: 420, ink: { width: board.text.size, color: board.text.color } }))]);
}));
addEventListener("dragover", (e) => e.dataTransfer?.types.includes("Files") && e.preventDefault());
addEventListener("drop", guard(async (e) => {
  if (!e.dataTransfer?.files.length) return;
  e.preventDefault();
  if (T.current()) await I.insertFiles([...e.dataTransfer.files], e.target.closest?.(".stage") ? V.toPage(e.clientX, e.clientY) : undefined);
}));
begin().catch(fail);
