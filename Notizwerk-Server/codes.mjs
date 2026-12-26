// A page, section or folder of a course for everybody who knows its code, until a set time.
import { randomInt } from "node:crypto";
import { bad, limiter, now, requireValue, visitor } from "./checks.mjs";

// Without characters that look alike on a projector.
const letters = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const clean = (x) => (typeof x === "string" ? x.toUpperCase().replace(/[\s-]/g, "") : "");
const wrong = "Dieser Code gilt nicht oder ist abgelaufen.";

export function codes({ db, get, all, run, atomic, license }) {
  db.exec(`CREATE TABLE IF NOT EXISTS node_codes(node TEXT PRIMARY KEY REFERENCES nodes(id) ON DELETE CASCADE,
   code TEXT UNIQUE NOT NULL,expires INTEGER NOT NULL,author TEXT NOT NULL REFERENCES users(id));`);
  const count = limiter();

  // For teachers of the course. Works of students are never shown.
  const ops = (me, shared) => {
    const own = (id) => {
      const n = shared(id);
      requireValue(me.role !== "student" && n.area !== "student", "Schülerhefte lassen sich nicht mit Code zeigen.");
      return n;
    };
    const state = (id) =>
      get("select code,expires from node_codes where node=? and expires>?", id, now()) ?? { code: null, expires: null };
    return {
      code: (a) => state(own(a.id).id),
      setCode(a) {
        const n = own(a.id);
        license.need(me, "codes");
        requireValue(!get("select 1 from course_archive where course=?", n.course), "Der Kurs ist archiviert.", 409);
        const code = a.code ? clean(a.code) : Array.from({ length: 8 }, () => letters[randomInt(letters.length)]).join("");
        requireValue(/^[\p{L}\p{N}]{8,40}$/u.test(code), "Der Code braucht 8 bis 40 Buchstaben oder Ziffern.", 400);
        requireValue(
          Number.isSafeInteger(a.expires) && a.expires > now() && a.expires <= now() + 366 * 86400,
          "Das Ablaufdatum muss in der Zukunft liegen, höchstens ein Jahr.",
          400,
        );
        // Trying codes here must not tell which ones other people use.
        const back = count("own" + me.id, 20);
        const result = atomic(() => {
          run("delete from node_codes where expires<=?", now());
          requireValue(
            !get("select 1 from node_codes where code=? and node!=?", code, n.id),
            "Dieser Code ist schon vergeben. Bitte einen anderen wählen.",
            409,
          );
          run("insert or replace into node_codes values(?,?,?,?)", n.id, code, a.expires, me.id);
          return state(n.id);
        });
        back();
        return result;
      },
      endCode(a) {
        run("delete from node_codes where node=?", own(a.id).id);
        return {};
      },
    };
  };

  // Checked with every request, so changes and the end apply at once.
  function visit(a, req) {
    // Only wrong codes count, a whole class can come in behind one address.
    const back = [count(visitor(req), 40), count("", 2000)];
    const c = get(
      `select c.node,c.expires,n.course,n.area from node_codes c join nodes n on n.id=c.node join accounts u on u.id=c.author
       join courses k on k.id=n.course where c.code=? and c.expires>? and u.disabled=0 and n.area!='student'
       and not exists(select 1 from course_archive x where x.course=k.id)
       and ((u.role='admin' and exists(select 1 from people p where p.user=k.owner and p.org=u.org)) or (u.role='teacher' and (k.owner=u.id or exists(select 1 from members m where m.course=k.id and m.user=u.id))))`,
      clean(a.code),
      now(),
    );
    // Deleted here or further up.
    const gone =
      c &&
      get(
        `with recursive up(id,parent,deleted) as (select id,parent,deleted from nodes where id=?
         union select n.id,n.parent,n.deleted from nodes n join up on n.id=up.parent) select 1 from up where deleted is not null`,
        c.node,
      );
    if (!c || gone) bad(wrong, 401);
    for (const f of back) f();
    const list = all(
      `with recursive b(id) as (select ? union select n.id from nodes n join b on n.parent=b.id where n.deleted is null)
       select n.id,n.parent,n.kind,n.title from nodes n join b on b.id=n.id order by n.pos,n.rowid`,
      c.node,
    );
    return { ...c, list };
  }
  const open = {
    openCode(a, req) {
      const { node, expires, list } = visit(a, req);
      const top = list.find((n) => n.id === node);
      return {
        book: top.kind === "page" ? "" : node,
        title: top.title,
        left: expires - now(),
        nodes: list.filter((n) => n.kind !== "page"),
        order: list.map((n) => n.id),
        pages: list.filter((n) => n.kind === "page").map((n) => ({ id: n.id, node: n.parent, title: n.title, text: "" })),
      };
    },
    codePage(a, req) {
      const { list } = visit(a, req);
      const inside = new Set(list.filter((n) => n.kind === "page").map((n) => n.id));
      requireValue(inside.has(a.id), "Seite nicht gefunden.", 404);
      const l = get("select l.links,s.pages from leaves l join sheets s on s.id=l.sheet where l.node=?", a.id);
      return {
        pages: JSON.parse(l.pages).map((p) => ({ image: p.image, body: p.body, landscape: p.landscape })),
        links: JSON.parse(l.links).filter((k) => inside.has(k.target)),
      };
    },
  };
  return { ops, open };
}
