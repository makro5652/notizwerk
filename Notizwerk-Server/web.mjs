// Private notebooks in the browser: after signing in, or with the password of one notebook.
// Guests only get finished pictures (PDF) of pages. The raw content is for the owner, who may write on it.
import { randomBytes } from "node:crypto";
import { bad, limiter, now, requireValue, str, visitor } from "./checks.mjs";

const isID = (x) => typeof x === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x);
const isLink = (x) => typeof x === "string" && /^[0-9a-f]{32}$/.test(x);
const stay = 43200;

export function web({ db, get, all, run, atomic, hash, valid, guarded, digest, cookie, token, download, license }) {
  db.exec(`
 CREATE TABLE IF NOT EXISTS sync_web(owner TEXT NOT NULL,book TEXT NOT NULL,link TEXT UNIQUE,pass TEXT,
  PRIMARY KEY(owner,book),FOREIGN KEY(owner,book) REFERENCES sync_books(owner,id) ON DELETE CASCADE);
 CREATE TABLE IF NOT EXISTS sync_guests(key TEXT PRIMARY KEY,link TEXT NOT NULL,expires INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS sync_shown(owner TEXT NOT NULL,book TEXT NOT NULL,id TEXT NOT NULL,rev INTEGER NOT NULL,
  sheets TEXT NOT NULL,body TEXT,PRIMARY KEY(owner,book,id),
  FOREIGN KEY(owner,book) REFERENCES sync_books(owner,id) ON DELETE CASCADE);`);
  const parse = (body) => {
    try {
      return JSON.parse(body) ?? {};
    } catch {
      return {};
    }
  };
  // A notebook in the archive is not shown.
  const shown = (owner, book) =>
    get(
      `select b.title from sync_web w join sync_books b on b.owner=w.owner and b.id=w.book
       join sync_entries r on r.owner=b.owner and r.book=b.id and r.id=b.id and r.body is not null
       where w.owner=? and w.book=?`,
      owner,
      book,
    ) ?? bad("Dieses Heft wird nicht im Browser gezeigt.", 404);
  function read(owner, book) {
    const { title } = shown(owner, book);
    const entries = (kind) =>
      all("select id,body from sync_entries where owner=? and book=? and kind=? and body is not null", owner, book, kind);
    return {
      book,
      title,
      nodes: entries("node").map((e) => {
        const n = parse(e.body).node ?? {};
        return { id: e.id, parent: String(n.parent ?? "").toLowerCase(), kind: String(n.kind ?? ""), title: String(n.title ?? "") };
      }),
      order: entries("order").flatMap((e) => parse(e.body).order ?? []).map((id) => String(id).toLowerCase()),
      pages: all(
        `select v.id,v.title,v.node,v.text from sync_views v join sync_entries e on e.owner=v.owner and e.book=v.book and e.id=v.id
         where v.owner=? and v.book=? and e.body is not null`,
        owner,
        book,
      ),
    };
  }
  const known = (me, book) =>
    requireValue(
      isID(book) && get("select 1 from sync_web where owner=? and book=?", me.id, book),
      "Dieses Heft wird nicht im Browser gezeigt.",
      404,
    );
  // Ends as soon as the owner may not share any more.
  const shared = (link) => {
    const w =
      isLink(link) &&
      get(
        `select w.*,u.id,u.org from sync_web w join accounts u on u.id=w.owner
         where w.link=? and w.pass is not null and u.disabled=0 and (u.role in('teacher','admin') or u.org is null)`,
        link,
      );
    return w && license.has(w, "share") ? w : null;
  };
  function guest(link, req) {
    const w = shared(link);
    requireValue(
      w && get("select 1 from sync_guests where key=? and link=? and expires>?", token(req, "nwg" + link), link, now()),
      "Bitte das Passwort eingeben.",
      401,
    );
    return w;
  }

  const ops = (me) => ({
    webState: () => ({
      books: all(
        `select w.book as id,b.title,w.link from sync_web w join sync_books b on b.owner=w.owner and b.id=w.book
         join sync_entries r on r.owner=b.owner and r.book=b.id and r.id=b.id and r.body is not null
         where w.owner=? order by b.title`,
        me.id,
      ),
    }),
    webOn(a) {
      requireValue(
        isID(a.book) && get("select 1 from sync_books where owner=? and id=?", me.id, a.book),
        "Dieses Heft wird nicht abgeglichen.",
        404,
      );
      if (a.on) run("insert or ignore into sync_web(owner,book) values(?,?)", me.id, a.book);
      else
        atomic(() => {
          run("delete from sync_web where owner=? and book=?", me.id, a.book);
          run("delete from sync_views where owner=? and book=?", me.id, a.book);
          run("delete from sync_shown where owner=? and book=?", me.id, a.book);
        });
      return {};
    },
    webViews(a) {
      known(me, a.book);
      return { views: all("select id,source from sync_views where owner=? and book=?", me.id, a.book) };
    },
    putViews(a) {
      known(me, a.book);
      requireValue(Array.isArray(a.pages) && a.pages.length <= 200, "Seiten fehlen.", 400);
      atomic(() => {
        for (const p of a.pages) {
          requireValue(
            isID(p.id) && isID(p.node) && typeof p.title === "string" && typeof p.text === "string" &&
              p.title.length <= 1000 && p.text.length <= 200000,
            "Ungültige Seite.",
            400,
          );
          requireValue(
            get("select 1 from sync_blobs where owner=? and hash=?", me.id, str(p.hash)),
            "Die Ansicht der Seite fehlt noch auf dem Server.",
            409,
          );
          // Which state the picture shows, and where its objects are. Older apps do not tell.
          run("delete from sync_shown where owner=? and book=? and id=? and ? is null", me.id, a.book, p.id, p.rev ?? null);
          if (p.rev !== undefined) {
            requireValue(
              Number.isSafeInteger(p.rev) && typeof p.sheets === "string" && p.sheets.length <= 4e6 &&
                Array.isArray(JSON.parse(p.sheets)),
              "Ungültige Seite.",
              400,
            );
            // Changed since then: the picture would not fit. The app sends the next one.
            if (get("select seq from sync_entries where owner=? and book=? and id=?", me.id, a.book, p.id)?.seq !== p.rev) continue;
            run("insert or replace into sync_shown values(?,?,?,?,?,null)", me.id, a.book, p.id, p.rev, p.sheets);
          }
          run(
            "insert or replace into sync_views values(?,?,?,?,?,?,?,?)",
            me.id, a.book, p.id, str(p.source, 100), p.title, p.node, p.text, p.hash,
          );
        }
      });
      return {};
    },
    // Without a password sharing ends. A new password ends all visits so far.
    async share(a) {
      requireValue(me.role !== "student" || !me.org, "Nur Lehrkräfte können Hefte freigeben.");
      known(me, a.book);
      if (a.password !== null) license.need(me, "share");
      const pass = a.password === null ? null : await guarded(() => hash(a.password, undefined, 8));
      return atomic(() => {
        known(me, a.book);
        const old = get("select link from sync_web where owner=? and book=?", me.id, a.book).link;
        const link = pass ? (old ?? randomBytes(16).toString("hex")) : null;
        run("update sync_web set link=?,pass=? where owner=? and book=?", link, pass, me.id, a.book);
        run("delete from sync_guests where link=? or expires<=?", old, now());
        return { link };
      });
    },
    webBook(a) {
      known(me, a.book);
      const book = read(me.id, a.book);
      const there = new Set(book.pages.map((p) => p.id));
      for (const e of all("select id,body from sync_entries where owner=? and book=? and kind='page' and body is not null", me.id, a.book)) {
        if (there.has(e.id)) continue;
        const p = parse(e.body).page ?? {};
        book.pages.push({ id: e.id, title: String(p.name ?? ""), node: String(p.node ?? "").toLowerCase(), text: "" });
      }
      const order = get("select id,seq,body from sync_entries where owner=? and book=? and kind='order' and body is not null", me.id, a.book);
      return {
        ...book,
        born: get("select born from sync_books where owner=? and id=?", me.id, a.book).born,
        sorting: order && parse(order.body).v === 1 ? { id: order.id, rev: order.seq } : null,
      };
    },
    // One page to write on: its content, and what its picture shows if that is older.
    webPage(a) {
      known(me, a.book);
      license.need(me, "webapp");
      shown(me.id, a.book);
      const e = get(
        "select seq,body,files from sync_entries where owner=? and book=? and id=? and kind='page' and body is not null",
        me.id, a.book, str(a.id),
      ) ?? bad("Diese Seite ist nicht mehr im Heft.", 410);
      const s = get("select rev,sheets,body from sync_shown where owner=? and book=? and id=?", me.id, a.book, a.id);
      return {
        rev: e.seq, body: e.body, files: JSON.parse(e.files),
        picture: !!get("select 1 from sync_views where owner=? and book=? and id=?", me.id, a.book, a.id),
        shown: s && (s.rev === e.seq || s.body) ? { sheets: s.sheets, body: s.rev === e.seq ? e.body : s.body } : null,
      };
    },
  });

  // Successful visits do not count, so a whole class can come in behind one address.
  const count = limiter();
  let dummy;
  const open = {
    async guestLogin(a, req, res) {
      requireValue(isLink(a.link), "Adresse oder Passwort stimmt nicht.", 401);
      const back = [count(a.link + visitor(req), 40), count(a.link, 400)];
      const w = shared(a.link);
      dummy ??= await hash(randomBytes(24).toString("hex"));
      const ok = await guarded(() => valid(a.password, w ? w.pass : dummy, 8));
      requireValue(ok && w && shared(a.link)?.pass === w.pass, "Adresse oder Passwort stimmt nicht.", 401);
      for (const f of back) f();
      const key = randomBytes(32).toString("hex");
      run("delete from sync_guests where expires<=?", now());
      run("insert into sync_guests values(?,?,?)", digest(key), a.link, now() + stay);
      res.setHeader("Set-Cookie", cookie("nwg" + a.link, key, stay));
      return read(w.owner, w.book);
    },
    guestBook(a, req) {
      const w = guest(a.link, req);
      return read(w.owner, w.book);
    },
  };
  async function file(url, req, res, signedIn) {
    const q = (name) => url.searchParams.get(name);
    let owner, book;
    if (q("link")) ({ owner, book } = guest(q("link"), req));
    else {
      const { me } = signedIn(req);
      requireValue(!me.reset, "Zuerst Startpasswort ändern.");
      [owner, book] = [me.id, q("book")];
    }
    shown(owner, book ?? "");
    const v = get(
      `select v.file from sync_views v join sync_entries e on e.owner=v.owner and e.book=v.book and e.id=v.id
       where v.owner=? and v.book=? and v.id=? and e.body is not null`,
      owner,
      book,
      q("page") ?? "",
    );
    requireValue(v, "Seite nicht gefunden.", 404);
    return download(owner, v.file, res, "application/pdf");
  }
  return { ops, open, file };
}
