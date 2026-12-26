// Private notebooks: one numbered list of entries per notebook, media by content.
// The server never interprets a page. It only checks size, identity and ownership.
import { createHash, randomBytes, randomUUID } from "node:crypto";
import {
  createReadStream, createWriteStream, existsSync, mkdirSync, readdirSync, renameSync, rmSync, statSync,
} from "node:fs";
import { resolve } from "node:path";
import { pipeline } from "node:stream/promises";
import { bad, now, requireValue, str } from "./checks.mjs";

const isID = (x) => typeof x === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x);
const isHash = (x) => typeof x === "string" && /^[0-9a-f]{64}$/.test(x);
const count = (x) => Number.isSafeInteger(x) && x >= 0;
const digest = (x) => createHash("sha256").update(x).digest("hex");
const kinds = ["node", "page", "card", "order"];
const MB = 1024 * 1024;

// Only adds tables, so that an older server still starts with the same database.
const schema = `
 CREATE TABLE IF NOT EXISTS tokens(id TEXT PRIMARY KEY,key TEXT UNIQUE NOT NULL,user TEXT NOT NULL REFERENCES users(id),
  name TEXT NOT NULL,created INTEGER NOT NULL,used INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS sync_seq(owner TEXT PRIMARY KEY REFERENCES users(id),seq INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS sync_books(owner TEXT NOT NULL REFERENCES users(id),id TEXT NOT NULL,title TEXT NOT NULL,
  born INTEGER NOT NULL,updated INTEGER NOT NULL,PRIMARY KEY(owner,id));
 CREATE TABLE IF NOT EXISTS sync_entries(owner TEXT NOT NULL,book TEXT NOT NULL,id TEXT NOT NULL,
  kind TEXT NOT NULL,seq INTEGER NOT NULL,body TEXT,files TEXT NOT NULL DEFAULT '[]',PRIMARY KEY(owner,book,id),
  FOREIGN KEY(owner,book) REFERENCES sync_books(owner,id) ON DELETE CASCADE);
 CREATE INDEX IF NOT EXISTS sync_entries_seq ON sync_entries(owner,book,seq);
 CREATE TABLE IF NOT EXISTS sync_blobs(owner TEXT NOT NULL REFERENCES users(id),hash TEXT NOT NULL,size INTEGER NOT NULL,
  added INTEGER NOT NULL,PRIMARY KEY(owner,hash));
 CREATE TABLE IF NOT EXISTS sync_views(owner TEXT NOT NULL,book TEXT NOT NULL,id TEXT NOT NULL,source TEXT NOT NULL,
  title TEXT NOT NULL,node TEXT NOT NULL,text TEXT NOT NULL,file TEXT NOT NULL,PRIMARY KEY(owner,book,id),
  FOREIGN KEY(owner,book) REFERENCES sync_books(owner,id) ON DELETE CASCADE);`;

export function books({ db, get, all, run, atomic, directory, license, largest = 1024, chunk = 8 }) {
  db.exec(schema);
  const root = resolve(directory, "medien");
  const place = (owner, hash) => resolve(root, owner, hash);
  const part = (owner, hash) => place(owner, hash) + ".teil";
  const busy = new Set();
  const used = (owner) => license.text(owner) + license.media(owner);
  // Size of the files that are still on their way. What was given up a week ago goes.
  function arriving(owner) {
    const folder = resolve(root, owner);
    let size = 0;
    if (existsSync(folder))
      for (const name of readdirSync(folder)) {
        if (!name.endsWith(".teil")) continue;
        const s = statSync(resolve(folder, name));
        if (s.mtimeMs < Date.now() - 7 * 864e5) rmSync(resolve(folder, name), { force: true });
        else size += s.size;
      }
    return size;
  }
  function next(owner) {
    run("insert into sync_seq values(?,1) on conflict(owner) do update set seq=seq+1", owner);
    return get("select seq from sync_seq where owner=?", owner).seq;
  }
  const book = (owner, id) =>
    get("select * from sync_books where owner=? and id=?", owner, id) ??
    bad("Dieses Heft wird nicht mehr abgeglichen.", 410);

  // Media nobody refers to any more. New files get a day, their page may still be on its way.
  function sweep(owner) {
    const keep = new Set(
      all("select files from sync_entries where owner=? and files!='[]'", owner).flatMap((e) =>
        JSON.parse(e.files).map((f) => f.hash),
      ),
    );
    run(
      `delete from sync_views where owner=? and not exists(select 1 from sync_entries e
       where e.owner=sync_views.owner and e.book=sync_views.book and e.id=sync_views.id and e.body is not null)`,
      owner,
    );
    run(
      `delete from sync_shown where owner=? and not exists(select 1 from sync_views v
       where v.owner=sync_shown.owner and v.book=sync_shown.book and v.id=sync_shown.id)`,
      owner,
    );
    for (const v of all("select file from sync_views where owner=?", owner)) keep.add(v.file);
    for (const b of all("select hash from sync_blobs where owner=? and added<?", owner, now() - 86400))
      if (!keep.has(b.hash)) {
        run("delete from sync_blobs where owner=? and hash=?", owner, b.hash);
        rmSync(place(owner, b.hash), { force: true });
      }
    arriving(owner);
  }

  // Signing in without a password, one key per device.
  const tokens = {
    use(token) {
      if (!isHash(token)) return null;
      const row = get(
        "select u.*,t.id as token from tokens t join accounts u on u.id=t.user where t.key=? and u.disabled=0 and u.reset=0",
        digest(token),
      );
      if (row) run("update tokens set used=? where id=?", now(), row.token);
      return row ?? null;
    },
  };

  const ops = (me) => ({
    linkDevice(a) {
      const token = randomBytes(32).toString("hex");
      const id = randomUUID();
      run("insert into tokens values(?,?,?,?,?,?)", id, digest(token), me.id, str(a.name, 80), now(), now());
      return { token, id };
    },
    devices: () => ({
      devices: all("select id,name,created,used from tokens where user=? order by used desc", me.id),
    }),
    unlinkDevice(a) {
      run("delete from tokens where user=? and id=?", me.id, str(a.id));
      return {};
    },
    // Notebooks whose top entry was deleted stay on the server until the archive forgets them.
    books: () => ({
      books: all(
        `select b.id,b.title,b.born,b.updated,
         (select count(*) from sync_entries e where e.owner=b.owner and e.book=b.id and e.kind='page' and e.body is not null) as pages
         from sync_books b join sync_entries r on r.owner=b.owner and r.book=b.id and r.id=b.id and r.body is not null
         where b.owner=? order by b.title`,
        me.id,
      ),
      used: used(me.id),
      quota: license.terms(me).storage,
    }),
    bookOn(a) {
      requireValue(isID(a.book), "Heft fehlt.", 400);
      const title = str(a.title, 300);
      return atomic(() => {
        const old = get("select born from sync_books where owner=? and id=?", me.id, a.book);
        if (old) return { born: old.born };
        license.needBook(me);
        const born = next(me.id);
        run("insert into sync_books values(?,?,?,?,?)", me.id, a.book, title, born, now());
        return { born };
      });
    },
    bookOff(a) {
      run("delete from sync_books where owner=? and id=?", me.id, str(a.book));
      sweep(me.id);
      return {};
    },
    pull(a) {
      requireValue(Array.isArray(a.books) && a.books.length <= 500, "Hefte fehlen.", 400);
      let room = 12 * MB;
      let more = false;
      const list = [];
      for (const q of a.books) {
        requireValue(isID(q.id) && count(q.since) && count(q.born), "Ungültiger Stand.", 400);
        const b = get("select * from sync_books where owner=? and id=?", me.id, q.id);
        if (!b || b.born !== q.born) {
          list.push({ id: q.id, gone: true });
          continue;
        }
        const entries = [];
        let since = q.since;
        if (room > 0)
          for (const e of db
            .prepare("select id,kind,seq,body,files from sync_entries where owner=? and book=? and seq>? order by seq")
            .iterate(me.id, q.id, q.since)) {
            if (room <= 0) {
              more = true;
              break;
            }
            room -= (e.body?.length ?? 0) + 200;
            since = e.seq;
            entries.push({ id: e.id, kind: e.kind, rev: e.seq, body: e.body, files: JSON.parse(e.files) });
          }
        else more ||= !!get("select 1 from sync_entries where owner=? and book=? and seq>? limit 1", me.id, q.id, q.since);
        if (entries.length || !room) list.push({ id: q.id, since, entries });
      }
      return { books: list, more };
    },
    push(a) {
      requireValue(isID(a.book) && Array.isArray(a.entries) && a.entries.length <= 2000, "Heft fehlt.", 400);
      return atomic(() => {
        const b = book(me.id, a.book);
        requireValue(b.born === a.born, "Dieses Heft wird nicht mehr abgeglichen.", 410);
        // Full of media, a notebook can still be written on. Only text beyond the limit is refused.
        let size = license.text(me.id);
        const room = license.terms(me).storage;
        const before = get(
          "select coalesce(max(seq),0) as n from sync_entries where owner=? and book=?", me.id, a.book,
        ).n;
        const results = a.entries.map((e) => {
          requireValue(
            isID(e.id) && kinds.includes(e.kind) && count(e.base) && (e.body === null || typeof e.body === "string"),
            "Ungültiger Eintrag.",
            400,
          );
          const files = (e.body === null ? [] : (e.files ?? [])).map((f) => {
            requireValue(isHash(f.hash) && /^[A-Za-z0-9][A-Za-z0-9._-]{0,120}$/.test(f.name), "Ungültige Datei.", 400);
            requireValue(
              get("select 1 from sync_blobs where owner=? and hash=?", me.id, f.hash),
              "Eine Datei der Seite fehlt noch auf dem Server.",
              409,
            );
            return { name: f.name, hash: f.hash };
          });
          const old = get("select seq,body from sync_entries where owner=? and book=? and id=?", me.id, a.book, e.id);
          if ((old?.seq ?? 0) !== e.base) return { id: e.id, conflict: true };
          const grown = Buffer.byteLength(e.body ?? "") - Buffer.byteLength(old?.body ?? "");
          size += grown;
          if (size > room && grown > 0) license.full();
          const seq = next(me.id);
          // Remembers what the picture of the page still shows.
          run(
            "update sync_shown set body=? where owner=? and book=? and id=? and rev=? and body is null",
            old?.body ?? null, me.id, a.book, e.id, old?.seq ?? 0,
          );
          run(
            "insert or replace into sync_entries values(?,?,?,?,?,?,?)",
            me.id, a.book, e.id, e.kind, seq, e.body, JSON.stringify(files),
          );
          return { id: e.id, rev: seq };
        });
        run(
          "update sync_books set updated=?,title=? where owner=? and id=?",
          now(), str(a.title ?? b.title, 300), me.id, a.book,
        );
        return { before, results };
      });
    },
    // Which of these files does the server still need, and from which position?
    blobs(a) {
      requireValue(Array.isArray(a.hashes) && a.hashes.length <= 5000, "Dateien fehlen.", 400);
      const missing = [];
      for (const hash of a.hashes) {
        requireValue(isHash(hash), "Ungültige Datei.", 400);
        if (get("select 1 from sync_blobs where owner=? and hash=?", me.id, hash)) {
          run("update sync_blobs set added=? where owner=? and hash=?", now(), me.id, hash);
          continue;
        }
        let offset = 0;
        try {
          offset = statSync(part(me.id, hash)).size;
        } catch {}
        missing.push({ hash, offset });
      }
      return { missing, chunk: chunk * MB };
    },
  });

  // Raw bytes, outside of the JSON calls.
  async function upload(me, req, url) {
    const hash = url.searchParams.get("hash");
    const offset = Number(url.searchParams.get("offset"));
    const size = Number(url.searchParams.get("size"));
    requireValue(isHash(hash) && count(offset) && count(size) && offset <= size, "Ungültige Datei.", 400);
    requireValue(size <= largest * MB, `Eine Datei darf höchstens ${largest} MB groß sein.`, 413);
    if (get("select 1 from sync_blobs where owner=? and hash=?", me.id, hash)) {
      req.resume();
      return { done: true };
    }
    // What is there of this file is part of its size.
    if (used(me.id) + arriving(me.id) - offset + size > license.terms(me).storage) license.full();
    const key = me.id + hash;
    requireValue(!busy.has(key), "Diese Datei wird gerade übertragen.", 409);
    busy.add(key);
    try {
      mkdirSync(resolve(root, me.id), { recursive: true, mode: 0o700 });
      const file = part(me.id, hash);
      const have = existsSync(file) ? statSync(file).size : 0;
      requireValue(have === offset, "Übertragung an anderer Stelle fortsetzen.", 409);
      let length = 0;
      await pipeline(
        req,
        async function* (source) {
          for await (const bytes of source) {
            length += bytes.length;
            requireValue(length <= chunk * MB && offset + length <= size, "Teil ist zu groß.", 413);
            yield bytes;
          }
        },
        createWriteStream(file, { flags: "a", mode: 0o600 }),
      );
      if (offset + length < size) return { offset: offset + length };
      const sum = createHash("sha256");
      for await (const bytes of createReadStream(file)) sum.update(bytes);
      if (sum.digest("hex") !== hash) {
        rmSync(file, { force: true });
        bad("Die Datei kam beschädigt an. Bitte erneut übertragen.", 422);
      }
      renameSync(file, place(me.id, hash));
      run("insert or replace into sync_blobs values(?,?,?,?)", me.id, hash, size, now());
      return { done: true };
    } finally {
      busy.delete(key);
    }
  }
  async function download(owner, hash, res, mime = "application/octet-stream") {
    const b = isHash(hash) && get("select size from sync_blobs where owner=? and hash=?", owner, hash);
    requireValue(b && existsSync(place(owner, hash)), "Datei nicht gefunden.", 404);
    res.writeHead(200, { "Content-Type": mime, "Content-Length": b.size });
    await pipeline(createReadStream(place(owner, hash)), res);
  }
  return { ops, tokens, upload, download };
}
