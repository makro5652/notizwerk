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
import { mkdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
const derive = promisify(scrypt);
const here = fileURLToPath(new URL(".", import.meta.url));
const uid = () => randomUUID(),
  now = () => Math.floor(Date.now() / 1000);
const digest = (x) => createHash("sha256").update(x).digest("hex");
const bad = (message, status = 400) => {
  throw Object.assign(new Error(message), { status });
};
const requireValue = (condition, message = "Kein Zugriff", status = 403) => {
  if (!condition) bad(message, status);
};
function str(x, max = 150, blank = false) {
  requireValue(
    typeof x === "string" && x.length <= max && (blank || x.trim()),
    "Eingabe fehlt oder ist zu lang.",
    400,
  );
  return blank ? x : x.trim();
}
function loginName(x) {
  const n = str(x, 60).toLowerCase();
  requireValue(
    /^[a-z0-9._-]{2,60}$/.test(n),
    "Kontoname braucht 2–60 Zeichen (a–z, Ziffern, . _ -).",
    400,
  );
  return n;
}
async function hash(p, salt = randomBytes(16).toString("hex")) {
  requireValue(
    typeof p === "string" && p.length >= 12 && p.length <= 256,
    "Passwort muss 12–256 Zeichen lang sein.",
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
async function valid(p, saved) {
  if (typeof p !== "string" || p.length < 12 || p.length > 256) return false;
  const actual = await hash(p, saved.split(":")[0]);
  return timingSafeEqual(Buffer.from(actual), Buffer.from(saved));
}
function pageList(pages) {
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
function workList(list, count) {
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
export async function app({
  directory,
  admin,
  password,
  origin,
  local = false,
}) {
  mkdirSync(directory, { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(resolve(directory, "kurse.sqlite"));
  db.exec(`PRAGMA foreign_keys=ON; PRAGMA journal_mode=WAL; PRAGMA busy_timeout=5000;
 CREATE TABLE IF NOT EXISTS users(id TEXT PRIMARY KEY,login TEXT UNIQUE,name TEXT,role TEXT CHECK(role IN('admin','teacher','student')),pass TEXT,disabled INTEGER DEFAULT 0,reset INTEGER DEFAULT 0);
 CREATE TABLE IF NOT EXISTS sessions(key TEXT PRIMARY KEY,user TEXT REFERENCES users(id),expires INTEGER);
 CREATE TABLE IF NOT EXISTS devices(key TEXT PRIMARY KEY,user TEXT REFERENCES users(id),expires INTEGER);
 CREATE TABLE IF NOT EXISTS courses(id TEXT PRIMARY KEY,title TEXT,owner TEXT REFERENCES users(id));
 CREATE TABLE IF NOT EXISTS members(course TEXT REFERENCES courses(id),user TEXT REFERENCES users(id),PRIMARY KEY(course,user));
 CREATE TABLE IF NOT EXISTS sections(id TEXT PRIMARY KEY,course TEXT REFERENCES courses(id),title TEXT,UNIQUE(course,title));
 CREATE TABLE IF NOT EXISTS materials(id TEXT PRIMARY KEY,section TEXT REFERENCES sections(id),title TEXT,pages TEXT,created INTEGER);
 CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY,material TEXT REFERENCES materials(id),student TEXT REFERENCES users(id),state TEXT,rev INTEGER,updated INTEGER,content TEXT,feedback TEXT,UNIQUE(material,student));
 CREATE TABLE IF NOT EXISTS shared_materials(material TEXT PRIMARY KEY REFERENCES materials(id));
 CREATE TABLE IF NOT EXISTS notebook_notes(material TEXT PRIMARY KEY REFERENCES materials(id));
 CREATE TABLE IF NOT EXISTS live_pages(id TEXT PRIMARY KEY,section TEXT REFERENCES sections(id),author TEXT REFERENCES users(id),title TEXT,pages TEXT,rev INTEGER,updated INTEGER);
 CREATE INDEX IF NOT EXISTS live_section ON live_pages(section);
 INSERT INTO sections SELECT lower(hex(randomblob(16))),c.id,'Allgemein' FROM courses c WHERE NOT EXISTS (SELECT 1 FROM sections WHERE course=c.id);
 CREATE INDEX IF NOT EXISTS studentjobs ON jobs(student);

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
  let hashing = 0;
  async function guarded(f) {
    if (hashing >= 3) bad("Bitte kurz warten.", 429);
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
  const jobsSQL =
    "select j.id,j.material,j.student,j.state,j.rev,j.updated,exists(select 1 from notebook_notes where material=j.material) as note,u.name,u.login,m.title,s.course,m.section from jobs j join users u on u.id=j.student join materials m on m.id=j.material join sections s on s.id=m.section join members mm on mm.user=j.student and mm.course=s.course";
  async function route(a, req, res) {
    const op = a.op;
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
    const key = token(req, "nw");
    const me = get(
      "select u.* from users u join sessions t on t.user=u.id where t.key=? and expires>? and disabled=0",
      key,
      now(),
    );
    requireValue(me, "Bitte erneut anmelden.", 401);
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
      return session({ ...me, reset: 0 }, res);
    }
    requireValue(!me.reset, "Zuerst Startpasswort ändern.");
    const admin = me.role === "admin",
      staff = me.role !== "student";
    const manage = (course) =>
      admin ||
      (!!get(
        "select id from courses where id=? and (owner=? or id in (select course from members where user=?))",
        course,
        me.id,
        me.id,
      ) &&
        staff);
    const member = (course, user) =>
      get("select 1 from members where course=? and user=?", course, user);
    if (op === "users") {
      requireValue(staff);
      return {
        users: all(
          "select id,name,login,role,disabled,reset from users where role=? or ?=1 order by name",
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
      return {};
    }
    if (op === "courses")
      return {
        courses: all(
          "select id,title,owner from courses where ?=1 or owner=? or id in (select course from members where user=?) order by title",
          Number(admin),
          me.id,
          me.id,
        ),
      };
    if (op === "createCourse") {
      requireValue(staff);
      const id = uid();
      atomic(() => {
        run("insert into courses values(?,?,?)", id, str(a.title), me.id);
        run("insert into sections values(?,?,?)", uid(), id, "Allgemein");
      });
      return { id };
    }
    if (op === "course" || op === "member" || op === "section") {
      const c = get("select * from courses where id=?", a.course);
      requireValue(c && (manage(c.id) || member(c.id, me.id)));
      if (op === "member") {
        const target = get("select * from users where id=?", a.user);
        requireValue(
          manage(c.id) &&
            target &&
            target.id !== c.owner &&
            (target.role === "student" || (admin && target.role === "teacher")),
        );
        run(
          a.add
            ? "insert or ignore into members values(?,?)"
            : "delete from members where course=? and user=?",
          c.id,
          target.id,
        );
        return {};
      }
      if (op === "section") {
        requireValue(manage(c.id));
        const id = uid();
        run("insert into sections values(?,?,?)", id, c.id, str(a.title));
        return { id };
      }
      const roster = staff
        ? all(
            "select u.id,u.name,u.login,u.role,u.disabled from users u join members m on m.user=u.id where course=? order by name",
            c.id,
          )
        : [];
      const sections = all(
        "select id,title from sections where course=? order by rowid",
        c.id,
      );
      const materials = all(
        `select m.id,m.title,m.section,m.created,sm.material is not null as shared
         from materials m join sections s on m.section=s.id left join shared_materials sm on sm.material=m.id
         where s.course=? and (?=1 or sm.material is not null)
         and m.id not in (select material from notebook_notes) order by m.rowid`,
        c.id,
        Number(staff),
      );
      const live = all(
        "select p.id,p.title,p.section,p.rev,p.updated,p.author from live_pages p join sections s on s.id=p.section where s.course=? order by p.rowid",
        c.id,
      );
      const jobs = all(
        jobsSQL + " where s.course=? and (?=1 or j.student=?) order by j.rowid",
        c.id,
        Number(staff),
        me.id,
      );
      return {
        course: c,
        sections,
        live,
        members: roster,
        materials,
        jobs,
      };
    }
    if (
      [
        "publish",
        "material",
        "distribute",
        "share",
        "note",
        "linkPage",
        "readPage",
        "unlinkPage",
      ].includes(op)
    ) {
      const section = get("select * from sections where id=?", a.section);
      requireValue(
        section && (manage(section.course) || member(section.course, me.id)),
      );
      if (op === "note") {
        requireValue(!staff);
        const title = str(a.title),
          material = uid(),
          id = uid();
        return atomic(() => {
          run(
            "insert into materials values(?,?,?,?,?)",
            material,
            section.id,
            title,
            JSON.stringify(pageList([{ title }])),
            now(),
          );
          run("insert into notebook_notes values(?)", material);
          run(
            "insert into jobs values(?,?,?,'open',0,?,null,'')",
            id,
            material,
            me.id,
            now(),
          );
          return { id };
        });
      }
      if (op === "readPage") {
        const page = get(
          "select * from live_pages where id=? and section=?",
          a.id,
          section.id,
        );
        requireValue(page);
        return {
          title: page.title,
          pages: JSON.parse(page.pages),
          rev: page.rev,
        };
      }
      if (op === "material") {
        const mat = get(
          `select * from materials where id=? and section=?
          and id not in (select material from notebook_notes)
          and (?=1 or id in (select material from shared_materials))`,
          a.material,
          section.id,
          Number(staff),
        );
        requireValue(mat);
        return { title: mat.title, pages: JSON.parse(mat.pages) };
      }
      requireValue(staff && manage(section.course));
      if (op === "linkPage" || op === "unlinkPage") {
        if (op === "unlinkPage") {
          requireValue(
            run(
              "delete from live_pages where id=? and section=?",
              a.id,
              section.id,
            ).changes,
          );
          return {};
        }
        const title = str(a.title),
          pages = JSON.stringify(pageList(a.pages));
        if (!a.id) {
          const id = uid();
          run(
            "insert into live_pages values(?,?,?,?,?,1,?)",
            id,
            section.id,
            me.id,
            title,
            pages,
            now(),
          );
          return { id, rev: 1 };
        }
        requireValue(
          run(
            "update live_pages set title=?,pages=?,rev=rev+1,updated=? where id=? and section=? and author=? and rev=?",
            title,
            pages,
            now(),
            a.id,
            section.id,
            me.id,
            a.rev,
          ).changes,
          "Freigabe beendet oder neuerer Stand vorhanden.",
          409,
        );
        return { id: a.id, rev: a.rev + 1 };
      }
      if (op === "share") {
        requireValue(
          typeof a.shared === "boolean" &&
            get(
              "select 1 from materials where id=? and section=? and id not in (select material from notebook_notes)",
              a.material,
              section.id,
            ),
        );
        run(
          a.shared
            ? "insert or ignore into shared_materials values(?)"
            : "delete from shared_materials where material=?",
          a.material,
        );
        return {};
      }
      if (op === "publish") {
        const id = uid(),
          pages = pageList(a.pages);
        run(
          "insert into materials values(?,?,?,?,?)",
          id,
          section.id,
          str(a.title),
          JSON.stringify(pages),
          now(),
        );
        return { id };
      }
      const materials = all(
        "select id from materials where section=? and id not in (select material from notebook_notes) and (? is null or id=?)",
        section.id,
        a.material ?? null,
        a.material ?? null,
      );
      const students = all(
        "select u.id from users u join members m on m.user=u.id where m.course=? and u.role='student' and disabled=0",
        section.course,
      );
      const targets = a.students ?? students.map((x) => x.id);
      requireValue(
        materials.length &&
          Array.isArray(targets) &&
          targets.length &&
          targets.every((id) => students.some((s) => s.id === id)),
        "Material oder Empfänger prüfen.",
        400,
      );
      return atomic(() => {
        let count = 0;
        for (const m of materials)
          for (const id of new Set(targets))
            count += run(
              "insert or ignore into jobs values(?,?,?,'open',0,?,null,'')",
              uid(),
              m.id,
              id,
              now(),
            ).changes;
        return { count };
      });
    }
    if (["job", "save", "review"].includes(op)) {
      const job = get(jobsSQL + " where j.id=?", a.id);
      requireValue(job && (staff ? manage(job.course) : job.student === me.id));
      const detail = get(
        "select content,feedback from jobs where id=?",
        job.id,
      );
      if (op === "review") {
        requireValue(staff);
        requireValue(
          ["returned", "reviewed"].includes(a.state) &&
            job.state === "submitted",
          "Nur eingereichte Arbeiten können zurückgegeben werden.",
          409,
        );
        const result = run(
          "update jobs set feedback=?,state=?,rev=rev+1,updated=? where id=? and rev=?",
          str(a.feedback, 10000, true),
          a.state,
          now(),
          job.id,
          a.rev,
        );
        requireValue(result.changes, "Neuerer Stand vorhanden.", 409);
        return { rev: job.rev + 1, state: a.state };
      }
      const pages = JSON.parse(
        get("select pages from materials where id=?", job.material).pages,
      );
      if (op === "job")
        return {
          job,
          pages,
          feedback: detail.feedback,
          content: detail.content
            ? JSON.parse(detail.content)
            : pages.map(() => ({ answer: "", strokes: [], texts: [] })),
        };
      requireValue(!staff && me.id === job.student);
      requireValue(
        ["open", "returned"].includes(job.state) && job.rev === a.rev,
        "Arbeit wurde geändert. Lokalen Stand sichern und neu laden.",
        409,
      );
      const state = a.submit ? "submitted" : job.state;
      const content = workList(a.content, pages.length);
      run(
        "update jobs set content=?,state=?,rev=rev+1,updated=? where id=?",
        JSON.stringify(content),
        state,
        now(),
        job.id,
      );
      return { rev: job.rev + 1, state };
    }
    bad("Unbekannte Aktion.", 404);
  }
  const staticFiles = {
    "/": ["public/index.html", "text/html"],
    "/app.js": ["public/app.js", "text/javascript"],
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
      requireValue(
        req.method === "POST" && req.url === "/api",
        "Unbekannter Pfad.",
        404,
      );
      requireValue(
        req.headers["x-notizwerk"] === "1" &&
          req.headers["content-type"]?.split(";")[0] === "application/json",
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
