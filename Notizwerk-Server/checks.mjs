// Input checks shared by accounts and notebooks.
export const now = () => Math.floor(Date.now() / 1000);
export const bad = (message, status = 400) => {
  throw Object.assign(new Error(message), { status });
};
export const requireValue = (condition, message = "Kein Zugriff", status = 403) => {
  if (!condition) bad(message, status);
};
export function str(x, max = 150, blank = false) {
  requireValue(
    typeof x === "string" && x.length <= max && (blank || x.trim()),
    "Eingabe fehlt oder ist zu lang.",
    400,
  );
  return blank ? x : x.trim();
}
export function pageList(pages) {
  requireValue(
    Array.isArray(pages) && pages.length > 0 && pages.length <= 40,
    "Bitte 1 bis 40 Blätter wählen.",
    400,
  );
  return pages.map((p) => {
    const image = str(p.image ?? "", 6500000, true);
    requireValue(
      !image || /^data:image\/(jpeg|png);base64,[A-Za-z0-9+/]+=*$/.test(image),
      "Ungültiges Bild.",
      400,
    );
    return {
      image,
      title: str(p.title, 180),
      body: str(p.body ?? "", 20000, true),
      landscape: p.landscape === true,
    };
  });
}
export function workList(list, count) {
  requireValue(
    Array.isArray(list) &&
      list.length === count &&
      JSON.stringify(list).length < 32000000,
    "Die Abgabe ist zu groß oder unvollständig.",
    400,
  );
  const num = (x, limit = 1) => {
    requireValue(
      Number.isFinite(x) && x >= 0 && x <= limit,
      "Ungültige Koordinate",
      400,
    );
    return x;
  };
  const color = (c) => {
    requireValue(
      typeof c === "string" && /^#[a-fA-F0-9]{6}$/.test(c),
      "Ungültige Farbe",
      400,
    );
    return c;
  };
  return list.map((p) => ({
    snapshot: pageList([{ title: "Bild", image: p.snapshot ?? "" }])[0].image,
    answer: str(p.answer ?? "", 50000, true),
    strokes: (p.strokes ?? []).map((s) => ({
      color: color(s.color),
      width: num(s.width, 60),
      points: s.points.map((a) => [num(a[0]), num(a[1])]),
    })),
    texts: (p.texts ?? []).map((t) => ({
      x: num(t.x),
      y: num(t.y),
      text: str(t.text, 3000),
      color: color(t.color),
      size: num(t.size, 100),
    })),
  }));
}
// Where a visitor without an account comes from. The proxy adds the last entry.
export const visitor = (req) =>
  req.headers["x-forwarded-for"]?.split(",").pop().trim() || req.socket.remoteAddress;
// Attempts within five minutes. Returns how to take one back.
export function limiter() {
  const tries = new Map();
  return (key, most) => {
    const stamp = now();
    if (tries.size > 5000) for (const [k, v] of tries) if (v.end <= stamp) tries.delete(k);
    let v = tries.get(key);
    if (!(v?.end > stamp)) tries.set(key, (v = { end: stamp + 300, count: 0 }));
    if (v.count >= most || tries.size > 10000) bad("Zu viele Versuche. Später erneut versuchen.", 429);
    v.count++;
    return () => v.count--;
  };
}
