// Plans and licenses. A license belongs to an organisation or to a private person.
import { now } from "./checks.mjs";

export const features = ["sync", "webapp", "share", "courses", "codes"];
const MB = 1024 * 1024;
const names = {
  sync: "Der Abgleich ist", webapp: "Schreiben im Browser ist", share: "Die Freigabe mit Passwort ist",
  courses: "Kursnotizbücher sind", codes: "Seiten mit Code sind",
};
const refuse = (feature, message) => {
  throw Object.assign(new Error(message), { status: 402, code: "license", feature });
};

// books and storage: null is without limit; storage then follows SYNC_QUOTA_MB. price: cents, null is "on request".
const schema = `
 CREATE TABLE IF NOT EXISTS plans(id TEXT PRIMARY KEY,title TEXT NOT NULL,audience TEXT NOT NULL CHECK(audience IN('private','org')),
  price INTEGER,interval TEXT NOT NULL CHECK(interval IN('month','year')),books INTEGER,storage INTEGER,
  features TEXT NOT NULL,text TEXT NOT NULL,public INTEGER NOT NULL,pos INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS licenses(holder TEXT PRIMARY KEY,plan TEXT NOT NULL REFERENCES plans(id),
  state TEXT NOT NULL CHECK(state IN('active','trial','past_due','ended')),until INTEGER NOT NULL DEFAULT 0,seats INTEGER,
  custom TEXT NOT NULL DEFAULT '{}',note TEXT NOT NULL DEFAULT '',customer TEXT,subscription TEXT);`;

export function licenses({ db, get, run, quota = 5120 }) {
  db.exec(schema);
  for (const p of [
    ["bestand", "Bestand", "org", null, "year", null, null, features, "", 0, 0],
    ["frei", "Frei", "private", 0, "month", 3, 500 * MB, ["sync", "webapp"], "Zum Ausprobieren und für wenige Hefte.", 1, 1],
    ["privat", "Privat", "private", null, "month", null, 20480 * MB, ["sync", "webapp", "share"], "Für alle eigenen Hefte.", 1, 2],
    ["schule", "Schule", "org", null, "year", null, 5120 * MB, features, "Je Konto. Mit Kursnotizbüchern und Nutzerverwaltung.", 1, 3],
  ])
    run("insert or ignore into plans values(?,?,?,?,?,?,?,?,?,?,?)", ...p.map((x) => (Array.isArray(x) ? JSON.stringify(x) : x)));

  const holder = (u) => u.org ?? u.id;
  const stored = (u) => get("select * from licenses where holder=?", holder(u));
  // What applies right now. After the end the free plan does, and nothing is deleted.
  function terms(u) {
    const l = stored(u);
    // A payment that arrives a little late interrupts nobody.
    const over = !l || l.state === "ended" || (l.until > 0 && l.until + (l.subscription ? 3 * 86400 : 0) <= now());
    const p = get("select * from plans where id=?", over ? "frei" : l.plan);
    const own = over ? {} : JSON.parse(l.custom);
    return {
      plan: p.id, title: p.title, state: !l ? "active" : over ? "ended" : l.state, until: l?.until ?? 0,
      books: own.books === undefined ? p.books : own.books,
      storage: own.storage ?? p.storage ?? quota * MB,
      features: own.features ?? JSON.parse(p.features),
      ...(u.org && { seats: over ? 0 : l.seats }),
    };
  }
  // Text and media of one account in bytes.
  const text = (owner) => get("select coalesce(sum(octet_length(body)),0) as n from sync_entries where owner=?", owner).n;
  const media = (owner) => get("select coalesce(sum(size),0) as n from sync_blobs where owner=?", owner).n;
  // Notebooks in the archive do not count.
  // shortcut: restoring archived ones can exceed the limit, check in push once somebody uses it to get around a plan
  const books = (owner) =>
    get(
      `select count(*) as n from sync_books b where b.owner=? and not exists(select 1 from sync_entries e
       where e.owner=b.owner and e.book=b.id and e.id=b.id and e.body is null)`,
      owner,
    ).n;
  const seats = (org) => get("select count(*) as n from people p join users u on u.id=p.user where p.org=? and u.disabled=0", org).n;
  const entitled = (u) => ({
    ...terms(u), booksUsed: books(u.id), used: text(u.id) + media(u.id), ...(u.org && { seatsUsed: seats(u.org) }),
  });
  const has = (u, feature) => terms(u).features.includes(feature);
  function need(u, feature) {
    if (!has(u, feature)) refuse(feature, `${names[feature]} im Tarif „${terms(u).title}“ nicht enthalten.`);
  }
  function needBook(u) {
    need(u, "sync");
    const t = terms(u);
    if (t.books !== null && books(u.id) >= t.books)
      refuse("books", `Der Tarif „${t.title}“ umfasst ${t.books} Notizbücher auf dem Server. Vorhandene Hefte werden weiter abgeglichen.`);
  }
  function needSeats(u, count = 1) {
    const t = terms(u);
    if (t.seats !== null && seats(u.org) + count > t.seats)
      refuse("seats", t.state === "ended" ? "Die Lizenz ist abgelaufen. Neue Konten sind nicht möglich." : `Die Lizenz umfasst ${t.seats} Konten. Die freien Plätze reichen nicht.`);
  }
  const full = () => refuse("storage", "Dein Speicherplatz auf dem Server ist voll.");
  const grant = (holder, plan, { state = "active", until = 0, seats = null } = {}) =>
    run("insert or replace into licenses(holder,plan,state,until,seats) values(?,?,?,?,?)", holder, plan, state, until, seats);
  return { holder, stored, terms, text, media, seats, entitled, has, need, needBook, needSeats, full, grant };
}
