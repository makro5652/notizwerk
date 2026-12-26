// Course notebooks: tree, rights, groups, distribution and corrections.
import { randomUUID } from "node:crypto";
import { resolve } from "node:path";
import { bad, now, pageList, requireValue, str, workList } from "./checks.mjs";
const uid = () => randomUUID();
const hidden = "Nicht freigegeben.";
const isID = (x) => typeof x === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x);
const containers = ["book", "folder", "section"];

const schema = `
 CREATE TABLE nodes(id TEXT PRIMARY KEY,course TEXT NOT NULL REFERENCES courses(id),
  area TEXT NOT NULL CHECK(area IN('library','prep','student')),owner TEXT REFERENCES users(id),
  parent TEXT REFERENCES nodes(id),kind TEXT NOT NULL CHECK(kind IN('book','folder','section','page')),
  title TEXT NOT NULL,pos REAL NOT NULL,fixed INTEGER NOT NULL DEFAULT 0,source TEXT,deleted INTEGER,
  CHECK((area='student')=(owner IS NOT NULL)));
 CREATE INDEX nodes_course ON nodes(course);
 CREATE INDEX nodes_parent ON nodes(parent);
 CREATE TABLE sheets(id TEXT PRIMARY KEY,pages TEXT NOT NULL);
 CREATE TABLE leaves(node TEXT PRIMARY KEY REFERENCES nodes(id),sheet TEXT NOT NULL REFERENCES sheets(id),
  links TEXT NOT NULL DEFAULT '[]',author TEXT REFERENCES users(id),state TEXT,rev INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 0,updated INTEGER,content TEXT,feedback TEXT NOT NULL DEFAULT '');
 CREATE INDEX leaves_sheet ON leaves(sheet);
 CREATE TABLE corrections(node TEXT PRIMARY KEY REFERENCES nodes(id),author TEXT REFERENCES users(id),
  base INTEGER NOT NULL,rev INTEGER NOT NULL,updated INTEGER,content TEXT NOT NULL);
 CREATE TABLE groups(id TEXT PRIMARY KEY,course TEXT NOT NULL REFERENCES courses(id),title TEXT NOT NULL,UNIQUE(course,title));
 CREATE TABLE group_members(grp TEXT REFERENCES groups(id),user TEXT REFERENCES users(id),PRIMARY KEY(grp,user));
 CREATE TABLE standards(course TEXT REFERENCES courses(id),title TEXT,pos INTEGER,PRIMARY KEY(course,title));`;

// Only adds tables, so that server 0.18 still starts with the same database.
const added = `
 CREATE TABLE IF NOT EXISTS tasks(node TEXT PRIMARY KEY REFERENCES nodes(id) ON DELETE CASCADE,due INTEGER,handed INTEGER);
 CREATE TABLE IF NOT EXISTS course_archive(course TEXT PRIMARY KEY REFERENCES courses(id),at INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS course_seen(user TEXT REFERENCES users(id),course TEXT REFERENCES courses(id),
  since INTEGER NOT NULL,PRIMARY KEY(user,course));
 CREATE TABLE IF NOT EXISTS node_seen(user TEXT REFERENCES users(id),node TEXT REFERENCES nodes(id) ON DELETE CASCADE,
  at INTEGER NOT NULL,PRIMARY KEY(user,node));`;
function dueDate(x) {
  requireValue(
    x === null || (Number.isSafeInteger(x) && x > now() && x <= now() + 2 * 366 * 86400),
    "Die Frist muss in der Zukunft liegen, höchstens zwei Jahre.",
    400,
  );
  return x;
}

export function notebook({ db, get, all, run, atomic, directory, license }) {
  let shareCode;
  const version = get("PRAGMA user_version").user_version;
  if (version > 2) throw Error("Die Datenbank stammt von einer neueren Notizwerk-Version.");
  if (version < 2) upgrade();
  db.exec(added);

  function addNode(n) {
    const pos =
      n.pos ??
      get(
        "select coalesce(max(pos),0)+1 as p from nodes where course=? and area=? and owner is ? and parent is ?",
        n.course, n.area, n.owner ?? null, n.parent ?? null,
      ).p;
    const id = n.id ?? uid();
    run(
      "insert into nodes values(?,?,?,?,?,?,?,?,?,?,null)",
      id, n.course, n.area, n.owner ?? null, n.parent ?? null, n.kind, n.title, pos,
      Number(!!n.fixed), n.source ?? null,
    );
    return id;
  }
  function addSheet(pages, id = uid()) {
    run("insert into sheets values(?,?)", id, pages);
    return id;
  }
  function addLeaf(node, sheet, l = {}) {
    run(
      "insert into leaves values(?,?,?,?,?,?,?,?,?,?)",
      node, sheet, l.links ?? "[]", l.author ?? null, l.state ?? null, l.rev ?? 0,
      l.version ?? 0, l.updated ?? now(), l.content ?? null, l.feedback ?? "",
    );
  }
  function rootSection(course, area, owner, title, fixed = false) {
    const found = get(
      "select id,fixed from nodes where course=? and area=? and owner is ? and parent is null and kind='section' and title=? and deleted is null",
      course, area, owner, title,
    );
    if (found && fixed && !found.fixed) run("update nodes set fixed=1 where id=?", found.id);
    return found?.id ?? addNode({ course, area, owner, kind: "section", title, fixed });
  }
  function prepareBook(course, user) {
    if (get("select role from users where id=?", user)?.role !== "student") return;
    for (const s of all("select title from standards where course=? order by pos", course))
      rootSection(course, "student", user, s.title, true);
  }

  function upgrade() {
    const old = !!get("select 1 from sqlite_master where name='sections'");
    if (old && get("select 1 from courses limit 1"))
      db.prepare("VACUUM INTO ?").run(
        resolve(directory, "kurse-vor-0.15-" + uid().slice(0, 8) + ".sqlite"),
      );
    atomic(() => {
      db.exec(schema);
      if (old) {
        // Tables that servers before 0.12 did not have.
        db.exec(`CREATE TABLE IF NOT EXISTS shared_materials(material TEXT PRIMARY KEY);
         CREATE TABLE IF NOT EXISTS notebook_notes(material TEXT PRIMARY KEY);
         CREATE TABLE IF NOT EXISTS live_pages(id TEXT PRIMARY KEY,section TEXT,author TEXT,title TEXT,pages TEXT,rev INTEGER,updated INTEGER);`);
        const count = (q) => get("select count(*) as n from " + q).n;
        const title = (id) => get("select title from sections where id=?", id).title;
        const expected =
          count("live_pages") + count("jobs") +
          count("materials where id not in (select material from notebook_notes)");
        for (const c of all("select id from courses")) {
          run("insert into standards values(?,'Allgemein',0)", c.id);
          for (const s of all("select * from sections where course=? order by rowid", c.id))
            rootSection(c.id, "library", null, s.title);
          for (const m of all("select user from members where course=?", c.id)) prepareBook(c.id, m.user);
        }
        const course = (s) => get("select course from sections where id=?", s).course;
        for (const m of all("select rowid,* from materials order by rowid")) {
          addSheet(m.pages, m.id);
          if (get("select 1 from notebook_notes where material=?", m.id)) continue;
          const shared = !!get("select 1 from shared_materials where material=?", m.id);
          const at = course(m.section);
          const parent = rootSection(at, shared ? "library" : "prep", null, title(m.section));
          addNode({ id: m.id, course: at, area: shared ? "library" : "prep", parent, kind: "page", title: m.title });
          addLeaf(m.id, m.id, { rev: 1, updated: m.created });
        }
        for (const p of all("select * from live_pages order by rowid")) {
          const at = course(p.section);
          addNode({ id: p.id, course: at, area: "library", parent: rootSection(at, "library", null, title(p.section)), kind: "page", title: p.title });
          addLeaf(p.id, addSheet(p.pages), { author: p.author, rev: p.rev, updated: p.updated });
        }
        for (const j of all("select * from jobs order by rowid")) {
          const m = get("select * from materials where id=?", j.material);
          const own = !!get("select 1 from notebook_notes where material=?", m.id);
          const at = course(m.section);
          const parent = rootSection(at, "student", j.student, title(m.section));
          addNode({
            id: j.id, course: at, area: "student", owner: j.student, parent, kind: "page",
            title: m.title, fixed: !own, source: own ? null : m.id,
          });
          addLeaf(j.id, m.id, {
            state: j.state, rev: j.rev, version: j.content ? 1 : 0, updated: j.updated,
            content: j.content, feedback: j.feedback ?? "",
          });
        }
        if (count("leaves") !== expected || count("nodes where kind='page'") !== expected)
          throw Error("Umstellung der Kurse unvollständig. Die Datenbank bleibt unverändert.");
        run("delete from sheets where id not in (select sheet from leaves)");
        db.exec(
          "DROP TABLE jobs; DROP TABLE shared_materials; DROP TABLE notebook_notes; DROP TABLE live_pages; DROP TABLE materials; DROP TABLE sections;",
        );
      }
      db.exec("PRAGMA user_version=2");
    });
  }

  // Live nodes of a course in display order. A deleted node hides everything below it.
  function tree(course) {
    const rows = all("select * from nodes where course=? order by pos,rowid", course);
    const map = new Map(rows.map((n) => [n.id, n]));
    const state = new Map();
    const live = (n) => {
      const path = [];
      while (n && !state.has(n.id)) {
        path.push(n);
        if (n.deleted) break;
        n = map.get(n.parent);
      }
      const ok = path.length && path.at(-1).deleted ? false : n ? state.get(n.id) !== false : true;
      for (const p of path) state.set(p.id, ok);
      return path.length ? ok : state.get(n.id);
    };
    return { rows, map, live: rows.filter(live) };
  }
  function branch(id) {
    return all(
      "with recursive b(id) as (select ? union select n.id from nodes n join b on n.parent=b.id) select n.* from nodes n join b on b.id=n.id order by pos,n.rowid",
      id,
    );
  }
  const isDeleted = (id) =>
    !!get(
      "with recursive up(id,parent,deleted) as (select id,parent,deleted from nodes where id=? union select n.id,n.parent,n.deleted from nodes n join up on n.id=up.parent) select 1 from up where deleted is not null",
      id,
    );
  function dropSheet(id) {
    run("delete from sheets where id=? and id not in (select sheet from leaves)", id);
  }
  function linkList(links = []) {
    requireValue(Array.isArray(links) && links.length <= 500, "Ungültige Links.", 400);
    return JSON.stringify(
      links.map((l) => {
        const unit = (x) => {
          requireValue(Number.isFinite(x) && x >= 0 && x <= 1, "Ungültige Links.", 400);
          return x;
        };
        requireValue(
          Number.isInteger(l.page) && l.page >= 0 && l.page < 40 &&
            (l.target === null || isID(l.target)),
          "Ungültige Links.",
          400,
        );
        return { page: l.page, x: unit(l.x), y: unit(l.y), w: unit(l.w), h: unit(l.h), target: l.target };
      }),
    );
  }

  function handler(me) {
    const staff = me.role !== "student";
    // Students lose every access to an archived course, staff keeps it.
    const member = (course) =>
      !!get(
        "select 1 from members m where course=? and user=? and (? or not exists(select 1 from course_archive a where a.course=m.course))",
        course, me.id, Number(staff),
      );
    // The administration of one organisation has no access to another one.
    const administers = (course) =>
      me.role === "admin" &&
      !!me.org &&
      !!get("select 1 from courses c join people p on p.user=c.owner where c.id=? and p.org=?", course, me.org);
    const manage = (course) =>
      administers(course) ||
      (staff && (!!get("select 1 from courses where id=? and owner=?", course, me.id) || member(course)));
    const visible = (n) => staff || n.area === "library" || (n.area === "student" && n.owner === me.id);
    const mayRead = (n) => (staff ? manage(n.course) : member(n.course)) && visible(n);
    // Same answer for missing, deleted and foreign nodes.
    function read(id) {
      const n = typeof id === "string" && get("select * from nodes where id=?", id);
      requireValue(n && mayRead(n) && !isDeleted(n.id), hidden);
      return n;
    }
    function mayShape(area, owner) {
      return staff ? area === "library" || area === "prep" : area === "student" && owner === me.id;
    }
    function shape(id) {
      const n = read(id);
      requireValue(mayShape(n.area, n.owner));
      return n;
    }
    function leaf(id) {
      const n = read(id);
      requireValue(n.kind === "page", hidden);
      return { ...n, ...get("select * from leaves where node=?", n.id) };
    }
    // Checks a place for new or moved nodes and returns its area.
    function place(a, course, kind) {
      if (a.parent) {
        const p = shape(a.parent);
        requireValue(
          p.course === course && (p.kind === "section" ? kind === "page" : p.kind !== "page"),
          "Hier nicht möglich. Abschnitte enthalten nur Seiten.",
          400,
        );
        return { area: p.area, owner: p.owner, parent: p.id };
      }
      const area = staff ? a.area : "student", owner = staff ? null : me.id;
      requireValue(["library", "prep", "student"].includes(area), "Bereich fehlt.", 400);
      requireValue(mayShape(area, owner) && (staff ? manage(course) : member(course)));
      return { area, owner, parent: null };
    }
    const markSeen = (id) => run("insert or replace into node_seen values(?,?,?)", me.id, id, now());
    // Renaming, archiving and co-teachers are up to the owner and the administration.
    function owned(id) {
      const c = get("select * from courses where id=?", id);
      requireValue(c && staff && (c.owner === me.id || administers(c.id)));
      return c;
    }
    const publicNode = (n) => ({
      id: n.id, parent: n.parent, area: n.area, owner: n.owner, kind: n.kind, title: n.title,
      fixed: !!n.fixed, ...(staff ? { source: n.source } : {}),
    });

    const ops = {
      // The code of a node is set next door, the right to read it is checked here.
      ...(shareCode?.(me, read) ?? {}),
      course(a) {
        const c = get("select * from courses where id=?", a.course);
        requireValue(c && (manage(c.id) || (!staff && member(c.id))));
        const t = tree(c.id);
        let since = get("select since from course_seen where user=? and course=?", me.id, c.id)?.since;
        if (since === undefined)
          run("insert into course_seen values(?,?,?)", me.id, c.id, (since = now()));
        const leaves = new Map(
          all(
            `select l.node,l.rev,l.version,l.state,l.updated,l.author=? as mine,c.rev as crev,c.base,
              c.updated as cupdated,t.due,t.handed,s.at as seen
             from leaves l join nodes n on n.id=l.node left join corrections c on c.node=l.node
             left join tasks t on t.node=l.node left join node_seen s on s.user=? and s.node=l.node where n.course=?`,
            me.id, me.id, c.id,
          ).map((l) => [l.node, l]),
        );
        const shown = new Map(
          staff
            ? all(
                "select c.node,c.expires from node_codes c join nodes n on n.id=c.node where n.course=? and c.expires>?",
                c.id, now(),
              ).map((x) => [x.node, x.expires])
            : [],
        );
        // Teachers: work handed in. Students: any change, corrections included.
        const fresh = (n, l) =>
          (!staff || (n.area === "student" && l.state === "submitted")) &&
          Math.max(l.updated, staff ? 0 : (l.cupdated ?? 0)) > Math.max(since, l.seen ?? 0);
        // Access to the course is checked above, once is enough for thousands of nodes.
        const nodes = t.live.filter(visible).map((n) => {
          const l = leaves.get(n.id);
          return {
            ...publicNode(n),
            ...(shown.has(n.id) && { shown: shown.get(n.id) }),
            ...(l && {
              rev: l.rev, version: l.version, state: l.state, updated: l.updated,
              ...(staff && { mine: !!l.mine }), correction: l.crev ?? null,
              stale: l.crev != null && l.base !== l.version,
              ...(n.area === "student" && { due: l.due, handed: l.handed }),
              ...(fresh(n, l) && { fresh: true }),
            }),
          };
        });
        const result = {
          course: staff ? c : { id: c.id, title: c.title },
          nodes, standards: [], members: [], groups: [], trash: [],
        };
        if (!staff) return result;
        result.standards = all("select title from standards where course=? order by pos", c.id).map((s) => s.title);
        result.members = all(
          "select u.id,u.name,u.login,u.role,u.disabled from users u join members m on m.user=u.id where course=? order by name",
          c.id,
        );
        const links = all(
          "select g.id,gm.user from groups g join group_members gm on gm.grp=g.id where g.course=?", c.id);
        result.groups = all("select id,title from groups where course=? order by title", c.id).map((g) => ({
          ...g, members: links.filter((l) => l.id === g.id).map((l) => l.user),
        }));
        result.trash = t.rows.filter((n) => n.deleted).map((n) => ({ ...publicNode(n), deleted: n.deleted }));
        return result;
      },
      // Where a link leads. Unknown and private targets get the same answer.
      find(a) {
        const n = read(a.id);
        return { course: n.course, kind: n.kind };
      },
      createNode(a) {
        requireValue(typeof a.course === "string", "Kurs fehlt.", 400);
        requireValue([...containers, "page"].includes(a.kind), "Ungültige Art.", 400);
        const at = place(a, a.course, a.kind), title = str(a.title, 180);
        requireValue(a.id === undefined || isID(a.id), "Ungültige Kennung.", 400);
        return atomic(() => {
          const id = addNode({ ...at, id: a.id, course: a.course, kind: a.kind, title });
          if (a.kind !== "page") return { id };
          // Students start with an empty page. Images come from staff only.
          const pages = pageList(staff ? a.pages : [{ title, landscape: a.landscape }]);
          addLeaf(id, addSheet(JSON.stringify(pages)), {
            links: linkList(staff ? a.links : []), author: me.id,
            state: staff ? null : "open", rev: staff ? 1 : 0,
          });
          markSeen(id);
          return { id, rev: staff ? 1 : 0 };
        });
      },
      renameNode(a) {
        const n = shape(a.id);
        requireValue(!n.fixed, "Vorgegebene Abschnitte und verteilte Seiten bleiben unverändert.");
        run("update nodes set title=? where id=?", str(a.title, 180), n.id);
        return {};
      },
      moveNode(a) {
        const n = shape(a.id), at = place(a, n.course, n.kind);
        requireValue(!n.fixed, "Vorgegebene Abschnitte und verteilte Seiten bleiben unverändert.");
        const all_ = branch(n.id);
        requireValue(
          !all_.some((x) => x.id === at.parent),
          "Ein Ordner kann nicht in sich selbst liegen.",
          400,
        );
        return atomic(() => {
          const others = all(
            "select id from nodes where course=? and area=? and owner is ? and parent is ? and id!=? order by pos,rowid",
            n.course, at.area, at.owner, at.parent, n.id,
          ).map((x) => x.id);
          const i = a.before ? others.indexOf(a.before) : -1;
          others.splice(i < 0 ? others.length : i, 0, n.id);
          run("update nodes set parent=? where id=?", at.parent, n.id);
          for (const x of all_) run("update nodes set area=? where id=?", at.area, x.id);
          // Publishing counts as a change, students see the pages as new.
          if (n.area === "prep" && at.area === "library")
            for (const x of all_) run("update leaves set updated=? where node=?", now(), x.id);
          others.forEach((id, k) => run("update nodes set pos=? where id=?", k + 1, id));
          return { area: at.area };
        });
      },
      deleteNode(a) {
        const n = shape(a.id);
        requireValue(
          staff || !branch(n.id).some((x) => x.fixed && !x.deleted),
          "Vorgegebene Abschnitte und verteilte Seiten lassen sich nicht löschen.",
        );
        run("update nodes set deleted=? where id=?", now(), n.id);
        return {};
      },
      restoreNode(a) {
        const n = get("select * from nodes where id=? and deleted is not null", a.id);
        requireValue(n && staff && manage(n.course), hidden);
        const lost = n.parent && isDeleted(n.parent);
        run("update nodes set deleted=null,parent=? where id=?", lost ? null : n.parent, n.id);
        return {};
      },
      page(a) {
        const p = leaf(a.id);
        const c = get("select * from corrections where node=?", p.id);
        const pages = JSON.parse(get("select pages from sheets where id=?", p.sheet).pages);
        return {
          page: {
            ...publicNode(p), course: p.course, rev: p.rev, version: p.version, state: p.state,
            updated: p.updated, ...(staff && { mine: p.author === me.id }),
          },
          name: p.owner && staff ? get("select name from users where id=?", p.owner).name : "",
          pages, links: JSON.parse(p.links), feedback: p.feedback,
          content: p.content
            ? JSON.parse(p.content)
            : pages.map(() => ({ answer: "", strokes: [], texts: [] })),
          correction: c && {
            rev: c.rev, base: c.base, stale: c.base !== p.version, updated: c.updated,
            content: JSON.parse(c.content),
          },
        };
      },
      // The original stays with its author. Copies of students keep the old sheet.
      putPage(a) {
        const p = leaf(a.id);
        requireValue(staff && p.area !== "student" && p.author === me.id);
        requireValue(p.rev === a.rev, "Neuerer Stand vorhanden.", 409);
        const title = str(a.title, 180), links = linkList(a.links);
        const pages = JSON.stringify(pageList(a.pages));
        return atomic(() => {
          run(
            "update leaves set sheet=?,links=?,rev=rev+1,version=version+1,updated=? where node=?",
            addSheet(pages), links, now(), p.id,
          );
          run("update nodes set title=? where id=?", title, p.id);
          dropSheet(p.sheet);
          return { rev: p.rev + 1 };
        });
      },
      save(a) {
        const p = leaf(a.id);
        requireValue(!staff && p.owner === me.id);
        requireValue(
          ["open", "returned"].includes(p.state) && p.rev === a.rev,
          "Arbeit wurde geändert. Lokalen Stand sichern und neu laden.",
          409,
        );
        // Own pages may change their number of sheets, distributed ones may not.
        const sheets = a.sheets && !p.fixed ? pageList(a.sheets).map((x) => ({ ...x, image: "" })) : null;
        const count = (sheets ?? JSON.parse(get("select pages from sheets where id=?", p.sheet).pages)).length;
        const content = JSON.stringify(workList(a.content, count));
        const state = a.submit ? "submitted" : p.state;
        const version = p.version + Number(content !== p.content);
        atomic(() => {
          run(
            "update leaves set content=?,state=?,rev=rev+1,version=?,updated=? where node=?",
            content, state, version, now(), p.id,
          );
          markSeen(p.id);
          if (a.submit)
            run(
              "insert into tasks(node,handed) values(?,?) on conflict(node) do update set handed=excluded.handed",
              p.id, now(),
            );
          if (!sheets) return;
          run("update leaves set sheet=? where node=?", addSheet(JSON.stringify(sheets)), p.id);
          dropSheet(p.sheet);
        });
        return { rev: p.rev + 1, state, version };
      },
      withdraw(a) {
        const p = leaf(a.id);
        requireValue(!staff && p.owner === me.id);
        requireValue(p.state === "submitted", "Nur abgegebene Arbeiten lassen sich zurückziehen.", 409);
        requireValue(p.rev === a.rev, "Neuerer Stand vorhanden.", 409);
        requireValue(
          !get("select 1 from corrections where node=? and base=?", p.id, p.version),
          "Die Korrektur hat schon begonnen.",
          409,
        );
        atomic(() => {
          run("update leaves set state='open',rev=rev+1,updated=? where node=?", now(), p.id);
          run("update tasks set handed=null where node=?", p.id);
          markSeen(p.id);
        });
        return { rev: p.rev + 1, state: "open" };
      },
      // Due date of one student page, or of all copies of a template.
      setDue(a) {
        const p = leaf(a.id);
        requireValue(staff);
        const due = dueDate(a.due);
        const pages =
          p.area === "student"
            ? [p]
            : tree(p.course).live.filter((n) => n.area === "student" && n.kind === "page" && n.source === p.id);
        atomic(() => {
          for (const n of pages)
            run("insert into tasks(node,due) values(?,?) on conflict(node) do update set due=excluded.due", n.id, due);
        });
        return { count: pages.length };
      },
      seen(a) {
        requireValue(Array.isArray(a.ids) && a.ids.length <= 200, "Höchstens 200 Seiten auf einmal.", 400);
        atomic(() => {
          for (const id of a.ids) {
            const n = typeof id === "string" && get("select * from nodes where id=?", id);
            if (n && n.kind === "page" && mayRead(n) && !isDeleted(n.id)) markSeen(n.id);
          }
        });
        return {};
      },
      renameCourse(a) {
        run("update courses set title=? where id=?", str(a.title), owned(a.course).id);
        return {};
      },
      archiveCourse(a) {
        const c = owned(a.course);
        requireValue(typeof a.archived === "boolean", "Eingaben prüfen.", 400);
        atomic(() => {
          if (!a.archived) return run("delete from course_archive where course=?", c.id);
          run("insert or ignore into course_archive values(?,?)", c.id, now());
          run("delete from node_codes where node in (select id from nodes where course=?)", c.id);
        });
        return {};
      },
      // Library, preparation and default sections for a new school year. Nothing about people.
      copyCourse(a) {
        requireValue(staff && get("select 1 from courses where id=?", a.course) && manage(a.course));
        license.need(me, "courses");
        const title = str(a.title), id = uid();
        return atomic(() => {
          // A moved node may come before its parent.
          db.exec("PRAGMA defer_foreign_keys=ON");
          run("insert into courses values(?,?,?)", id, title, me.id);
          run("insert into standards select ?,title,pos from standards where course=?", id, a.course);
          const nodes = tree(a.course).live.filter((n) => n.area !== "student");
          const copies = new Map(nodes.map((n) => [n.id, uid()]));
          const leaves = new Map(
            all("select l.* from leaves l join nodes n on n.id=l.node where n.course=?", a.course).map((l) => [l.node, l]),
          );
          for (const n of nodes) {
            addNode({ ...n, id: copies.get(n.id), course: id, parent: copies.get(n.parent) });
            const l = leaves.get(n.id);
            if (!l) continue;
            const links = JSON.parse(l.links).map((k) => ({ ...k, target: copies.get(k.target) ?? null }));
            // The sheet is shared until one side changes its page.
            addLeaf(copies.get(n.id), l.sheet, { links: JSON.stringify(links), author: me.id, rev: 1 });
          }
          return { id };
        });
      },
      teachers() {
        requireValue(staff && me.org);
        return { teachers: all("select id,name from accounts where org=? and role='teacher' and disabled=0 order by name", me.org) };
      },
      coTeacher(a) {
        const c = owned(a.course);
        requireValue(typeof a.add === "boolean", "Eingaben prüfen.", 400);
        const u = get("select id,disabled from accounts where id=? and org=? and role='teacher'", a.user, me.org);
        // A locked account can still be taken out.
        requireValue(u && u.id !== c.owner && !(a.add && u.disabled), "Lehrkraft prüfen.", 400);
        run(
          a.add ? "insert or ignore into members values(?,?)" : "delete from members where course=? and user=?",
          c.id, u.id,
        );
        return {};
      },
      review(a) {
        const p = leaf(a.id);
        requireValue(staff);
        requireValue(
          ["returned", "reviewed"].includes(a.state) && p.state === "submitted",
          "Nur eingereichte Arbeiten können zurückgegeben werden.",
          409,
        );
        requireValue(p.rev === a.rev, "Neuerer Stand vorhanden.", 409);
        run(
          "update leaves set feedback=?,state=?,rev=rev+1,updated=? where node=?",
          str(a.feedback, 10000, true), a.state, now(), p.id,
        );
        return { rev: p.rev + 1, state: a.state };
      },
      correct(a) {
        const p = leaf(a.id);
        requireValue(staff && p.area === "student");
        const old = get("select rev from corrections where node=?", p.id)?.rev ?? 0;
        requireValue(old === a.rev, "Neuerer Stand der Korrektur vorhanden.", 409);
        requireValue(Number.isInteger(a.base) && a.base >= 0 && a.base <= p.version, "Fassung prüfen.", 400);
        const count = JSON.parse(get("select pages from sheets where id=?", p.sheet).pages).length;
        const content = JSON.stringify(workList(a.content, count).map((x) => ({ ...x, answer: "" })));
        run(
          "insert or replace into corrections values(?,?,?,?,?,?)",
          p.id, me.id, a.base, old + 1, now(), content,
        );
        return { rev: old + 1 };
      },
      saveGroup(a) {
        requireValue(staff && manage(a.course));
        const title = str(a.title);
        const students = new Set(
          all(
            "select u.id from users u join members m on m.user=u.id where m.course=? and u.role='student'",
            a.course,
          ).map((u) => u.id),
        );
        requireValue(
          Array.isArray(a.members) && a.members.every((m) => students.has(m)),
          "Gruppenmitglieder prüfen.",
          400,
        );
        return atomic(() => {
          const id = a.id ?? uid();
          if (a.id) {
            requireValue(run("update groups set title=? where id=? and course=?", title, id, a.course).changes);
            run("delete from group_members where grp=?", id);
          } else run("insert into groups values(?,?,?)", id, a.course, title);
          for (const m of new Set(a.members)) run("insert into group_members values(?,?)", id, m);
          return { id };
        });
      },
      deleteGroup(a) {
        const g = get("select * from groups where id=?", a.id ?? "");
        requireValue(g && staff && manage(g.course));
        atomic(() => {
          run("delete from group_members where grp=?", g.id);
          run("delete from groups where id=?", g.id);
        });
        return {};
      },
      standards(a) {
        requireValue(staff && manage(a.course));
        requireValue(Array.isArray(a.titles) && a.titles.length > 0 && a.titles.length <= 30, "Mindestens ein Abschnitt.", 400);
        const titles = [...new Set(a.titles.map((t) => str(t)))];
        atomic(() => {
          run("delete from standards where course=?", a.course);
          titles.forEach((t, i) => run("insert into standards values(?,?,?)", a.course, t, i));
          run(
            "update nodes set fixed=0 where course=? and area='student' and kind='section' and source is null",
            a.course,
          );
          for (const m of all("select user from members where course=?", a.course)) prepareBook(a.course, m.user);
        });
        return {};
      },
      distribute(a) {
        const top = read(a.id);
        requireValue(staff && top.area !== "student");
        const due = dueDate(a.due ?? null);
        const students = all(
          "select u.id,u.name from users u join members m on m.user=u.id where m.course=? and u.role='student' and u.disabled=0 order by u.name",
          top.course,
        );
        const groups = a.groups ?? [], users = a.users ?? [];
        requireValue(Array.isArray(groups) && Array.isArray(users), "Empfänger prüfen.", 400);
        const chosen = new Set(users);
        for (const g of groups) {
          requireValue(get("select 1 from groups where id=? and course=?", g, top.course), "Empfänger prüfen.", 400);
          for (const m of all("select user from group_members where grp=?", g)) chosen.add(m.user);
        }
        requireValue(users.every((u) => students.some((s) => s.id === u)), "Empfänger prüfen.", 400);
        const targets = students.filter((s) => a.all === true || chosen.has(s.id));
        const known = new Set(tree(top.course).live.map((n) => n.id));
        const parts = branch(top.id).filter((n) => known.has(n.id));
        const pages = parts.filter((n) => n.kind === "page");
        requireValue(targets.length && pages.length, "Keine Empfänger oder keine Seiten.", 400);
        const inside = new Set(parts.map((n) => n.id));
        const leaves = new Map(pages.map((n) => [n.id, get("select * from leaves where node=?", n.id)]));
        const reachable = (id) => {
          const n = known.has(id) && get("select area from nodes where id=?", id);
          return inside.has(id) || (n && n.area === "library");
        };
        const blocked = pages
          .filter((n) => JSON.parse(leaves.get(n.id).links).some((l) => !reachable(l.target)))
          .map((n) => n.title);
        const copyOf = (id, user) =>
          get(
            "select id from nodes where course=? and owner=? and source=? order by rowid desc limit 1",
            top.course, user, id,
          )?.id;
        const missing = (user) => (a.fresh ? pages : pages.filter((n) => !copyOf(n.id, user)));
        const count = targets.reduce((sum, s) => sum + missing(s.id).length, 0);
        if (a.check) return { recipients: targets, pages: pages.length, count, blocked };
        const section =
          top.kind === "page"
            ? str(a.section ?? get("select title from standards where course=? order by pos", top.course).title)
            : null;
        return atomic(() => {
          for (const s of targets) {
            const todo = missing(s.id);
            if (!todo.length) continue;
            const wanted = new Set(todo.map((n) => n.id));
            const made = new Map();
            // Parents first, so every copy finds its place.
            const copy = (n, parent) => {
              let id = n.kind === "page" ? null : copyOf(n.id, s.id);
              if (id && isDeleted(id)) id = null;
              if (n.kind !== "page" || wanted.has(n.id)) {
                id ??= addNode({
                  course: top.course, area: "student", owner: s.id, parent, kind: n.kind,
                  title: n.title, fixed: true, source: n.id,
                });
                made.set(n.id, id);
              }
              for (const child of parts) if (child.parent === n.id) copy(child, id);
            };
            copy(top, section && rootSection(top.course, "student", s.id, section));
            for (const n of todo) {
              const l = leaves.get(n.id);
              const links = JSON.parse(l.links).map((k) => ({
                ...k,
                target: made.get(k.target) ?? (inside.has(k.target) ? copyOf(k.target, s.id) : k.target),
              }));
              addLeaf(made.get(n.id), l.sheet, { links: JSON.stringify(links), author: me.id, state: "open" });
              if (due) run("insert into tasks(node,due) values(?,?)", made.get(n.id), due);
            }
          }
          return { count, recipients: targets.length };
        });
      },
    };
    return { ops, manage, prepareBook };
  }
  handler.codes = (f) => (shareCode = f);
  return handler;
}
