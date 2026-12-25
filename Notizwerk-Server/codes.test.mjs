import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { randomUUID } from "node:crypto";
import { DatabaseSync } from "node:sqlite";

test("Kursseiten mit Code: Rechte, Umfang, Ablauf", async (t) => {
  const directory = mkdtempSync(tmpdir() + "/nw-code-"), password = randomUUID();
  const srv = await app({ directory, admin: "admin", password, local: true });
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  t.after(async () => {
    srv.closeAllConnections();
    await new Promise((ok) => srv.close(ok));
    rmSync(directory, { recursive: true });
  });
  const client = () => {
    const jar = new Map();
    return async (op, data = {}, status = 200, from = "10.0.0.1") => {
      const r = await fetch(`http://127.0.0.1:${srv.address().port}/api`, {
        method: "POST",
        headers: { "X-Notizwerk": "1", "X-Forwarded-For": from, "Content-Type": "application/json", cookie: [...jar].map((x) => x.join("=")).join("; ") },
        body: JSON.stringify({ op, api: 2, ...data }),
      });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      for (const x of r.headers.getSetCookie()) jar.set(...x.split(";")[0].split("="));
      return v;
    };
  };
  const admin = client();
  await admin("login", { login: "admin", password });
  const person = async (login, role) => {
    const first = randomUUID(), pass = randomUUID(), c = client();
    await admin("createUser", { login, name: login, role, password: first });
    await c("login", { login, password: first });
    await c("password", { current: first, password: pass });
    c.id = (await admin("users")).users.find((u) => u.login === login).id;
    return c;
  };
  const teacher = await person("lehrer", "teacher"), other = await person("fremd", "teacher"), anna = await person("anna", "student");
  // Accounts of teachers and passwords stay with the administration.
  const start = randomUUID();
  await teacher("createUser", { login: "x1", name: "X", role: "teacher", password: start }, 403);
  await teacher("createUser", { login: "x2", name: "X", role: "admin", password: start }, 403);
  await anna("createUser", { login: "x3", name: "X", role: "student", password: start }, 403);
  await teacher("reset", { user: anna.id, password: start }, 403);
  await teacher("disable", { user: anna.id, disabled: true }, 403);
  const guest = client(), now = () => Math.floor(Date.now() / 1000), hour = () => now() + 3600;
  const { id: course } = await teacher("createCourse", { title: "Chemie 9b" });
  await teacher("member", { course, user: anna.id, add: true });
  // Lists of pupils: created once, sorted into the course, nobody mixed up.
  const add = async (who, list, more = {}, status = 200) => (await who("createUsers", { list, ...more }, status)).list;
  await add(anna, [{ name: "X" }], {}, 403);
  await add(other, [{ name: "X" }], { course }, 403);
  await add(teacher, [], {}, 400);
  await add(teacher, Array(26).fill({ name: "X" }), {}, 400);
  const [mia, tom, tom2] = await add(teacher, [{ name: "Müller,  Mia", class: "7b" }, { name: "Tom Groß", class: "7b" }, { name: "Tom Groß", class: "7b" }], { course });
  assert.deepEqual([mia.login, tom.login, tom2.known, tom2.password], ["mia.mueller", "tom.gross", true, undefined]);
  const newcomer = client();
  assert.equal((await newcomer("login", { login: mia.login, password: mia.password })).user.reset, true);
  const second = (await add(teacher, [{ name: "Tom Groß", class: "8a" }], { again: true }))[0];
  assert.equal(second.login, "tom.gross2");
  // Two with this name: only the class tells them apart.
  assert.equal((await add(teacher, [{ name: "Tom Groß" }], { course }))[0].unclear, true);
  assert.equal((await add(teacher, [{ name: "Tom Groß", class: "8A" }], { course }))[0].login, "tom.gross2");
  // A new school year is up to the administration.
  assert.equal((await add(teacher, [{ name: "Müller, Mia", class: "8b" }], { move: true }))[0].unclear, true);
  assert.equal((await add(admin, [{ name: "Müller, Mia", class: "8b" }], { move: true }))[0].known, true);
  const seen = (await other("users")).users;
  assert.equal(seen.find((u) => u.login === mia.login).class, "8b", "alle Lehrkräfte sehen alle Lernenden");
  assert.ok(seen.every((u) => u.role === "student"));
  await anna("users", {}, 403);
  await teacher("setClass", { user: anna.id, class: "9b" }, 403);
  await admin("setClass", { user: anna.id, class: "9b" });
  // Many at once: all or nobody.
  const ids = seen.filter((u) => u.login.startsWith("tom") || u.login.startsWith("mia")).map((u) => u.id);
  await teacher("member", { course, users: ids, add: false });
  await teacher("member", { course, users: [...ids, other.id], add: true }, 403);
  assert.equal((await teacher("course", { course })).members.length, 1);
  await teacher("member", { course, users: ids, add: true });
  assert.equal((await teacher("course", { course })).members.length, 4);
  await teacher("member", { course, users: ids, add: false });
  const make = async (title, parent, area = "library", kind = "page", links = []) =>
    (await teacher("createNode", { course, area, parent, kind, title, ...(kind === "page" ? { pages: [{ title, body: "Aufgabe " + title }], links } : {}) })).id;
  const part = await make("Alkane", null, "library", "section");
  const secret = await make("Lösung", null, "prep");
  const ethan = await make("Ethan", part);
  const propan = await make("Propan", part, "library", "page", [ethan, secret].map((target) => ({ page: 0, x: 0, y: 0, w: 0.1, h: 0.1, target })));

  // Only teachers of this course, never a student's page.
  await other("setCode", { id: ethan, expires: hour() }, 403);
  await anna("setCode", { id: ethan, expires: hour() }, 403);
  await anna("code", { id: ethan }, 403);
  await teacher("distribute", { id: ethan, all: true });
  const work = (await teacher("course", { course })).nodes.find((n) => n.owner === anna.id && n.kind === "page").id;
  await teacher("setCode", { id: work, expires: hour() }, 403);
  for (const expires of [now() - 1, now() + 400 * 86400, "morgen", null]) await teacher("setCode", { id: ethan, expires }, 400);
  await teacher("setCode", { id: ethan, code: "kurz", expires: hour() }, 400);

  // One page.
  const { code } = await teacher("setCode", { id: ethan, expires: hour() });
  assert.match(code, /^[A-Z2-9]{8}$/);
  assert.deepEqual((await guest("openCode", { code: code.toLowerCase().slice(0, 4) + "-" + code.slice(4) })).pages.map((p) => p.title), ["Ethan"]);
  assert.equal((await guest("codePage", { code, id: ethan })).pages[0].body, "Aufgabe Ethan");
  await guest("codePage", { code, id: propan }, 404);
  await guest("codePage", { code, id: work }, 404);
  await guest("page", { id: ethan }, 401);
  assert.equal((await teacher("course", { course })).nodes.filter((n) => n.shown).length, 1);
  assert.ok(!JSON.stringify(await anna("course", { course })).includes("shown"));

  // A section with an own code. Links lead only to what is shown.
  await teacher("setCode", { id: part, code, expires: hour() }, 409);
  await teacher("setCode", { id: part, code: "Alkane 2026", expires: hour() });
  const all = await guest("openCode", { code: "alkane2026" });
  assert.deepEqual([all.title, all.pages.length, all.nodes.length], ["Alkane", 2, 1]);
  assert.deepEqual((await guest("codePage", { code: "ALKANE2026", id: propan })).links.map((l) => l.target), [ethan]);
  await teacher("deleteNode", { id: propan });
  assert.equal((await guest("openCode", { code: "alkane2026" })).pages.length, 1);
  await teacher("deleteNode", { id: part });
  await guest("openCode", { code: "alkane2026" }, 401);
  await guest("openCode", { code }, 401);
  await teacher("restoreNode", { id: part });

  // Ending, changing, running out.
  const next = (await teacher("setCode", { id: ethan, expires: hour() })).code;
  await guest("codePage", { code, id: ethan }, 401);
  await guest("openCode", { code: next });
  await teacher("setCode", { id: ethan, code: next, expires: now() + 2 });
  await guest("openCode", { code: next });
  await new Promise((ok) => setTimeout(ok, 2100));
  await guest("codePage", { code: next, id: ethan }, 401);
  assert.equal((await teacher("code", { id: ethan })).code, null);
  await teacher("endCode", { id: part });
  await guest("openCode", { code: "alkane2026" }, 401);

  // Ends with the rights of the teacher.
  const last = (await teacher("setCode", { id: ethan, expires: hour() })).code;
  await admin("disable", { user: teacher.id, disabled: true });
  await guest("openCode", { code: last }, 401);
  await admin("disable", { user: teacher.id, disabled: false });
  const db = new DatabaseSync(directory + "/kurse.sqlite");
  db.exec("PRAGMA busy_timeout=2000");
  db.prepare("update courses set owner=? where id=?").run(other.id, course);
  await guest("openCode", { code: last }, 401);
  db.prepare("update courses set owner=? where id=?").run(teacher.id, course);
  db.close();

  // A class at once is fine, guessing is not.
  await Promise.all(Array.from({ length: 60 }, () => client()("openCode", { code: last }, 200, "10.0.0.2")));
  for (let i = 0; i < 40; i++) await guest("openCode", { code: "FALSCH" + (1000 + i) }, 401, "10.0.0.3");
  await guest("openCode", { code: last }, 429, "10.0.0.3");
  await guest("openCode", { code: last }, 200, "10.0.0.4");
});
