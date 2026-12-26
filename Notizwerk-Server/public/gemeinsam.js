// Shared by the pages for the own account and for the operator.
export const $ = (s) => document.querySelector(s);
export const esc = (x) =>
  String(x ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const root = document.documentElement.dataset;
root.design = "modern";
root.theme = "light";
try {
  const kind = localStorage.getItem("nwDesign");
  if (["classic", "revu"].includes(kind)) root.design = kind;
  root.theme = kind === "revu" ? "dark" : localStorage.getItem("nwTheme") || "light";
} catch {}
export const msg = (t) => ($("#notice").textContent = t || "");
export async function api(op, data = {}) {
  const r = await fetch("/api", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Notizwerk": "1" },
    body: JSON.stringify({ op, api: 2, ...data }),
  });
  const v = await r.json();
  if (!r.ok) throw Object.assign(Error(v.error), { status: r.status });
  return v;
}
let busy = false;
export async function run(fn) {
  if (busy) return;
  busy = true;
  document.body.setAttribute("aria-busy", "true");
  msg();
  try {
    await fn();
  } catch (e) {
    if (e.status === 401 && $("nav").innerHTML) location.href = "/";
    msg(e.message);
  } finally {
    busy = false;
    document.body.removeAttribute("aria-busy");
  }
}
export const field = (name, label, props = "", hint = "") =>
  `<label>${label}<input name="${name}" ${props}>${hint && `<small>${hint}</small>`}</label>`;
export const newPassword = (name = "password", label = "Neues Passwort") =>
  field(name, label, 'type="password" required minlength="12" maxlength="256" autocomplete="new-password"', "Mindestens 12 Zeichen.");
export const ownPassword = (name = "password", label = "Dein Passwort") =>
  field(name, label, 'type="password" required maxlength="256" autocomplete="current-password"');
export const check = (name, label, on = false, value = "1") =>
  `<label class="check"><input type="checkbox" name="${name}" value="${esc(value)}" ${on ? "checked" : ""}>${label}</label>`;
export const select = (name, label, options, value) =>
  `<label>${label}<select name="${name}">${options.map(([v, t]) => `<option value="${esc(v)}" ${String(v) === String(value) ? "selected" : ""}>${esc(t)}</option>`).join("")}</select></label>`;
export const size = (n) =>
  n >= 1024 ** 3 ? (n / 1024 ** 3).toLocaleString("de-DE", { maximumFractionDigits: 1 }) + " GB" : Math.round(n / 1024 ** 2).toLocaleString("de-DE") + " MB";
export const day = (s) => new Date(s * 1000).toLocaleDateString("de-DE");
export const euro = (cents) => (cents / 100).toLocaleString("de-DE", { style: "currency", currency: "EUR" });
export const featureNames = {
  sync: "Abgleich zwischen Geräten", webapp: "Im Browser schreiben", share: "Hefte mit Passwort freigeben",
  courses: "Kursnotizbücher", codes: "Seiten mit Code zeigen",
};
export const stateNames = { active: "aktiv", trial: "Testzeitraum", past_due: "Zahlung offen", ended: "abgelaufen" };
export const priceOf = (p) =>
  p.price === null ? "auf Anfrage" : !p.price ? "kostenlos" : `${euro(p.price)} ${p.audience === "org" ? "je Konto " : ""}im ${p.interval === "year" ? "Jahr" : "Monat"}`;
export const planLine = (p) => `${p.books === null ? "unbegrenzt viele" : p.books} Notizbücher · ${p.storage === null ? "Speicher nach Vereinbarung" : size(p.storage) + " Speicher"}`;
export function navigate(user) {
  $("nav").innerHTML =
    `<span class="profile">${esc(user.name)}</span><a class="button" href="/">Übersicht</a><a class="button" href="/konto">Konto</a>` +
    (user.operator ? '<a class="button" href="/verwaltung">Verwaltung</a>' : "");
}
// Sends every form with data-form to its handler, and every button with data-do.
export function actions(forms, buttons) {
  document.onsubmit = (e) => {
    const f = e.target.dataset.form;
    if (!f) return;
    e.preventDefault();
    run(() => forms[f](new FormData(e.target), e.target));
  };
  document.onclick = (e) => {
    const b = e.target.closest("[data-do]");
    if (b) run(() => buttons[b.dataset.do](b.dataset.id, b));
  };
}
