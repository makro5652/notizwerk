import { createServer } from "node:http";
import { DatabaseSync } from "node:sqlite";
import {
  randomBytes,
  randomUUID,
  createHash,
  timingSafeEqual,
  scrypt,
  randomInt,
} from "node:crypto";
import { promisify } from "node:util";
import { mkdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bad, limiter, now, requireValue, str } from "./checks.mjs";
import { notebook } from "./notebook.mjs";
import { books } from "./sync.mjs";
import { web } from "./web.mjs";
import { codes } from "./codes.mjs";
const derive = promisify(scrypt);
const here = fileURLToPath(new URL(".", import.meta.url));
const uid = () => randomUUID();
const digest = (x) => createHash("sha256").update(x).digest("hex");
function loginName(x) {
  const n = str(x, 60).toLowerCase();
  requireValue(
    /^[a-z0-9._-]{2,60}$/.test(n),
    "Kontoname braucht 2–60 Zeichen (a–z, Ziffern, . _ -).",
    400,
  );
  return n;
}
// "Anna Müller" and "Müller, Anna" both become anna.mueller.
function loginFrom(name) {
  const [last, first] = name.split(",");
  const signs = { ä: "ae", ö: "oe", ü: "ue", ß: "ss", ø: "o", ł: "l", æ: "ae" };
  const n = (first ? first + " " + last : name)
    .toLowerCase().normalize("NFC").replace(/[äöüßøłæ]/g, (c) => signs[c])
    .normalize("NFD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, ".").replace(/^\.+|\.+$/g, "").slice(0, 50);
  return n.length > 1 ? n : "konto";
}
// Easy to copy from paper: no characters that look alike.
const startPassword = () =>
  Array.from({ length: 12 }, () => "abcdefghjkmnpqrstuvwxyz23456789"[randomInt(31)]).join("").replace(/(.{4})(?=.)/g, "$1-");
async function hash(p, salt = randomBytes(16).toString("hex"), least = 12) {
  requireValue(
    typeof p === "string" && p.length >= least && p.length <= 256,
    `Passwort muss ${least}–256 Zeichen lang sein.`,
    400,
  );
  const k = await derive(p, salt, 64, {
    N: 32768,
    r: 8,
    p: 3,
    maxmem: 64 * 1024 * 1024,
  });
  return salt + ":" + k.toString("hex");
}
async function valid(p, saved, least = 12) {
  if (typeof p !== "string" || p.length < least || p.length > 256) return false;
  const actual = await hash(p, saved.split(":")[0], least);
  return timingSafeEqual(Buffer.from(actual), Buffer.from(saved));
}
export async function app({
  directory,
  admin,
  password,
  origin,
  local = false,
  quota,
}) {
  mkdirSync(directory, { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(resolve(directory, "kurse.sqlite"));
  db.exec(`PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL; PRAGMA busy_timeout=5000;
 CREATE TABLE IF NOT EXISTS users(id TEXT PRIMARY KEY,login TEXT UNIQUE,name TEXT,role TEXT CHECK(role IN('admin','teacher','student')),pass TEXT,disabled INTEGER DEFAULT 0,reset INTEGER DEFAULT 0);
 CREATE TABLE IF NOT EXISTS sessions(key TEXT PRIMARY KEY,user TEXT REFERENCES users(id),expires INTEGER);
 CREATE TABLE IF NOT EXISTS devices(key TEXT PRIMARY KEY,user TEXT REFERENCES users(id),expires INTEGER);
 CREATE TABLE IF NOT EXISTS user_class(user TEXT PRIMARY KEY REFERENCES users(id),name TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS courses(id TEXT PRIMARY KEY,title TEXT,owner TEXT REFERENCES users(id));
 CREATE TABLE IF NOT EXISTS members(course TEXT REFERENCES courses(id),user TEXT REFERENCES users(id),PRIMARY KEY(course,user));
 `);
  const get = (q, ...v) => db.prepare(q).get(...v),
    all = (q, ...v) => db.prepare(q).all(...v),
    run = (q, ...v) => db.prepare(q).run(...v);
  function atomic(fn) {
    db.exec("BEGIN IMMEDIATE");
    try {
      const result = fn();
      db.exec("COMMIT");
      return result;
    } catch (e) {
      db.exec("ROLLBACK");
      throw e;
    }
  }
  const course = notebook({ db, get, all, run, atomic, directory });
  const code = codes({ db, get, all, run, atomic });
  course.codes(code.ops);
  const sync = books({ db, get, all, run, atomic, directory, quota });
  if (!get("select id from users limit 1")) {
    requireValue(
      password && !password.includes("CHANGE_ME"),
      "ADMIN_PASSWORD für ersten Start fehlt.",
      400,
    );
    run(
      "insert into users(id,login,name,role,pass) values(?,?,?,'admin',?)",
      uid(),
      loginName(admin),
      "Administration",
      await hash(password),
    );
  }
  const dummy = await hash(randomBytes(24).toString("hex"));
  const attempts = new Map();
  const resets = limiter();
  let hashing = 0,
    waiting = 0;
  // A class signs in at the same moment. Everybody gets a turn, three at a time.
  async function guarded(f) {
    if (hashing >= 3) {
      if (waiting >= 100) bad("Bitte kurz warten.", 429);
      waiting++;
      try {
        while (hashing >= 3) await new Promise((ok) => setTimeout(ok, 25));
      } finally {
        waiting--;
      }
    }
    hashing++;
    try {
      return await f();
    } finally {
      hashing--;
    }
  }
  const publicUser = (u) => ({
    id: u.id,
    name: u.name,
    role: u.role,
    login: u.login,
    reset: !!u.reset,
  });
  const cookie = (name, value, age) =>
    `${name}=${value}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${age}` +
    (local ? "" : "; Secure");
  const token = (req, name) =>
    digest(
      req.headers.cookie?.match(
        new RegExp(`(?:^|; *)${name}=([0-9a-f]{64})`),
      )?.[1] ?? "",
    );
  const pages = web({ db, get, all, run, atomic, hash, valid, guarded, digest, cookie, token, download: sync.download });
  // A device that signed in before has its own attempt counter. Failed logins
  // elsewhere cannot lock its owner out. The cookie never replaces the password.
  const deviceAge = 180 * 86400;
  function session(u, res) {
    const key = randomBytes(32).toString("hex"),
      device = randomBytes(32).toString("hex");
    run("delete from sessions where expires<=?", now());
    run("delete from devices where expires<=?", now());
    run(
      "insert into sessions values(?,?,?)",
      digest(key),
      u.id,
      now() + 43200,
    );
    run(
      "insert into devices values(?,?,?)",
      digest(device),
      u.id,
      now() + deviceAge,
    );
    res.setHeader("Set-Cookie", [
      cookie("nw", key, 43200),
      cookie("nwd", device, deviceAge),
    ]);
    return { user: publicUser(u) };
  }
  function signedIn(req) {
    const key = token(req, "nw");
    const me = get(
      "select u.* from users u join sessions t on t.user=u.id where t.key=? and expires>? and disabled=0",
      key,
      now(),
    );
    requireValue(me, "Bitte erneut anmelden.", 401);
    return { me, key };
  }
  async function route(a, req, res) {
    const op = a.op;
    requireValue(
      a.api === 2,
      "Diese Notizwerk-Version passt nicht mehr zum Server. Bitte die App aktualisieren oder die Seite neu laden.",
      426,
    );
    if (op === "login") {
      const name = loginName(a.login),
        stamp = now();
      if (attempts.size > 5000)
        for (const [k, v] of attempts) if (v.end <= stamp) attempts.delete(k);
      const user = get("select * from users where login=?", name);
      const device = token(req, "nwd");
      const known =
        !!user &&
        !!get(
          "select 1 from devices where key=? and user=? and expires>?",
          device,
          user.id,
          stamp,
        );
      const key = known ? "device:" + device : name;
      const v =
        attempts.get(key)?.end > stamp
          ? attempts.get(key)
          : { end: stamp + 300, count: 0 };
      if (++v.count > 12 || (!known && attempts.size > 10000))
        bad("Zu viele Versuche. Später erneut versuchen.", 429);
      attempts.set(key, v);
      const ok = await guarded(() => valid(a.password, user?.pass ?? dummy));
      requireValue(
        ok &&
          user &&
          !user.disabled &&
          get(
            "select id from users where id=? and disabled=0 and pass=?",
            user.id,
            user.pass,
          ),
        "Anmeldung fehlgeschlagen.",
        401,
      );
      attempts.delete(key);
      if (known) run("delete from devices where key=?", device);
      return session(user, res);
    }
    if (op === "resume") {
      const user = sync.tokens.use(a.token);
      requireValue(user, "Bitte erneut anmelden.", 401);
      return session(user, res);
    }
    const open = { ...pages.open, ...code.open };
    if (typeof op === "string" && Object.hasOwn(open, op)) return open[op](a, req, res);
    const { me, key } = signedIn(req);
    if (op === "logout") {
      run("delete from sessions where key=?", key);
      res.setHeader(
        "Set-Cookie",
        "nw=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict",
      );
      return {};
    }
    if (op === "me") return { user: publicUser(me) };
    if (op === "password") {
      requireValue(
        await guarded(() => valid(a.current, me.pass)),
        "Das aktuelle Passwort stimmt nicht.",
        403,
      );
      requireValue(
        a.password !== a.current,
        "Bitte ein neues Passwort wählen.",
        400,
      );
      const next = await guarded(() => hash(a.password));
      requireValue(
        run(
          "update users set pass=?,reset=0 where id=? and pass=? and disabled=0",
          next,
          me.id,
          me.pass,
        ).changes,
      );
      run("delete from sessions where user=?", me.id);
      run("delete from devices where user=?", me.id);
      sync.tokens.drop(me.id);
      return session({ ...me, reset: 0 }, res);
    }
    requireValue(!me.reset, "Zuerst Startpasswort ändern.");
    const admin = me.role === "admin",
      staff = me.role !== "student";
    if (op === "users") {
      requireValue(staff);
      return {
        users: all(
          "select id,u.name,login,role,disabled,reset,coalesce(c.name,'') as class from users u left join user_class c on c.user=u.id where role=? or ?=1 order by u.name",
          "student",
          Number(admin),
        ),
      };
    }
    if (op === "createUser") {
      requireValue(admin);
      const login = loginName(a.login);
      requireValue(
        ["teacher", "student"].includes(a.role),
        "Ungültige Rolle.",
        400,
      );
      const pass = await guarded(() => hash(a.password));
      run(
        "insert into users(id,login,name,role,pass,reset) values(?,?,?,?,?,1)",
        uid(),
        login,
        str(a.name),
        a.role,
        pass,
      );
      return {};
    }
    // Accounts for students, one or a whole list. Login and first password are made here.
    if (op === "createUsers") {
      requireValue(staff);
      const { manage, prepareBook } = course(me);
      if (a.course) requireValue(!!get("select 1 from courses where id=?", a.course) && manage(a.course));
      requireValue(Array.isArray(a.list) && a.list.length > 0 && a.list.length <= 25, "Bitte 1 bis 25 Personen senden.", 400);
      const list = a.list.map((p) => ({
        name: str(p?.name).replace(/\s+/g, " "),
        class: str(p.class ?? "", 20, true).trim(),
      }));
      const setClass = (id, name) => run("insert or replace into user_class values(?,?)", id, name);
      const join = (id) => {
        if (!a.course) return;
        run("insert or ignore into members values(?,?)", a.course, id);
        prepareBook(a.course, id);
      };
      // Somebody with this name is not created twice, unless asked for.
      const known = (p) => {
        if (a.again === true) return;
        const same = all(
          "select u.id,u.login,u.disabled,coalesce(c.name,'') as class from users u left join user_class c on c.user=u.id where u.role='student' and u.name=? collate nocase",
          p.name,
        );
        if (!same.length) return;
        const exact = same.filter((x) => x.class.toLowerCase() === p.class.toLowerCase());
        const move = admin && a.move === true && p.class;
        const one =
          exact.length === 1 ? exact[0] : same.length === 1 && (!p.class || !same[0].class || move) ? same[0] : null;
        if (!one || one.disabled) return { ...p, known: true, unclear: true, class: same.map((x) => x.class || "ohne Klasse").join(", ") };
        if (move) setClass(one.id, p.class);
        join(one.id);
        return { name: p.name, class: move ? p.class : one.class, login: one.login, known: true };
      };
      const result = [];
      for (const p of list) {
        let done = atomic(() => known(p));
        if (!done) {
          // One after the other, so others can still sign in meanwhile.
          const password = startPassword(), pass = await guarded(() => hash(password));
          done = atomic(() => {
            const there = known(p);
            if (there) return there;
            const base = loginFrom(p.name), id = uid();
            let login = base;
            for (let i = 2; get("select 1 from users where login=?", login); i++) login = base + i;
            run("insert into users(id,login,name,role,pass,reset) values(?,?,?,'student',?,1)", id, login, p.name, pass);
            if (p.class) setClass(id, p.class);
            join(id);
            return { ...p, login, password };
          });
        }
        result.push(done);
      }
      return { list: result };
    }
    if (op === "setClass") {
      requireValue(admin && !!get("select 1 from users where id=? and role='student'", a.user));
      run("insert or replace into user_class values(?,?)", a.user, str(a.class, 20, true).trim());
      return {};
    }
    if (op === "disable" || op === "reset") {
      requireValue(
        admin &&
          !!get("select id from users where id=? and role!='admin'", a.user),
      );
      if (op === "disable")
        run(
          "update users set disabled=? where id=?",
          Number(!!a.disabled),
          a.user,
        );
      else
        run(
          "update users set pass=?,reset=1 where id=?",
          await guarded(() => hash(a.password)),
          a.user,
        );
      run("delete from sessions where user=?", a.user);
      run("delete from devices where user=?", a.user);
      sync.tokens.drop(a.user);
      return {};
    }
    if (op === "courses") {
      const archived = a.archived === true;
      requireValue(staff || !archived);
      // Work that waits: handed in for teachers, not yet handed in or returned for students.
      const waiting = new Map(
        all(
          `select n.course,count(*) as n from leaves l join nodes n on n.id=l.node join members m on m.course=n.course and m.user=n.owner
           where n.area='student' and n.deleted is null and ${staff ? "l.state='submitted'" : "n.owner=? and n.fixed=1 and l.state in ('open','returned')"} group by n.course`,
          ...(staff ? [] : [me.id]),
        ).map((x) => [x.course, x.n]),
      );
      return {
        api: 2,
        courses: all(
          "select id,title,owner from courses where (?=1 or owner=? or id in (select course from members where user=?)) and (id in (select course from course_archive))=? order by title",
          Number(admin),
          me.id,
          me.id,
          Number(archived),
        ).map((c) => ({ ...c, waiting: waiting.get(c.id) ?? 0 })),
      };
    }
    if (op === "createCourse") {
      requireValue(staff);
      const id = uid();
      atomic(() => {
        run("insert into courses values(?,?,?)", id, str(a.title), me.id);
        run("insert into standards values(?,'Allgemein',0)", id);
      });
      return { id };
    }
    const own = { ...sync.ops(me), ...pages.ops(me) };
    if (typeof op === "string" && Object.hasOwn(own, op)) return own[op](a);
    const { ops, manage, prepareBook } = course(me);
    if (op === "member") {
      const c = get("select * from courses where id=?", a.course);
      // One person or many, all or nobody.
      const ids = a.users ?? [a.user];
      requireValue(c && staff && manage(c.id) && Array.isArray(ids) && ids.length <= 500);
      atomic(() => {
        for (const id of ids) {
          const target = get("select * from users where id=?", id);
          requireValue(
            target && target.id !== c.owner && (target.role === "student" || (admin && target.role === "teacher")),
          );
          run(
            a.add
              ? "insert or ignore into members values(?,?)"
              : "delete from members where course=? and user=?",
            c.id,
            target.id,
          );
          if (a.add) prepareBook(c.id, target.id);
        }
      });
      return {};
    }
    // A forgotten password of a student in an own course. The new one is shown once.
    if (op === "resetPupil") {
      // One refusal for every reason, so nothing is learned about other accounts.
      const target = () => {
        const u =
          staff &&
          get("select id from users where id=? and disabled=0", me.id) &&
          manage(a.course) &&
          get(
            `select u.id,u.name,u.login from users u join members m on m.user=u.id
             where m.course=? and u.id=? and u.role='student' and u.disabled=0
             and m.course not in (select course from course_archive)`,
            a.course,
            a.user ?? "",
          );
        requireValue(u);
        return u;
      };
      target();
      resets(me.id, 60);
      const password = startPassword(),
        pass = await guarded(() => hash(password));
      const u = target();
      atomic(() => {
        run("update users set pass=?,reset=1 where id=?", pass, u.id);
        run("delete from sessions where user=?", u.id);
        run("delete from devices where user=?", u.id);
        sync.tokens.drop(u.id);
      });
      return { name: u.name, login: u.login, password };
    }
    if (typeof op === "string" && Object.hasOwn(ops, op)) return ops[op](a);
    bad("Unbekannte Aktion.", 404);
  }
  const staticFiles = {
    "/": ["public/index.html", "text/html"],
    "/app.js": ["public/app.js", "text/javascript"],
    "/code": ["public/heft.html", "text/html"],
    "/heft": ["public/heft.html", "text/html"],
    "/heft.js": ["public/heft.js", "text/javascript"],
    "/seite.js": ["public/seite.js", "text/javascript"],
    "/style.css": ["public/style.css", "text/css"],
    "/pdf.mjs": [
      "node_modules/pdfjs-dist/build/pdf.min.mjs",
      "text/javascript",
    ],
    "/pdf.worker.mjs": [
      "node_modules/pdfjs-dist/build/pdf.worker.min.mjs",
      "text/javascript",
    ],
  };
  for (const asset of [
    "modern.svg",
    "tide.svg",
    "course.svg",
    "erase.svg",
    "export.svg",
    "felt.svg",
    "home.svg",
    "key.svg",
    "marker.svg",
    "notebook.svg",
    "pen.svg",
    "plus.svg",
    "print.svg",
    "save.svg",
    "section.svg",
    "select.svg",
    "text.svg",
    "undo.svg",
    "users.svg",
    "view.svg",
  ]) {
    staticFiles["/aqua/" + asset] = ["public/aqua/" + asset, "image/svg+xml"];
  }
  const srv = createServer(async (req, res) => {
    res.setHeader(
      "Content-Security-Policy",
      "default-src 'self'; img-src 'self' data: blob:; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; worker-src 'self' blob:",
    );
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Referrer-Policy", "no-referrer");
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("X-Robots-Tag", "noindex, nofollow");
    const reply = (code, data) => {
      res.writeHead(code, {
        "Content-Type": "application/json; charset=utf-8",
      });
      res.end(JSON.stringify(data));
    };
    try {
      if (req.method === "GET" && req.url === "/health")
        return reply(200, { ok: true });
      if (req.method === "GET" && Object.hasOwn(staticFiles, req.url)) {
        const [file, mime] = staticFiles[req.url];
        const data = readFileSync(resolve(here, file));
        res.writeHead(200, { "Content-Type": mime + "; charset=utf-8" });
        return res.end(data);
      }
      const url = new URL(req.url, "http://server");
      const blob = url.pathname === "/blob" && ["GET", "POST"].includes(req.method);
      const view = url.pathname === "/view" && req.method === "GET";
      requireValue(
        blob || view || (req.method === "POST" && req.url === "/api"),
        "Unbekannter Pfad.",
        404,
      );
      requireValue(
        req.headers["x-notizwerk"] === "1" &&
          (blob || view || req.headers["content-type"]?.split(";")[0] === "application/json"),
      );
      if (local)
        requireValue(
          /^(127\.0\.0\.1|localhost)(:\d+)?$/.test(req.headers.host),
        );
      if (req.headers.origin)
        requireValue(
          req.headers.origin ===
            (local ? "http://" + req.headers.host : origin),
        );
      if (view) return await pages.file(url, req, res, signedIn);
      if (blob) {
        const { me } = signedIn(req);
        requireValue(!me.reset, "Zuerst Startpasswort ändern.");
        if (req.method === "POST") return reply(200, await sync.upload(me, req, url));
        return await sync.download(me.id, url.searchParams.get("hash"), res);
      }
      const chunks = [];
      let length = 0;
      for await (const chunk of req) {
        length += chunk.length;
        requireValue(
          length <= 32 * 1024 * 1024,
          "Maximal 32 MB je Vorgang.",
          413,
        );
        chunks.push(chunk);
      }
      const data = JSON.parse(Buffer.concat(chunks).toString());
      reply(200, await route(data, req, res));
    } catch (e) {
      // The connection broke or a file ended early. There is no answer to give any more.
      if (res.headersSent) return res.destroy();
      if (e.status) return reply(e.status, { error: e.message });
      if (e.code === "ERR_SQLITE_ERROR" && e.message.includes("UNIQUE"))
        return reply(409, { error: "Dieser Eintrag existiert bereits." });
      if (
        e instanceof TypeError ||
        e instanceof SyntaxError ||
        e.code === "ERR_INVALID_ARG_TYPE"
      )
        return reply(400, { error: "Eingaben prüfen." });
      console.error("Anfrage fehlgeschlagen", e.code ?? e.name);
      reply(500, { error: "Serverfehler." });
    }
  });
  srv.on("close", () => db.close());
  return srv;
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const env = process.env,
    local = env.LOCAL_ONLY === "1";
  const origin = env.PUBLIC_ORIGIN;
  if (
    !local &&
    (!origin?.startsWith("https://") || new URL(origin).origin !== origin)
  )
    throw Error("PUBLIC_ORIGIN muss eine HTTPS-Adresse ohne Pfad sein.");
  const srv = await app({
    directory: env.DATA_DIR || "./data",
    admin: env.ADMIN_LOGIN || "admin",
    password: env.ADMIN_PASSWORD,
    origin,
    local,
    quota: Number(env.SYNC_QUOTA_MB) || undefined,
  });
  srv.listen(Number(env.PORT || 8080), local ? "127.0.0.1" : "0.0.0.0", () =>
    console.log(
      "Notizwerk bereit · " +
        (local ? "http://127.0.0.1:" + (env.PORT || 8080) : origin),
    ),
  );
  for (const signal of ["SIGTERM", "SIGINT"])
    process.on(signal, () => srv.close());
}
