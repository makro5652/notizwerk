import { createServer } from "node:http";
import { DatabaseSync } from "node:sqlite";
import {
  randomBytes,
  randomUUID,
  createHash,
  timingSafeEqual,
  scrypt,
} from "node:crypto";
import { promisify } from "node:util";
import { existsSync, mkdirSync, readFileSync, readdirSync } from "node:fs";
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bad, limiter, now, requireValue, str, visitor } from "./checks.mjs";
import { notebook } from "./notebook.mjs";
import { books } from "./sync.mjs";
import { web } from "./web.mjs";
import { codes } from "./codes.mjs";
import { loginName, orgs, startPassword } from "./orgs.mjs";
import { licenses } from "./licenses.mjs";
import { mail } from "./mail.mjs";
import { legal } from "./legal.mjs";
import { billing } from "./billing.mjs";
import { signup } from "./signup.mjs";
import { operator } from "./operator.mjs";
const derive = promisify(scrypt);
const here = fileURLToPath(new URL(".", import.meta.url));
const uid = () => randomUUID();
const digest = (x) => createHash("sha256").update(x).digest("hex");
// "Anna Müller" and "Müller, Anna" both become anna.mueller.
function loginFrom(name) {
  const [last, first] = name.split(",");
  const signs = { ä: "ae", ö: "oe", ü: "ue", ß: "ss", ø: "o", ł: "l", æ: "ae" };
  const n = (first ? first + " " + last : name)
    .toLowerCase().normalize("NFC").replace(/[äöüßøłæ]/g, (c) => signs[c])
    .normalize("NFD").replace(/\p{M}/gu, "").replace(/[^a-z0-9]+/g, ".").replace(/^\.+|\.+$/g, "").slice(0, 50);
  return n.length > 1 ? n : "konto";
}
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
  smtp = {},
  stripe = {},
  // Both replaced in tests, which never talk to other services.
  connect,
  fetch: remote = fetch,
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
  const statements = new Map();
  function prepared(q) {
    let s = statements.get(q);
    if (!s) statements.set(q, (s = db.prepare(q)));
    return s;
  }
  const get = (q, ...v) => prepared(q).get(...v),
    all = (q, ...v) => prepared(q).all(...v),
    run = (q, ...v) => prepared(q).run(...v);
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
  const org = orgs({ db, get, run, atomic, directory });
  const license = licenses({ db, get, run, quota });
  const course = notebook({ db, get, all, run, atomic, directory, license });
  const code = codes({ db, get, all, run, atomic, license });
  course.codes(code.ops);
  const sync = books({ db, get, all, run, atomic, directory, license });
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
  org.adopt(license.grant);
  const dummy = await hash(randomBytes(24).toString("hex"));
  const attempts = new Map();
  const resets = limiter(),
    failures = limiter();
  let hashing = 0;
  const queue = [];
  // A class signs in at the same moment. Everybody gets a turn, three at a time.
  async function guarded(f) {
    if (hashing >= 3) {
      if (queue.length >= 400) bad("Bitte kurz warten.", 429);
      await new Promise((ok) => queue.push(ok));
    } else hashing++;
    try {
      return await f();
    } finally {
      if (queue.length) queue.shift()();
      else hashing--;
    }
  }
  const publicUser = (u) => ({
    id: u.id,
    name: u.name,
    role: u.role,
    login: u.login,
    reset: !!u.reset,
    org: u.org ? { id: u.org, title: u.orgTitle, handle: u.handle ?? "" } : null,
    operator: !!u.operator,
  });
  const profile = (u) => ({ user: publicUser(u), license: license.entitled(u) });
  // Ends every access of an account. The next one needs the password.
  function signOut(id) {
    for (const table of ["sessions", "devices", "tokens"]) run(`delete from ${table} where user=?`, id);
  }
  const cookie = (name, value, age) =>
    `${name}=${value}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${age}` +
    (local ? "" : "; Secure");
  const token = (req, name) =>
    digest(
      req.headers.cookie?.match(
        new RegExp(`(?:^|; *)${name}=([0-9a-f]{64})`),
      )?.[1] ?? "",
    );
  const pages = web({ db, get, all, run, atomic, hash, valid, guarded, digest, cookie, token, download: sync.download, license });
  const base = (req) => (local ? "http://" + req.headers.host : origin);
  const post = mail({ org, ...smtp, connect });
  const pay = billing({ db, get, run, atomic, org, license, ...stripe, base, fetch: remote });
  const law = legal({ org, payment: pay.on });
  const accounts = signup({
    db, get, all, run, atomic, directory, hash, valid, guarded, digest, signOut, org, license, billing: pay, post, law, base,
  });
  const operation = operator({ get, all, run, atomic, hash, guarded, signOut, org, license, billing: pay, post, law, accounts });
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
    return profile(u);
  }
  function signedIn(req) {
    const key = token(req, "nw");
    const me = get(
      "select u.* from accounts u join sessions t on t.user=u.id where t.key=? and expires>? and disabled=0",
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
      const name = str(a.login, 150).toLowerCase(),
        stamp = now();
      if (attempts.size > 5000)
        for (const [k, v] of attempts) if (v.end <= stamp) attempts.delete(k);
      const user = get("select * from accounts where login=?", name);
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
      // Many names from one address. Success does not count, a whole school may share it.
      const back = known ? null : failures(visitor(req), 1000);
      const ok = await guarded(() => valid(a.password, user?.pass ?? dummy));
      requireValue(
        ok &&
          user &&
          !user.disabled &&
          get(
            "select id from accounts where id=? and disabled=0 and pass=?",
            user.id,
            user.pass,
          ),
        "Anmeldung fehlgeschlagen.",
        401,
      );
      attempts.delete(key);
      back?.();
      if (known) run("delete from devices where key=?", device);
      return session(user, res);
    }
    if (op === "resume") {
      const user = sync.tokens.use(a.token);
      requireValue(user, "Bitte erneut anmelden.", 401);
      return session(user, res);
    }
    const open = { ...pages.open, ...code.open, ...accounts.open };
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
    if (op === "me") return profile(me);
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
      signOut(me.id);
      accounts.passwordChanged(me.login);
      return session({ ...me, reset: 0 }, res);
    }
    requireValue(!me.reset, "Zuerst Startpasswort ändern.");
    const admin = me.role === "admin",
      staff = me.role !== "student";
    if (op === "users") {
      requireValue(staff && me.org);
      return {
        users: all(
          `select id,u.name,login,role,disabled,reset,coalesce(c.name,'') as class from people p join users u on u.id=p.user
           left join user_class c on c.user=u.id where p.org=? and (role='student' or ?=1) order by u.name`,
          me.org,
          Number(admin),
        ),
      };
    }
    if (op === "createUser") {
      requireValue(admin && me.org);
      const suffix = me.handle ? "@" + me.handle : "";
      const login = loginName(suffix && typeof a.login === "string" ? a.login.trim().toLowerCase().replace(suffix, "") : a.login) + suffix;
      requireValue(
        ["teacher", "student"].includes(a.role),
        "Ungültige Rolle.",
        400,
      );
      const name = str(a.name);
      license.needSeats(me);
      const pass = await guarded(() => hash(a.password));
      atomic(() => {
        license.needSeats(me);
        org.addAccount({ login, name, role: a.role, pass, org: me.org });
      });
      return {};
    }
    // Accounts for students, one or a whole list. Login and first password are made here.
    if (op === "createUsers") {
      requireValue(staff && me.org);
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
      const sameName = (p) =>
        a.again === true
          ? []
          : all(
              `select u.id,u.login,u.disabled,coalesce(c.name,'') as class from people p join users u on u.id=p.user
               left join user_class c on c.user=u.id where p.org=? and u.role='student' and u.name=? collate nocase`,
              me.org,
              p.name,
            );
      const known = (p) => {
        const same = sameName(p);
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
      // All or nobody, so no first password is lost half way.
      const fresh = list.filter((p) => !sameName(p).length).length;
      if (fresh) license.needSeats(me, fresh);
      const suffix = me.handle ? "@" + me.handle : "";
      const result = [];
      for (const p of list) {
        let done = atomic(() => known(p));
        if (!done) {
          // One after the other, so others can still sign in meanwhile.
          const password = startPassword(), pass = await guarded(() => hash(password));
          done = atomic(() => {
            const there = known(p);
            if (there) return there;
            license.needSeats(me);
            const base = loginFrom(p.name);
            let login = base + suffix;
            for (let i = 2; get("select 1 from users where login=?", login); i++) login = base + i + suffix;
            const id = org.addAccount({ login, name: p.name, role: "student", pass, org: me.org });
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
      requireValue(admin && me.org && !!get("select 1 from accounts where id=? and org=? and role='student'", a.user, me.org));
      run("insert or replace into user_class values(?,?)", a.user, str(a.class, 20, true).trim());
      return {};
    }
    if (op === "disable" || op === "reset") {
      requireValue(
        admin &&
          me.org &&
          !!get("select id from accounts where id=? and org=? and role!='admin'", a.user, me.org),
      );
      if (op === "disable")
        atomic(() => {
          if (!a.disabled && get("select disabled from users where id=?", a.user).disabled) license.needSeats(me);
          run("update users set disabled=? where id=?", Number(!!a.disabled), a.user);
        });
      else
        run(
          "update users set pass=?,reset=1 where id=?",
          await guarded(() => hash(a.password)),
          a.user,
        );
      signOut(a.user);
      return {};
    }
    if (op === "courses") {
      const archived = a.archived === true;
      requireValue(staff || !archived);
      const list = all(
        `select id,title,owner from courses c where ${
          admin ? "exists(select 1 from people p where p.user=c.owner and p.org=?)" : "(owner=? or id in (select course from members where user=?))"
        } and (id in (select course from course_archive))=? order by title`,
        ...(admin ? [me.org] : [me.id, me.id]),
        Number(archived),
      );
      // Work that waits: handed in for teachers, not yet handed in or returned for students.
      const waiting = new Map(
        all(
          `select n.course,count(*) as n from leaves l join nodes n on n.id=l.node join members m on m.course=n.course and m.user=n.owner
           where n.course in (select value from json_each(?)) and n.area='student' and n.deleted is null
           and ${staff ? "l.state='submitted'" : "n.owner=? and n.fixed=1 and l.state in ('open','returned')"} group by n.course`,
          JSON.stringify(list.map((c) => c.id)),
          ...(staff ? [] : [me.id]),
        ).map((x) => [x.course, x.n]),
      );
      return { api: 2, courses: list.map((c) => ({ ...c, waiting: waiting.get(c.id) ?? 0 })) };
    }
    if (op === "createCourse") {
      requireValue(staff);
      license.need(me, "courses");
      const id = uid();
      atomic(() => {
        run("insert into courses values(?,?,?)", id, str(a.title), me.id);
        run("insert into standards values(?,'Allgemein',0)", id);
      });
      return { id };
    }
    const own = { ...sync.ops(me), ...pages.ops(me), ...accounts.ops(me) };
    if (typeof op === "string" && Object.hasOwn(own, op)) return own[op](a, req);
    if (typeof op === "string" && op.startsWith("operator")) {
      requireValue(me.operator);
      const duties = operation(me);
      if (Object.hasOwn(duties, op)) return duties[op](a);
    }
    const { ops, manage, prepareBook } = course(me);
    if (op === "member") {
      const c = get("select * from courses where id=?", a.course);
      // One person or many, all or nobody.
      const ids = a.users ?? [a.user];
      requireValue(c && staff && manage(c.id) && Array.isArray(ids) && ids.length <= 500);
      atomic(() => {
        for (const id of ids) {
          const target = get("select * from accounts where id=? and org=?", id, me.org);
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
          get("select id from accounts where id=? and disabled=0", me.id) &&
          manage(a.course) &&
          get(
            `select u.id,u.name,u.login from accounts u join members m on m.user=u.id
             where m.course=? and u.id=? and u.org=? and u.role='student' and u.disabled=0
             and m.course not in (select course from course_archive)`,
            a.course,
            a.user ?? "",
            me.org,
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
        signOut(u.id);
      });
      return { name: u.name, login: u.login, password };
    }
    if (typeof op === "string" && Object.hasOwn(ops, op)) return ops[op](a);
    bad("Unbekannte Aktion.", 404);
  }
  // Read once at the start. Only what is listed here can be fetched.
  const staticFiles = new Map();
  const mimes = {
    html: "text/html", js: "text/javascript", mjs: "text/javascript", css: "text/css", svg: "image/svg+xml", png: "image/png",
    json: "application/json", webmanifest: "application/manifest+json", woff2: "font/woff2",
  };
  function serve(path, file) {
    const data = readFileSync(resolve(here, file)), mime = mimes[file.split(".").pop()];
    if (mime) staticFiles.set(path, { data, mime, tag: `"${digest(data).slice(0, 32)}"` });
  }
  serve("/", "public/index.html");
  for (const page of ["/code", "/heft"]) serve(page, "public/heft.html");
  for (const page of ["/registrieren", "/konto", "/impressum", "/datenschutz", "/agb"]) serve(page, "public/konto.html");
  serve("/verwaltung", "public/verwaltung.html");
  for (const file of ["app.js", "heft.js", "seite.js", "gemeinsam.js", "konto.js", "verwaltung.js", "style.css"]) serve("/" + file, "public/" + file);
  for (const file of readdirSync(resolve(here, "public/aqua"))) if (file.endsWith(".svg")) serve("/aqua/" + file, "public/aqua/" + file);
  serve("/pdf.mjs", "node_modules/pdfjs-dist/build/pdf.min.mjs");
  serve("/pdf.worker.mjs", "node_modules/pdfjs-dist/build/pdf.worker.min.mjs");
  const webapp = resolve(here, "public/app");
  if (existsSync(webapp))
    for (const entry of readdirSync(webapp, { recursive: true, withFileTypes: true })) {
      const file = relative(webapp, resolve(entry.parentPath, entry.name)).replaceAll("\\", "/");
      if (!entry.isFile() || file.split("/").some((x) => x.startsWith("."))) continue;
      serve("/app/" + file, "public/app/" + file);
      if (file === "index.html") serve("/app/", "public/app/index.html");
    }
  async function bodyOf(req, most) {
    const chunks = [];
    let length = 0;
    for await (const chunk of req) {
      length += chunk.length;
      requireValue(length <= most, `Maximal ${most / 1024 / 1024} MB je Vorgang.`, 413);
      chunks.push(chunk);
    }
    return Buffer.concat(chunks);
  }
  const srv = createServer(async (req, res) => {
    res.setHeader(
      "Content-Security-Policy",
      "default-src 'self'; img-src 'self' data: blob:; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; worker-src 'self' blob:; media-src 'self' blob:",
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
      const path = req.url.split("?")[0];
      if (req.method === "GET" && path === "/app") {
        res.writeHead(302, { Location: "/app/" });
        return res.end();
      }
      if (req.method === "GET" && staticFiles.has(path)) {
        const { data, mime, tag } = staticFiles.get(path);
        // The browser keeps the file and asks whether it is still the same.
        res.setHeader("Cache-Control", "no-cache");
        res.setHeader("ETag", tag);
        if (req.headers["if-none-match"] === tag) {
          res.writeHead(304);
          return res.end();
        }
        res.writeHead(200, { "Content-Type": mime + "; charset=utf-8", "Content-Length": data.length });
        return res.end(data);
      }
      // Stripe signs its messages, so this path needs neither a session nor the header.
      if (req.method === "POST" && path === "/stripe")
        return reply(200, await pay.webhook(await bodyOf(req, 1024 * 1024), req.headers["stripe-signature"]));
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
      const data = JSON.parse((await bodyOf(req, 32 * 1024 * 1024)).toString());
      reply(200, await route(data, req, res));
    } catch (e) {
      // The connection broke or a file ended early. There is no answer to give any more.
      if (res.headersSent) return res.destroy();
      if (e.status) return reply(e.status, { error: e.message, ...(e.code === "license" && { code: e.code, feature: e.feature }) });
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
    smtp: { url: env.SMTP_URL, from: env.MAIL_FROM },
    stripe: { key: env.STRIPE_SECRET_KEY, secret: env.STRIPE_WEBHOOK_SECRET },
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
