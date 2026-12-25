import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { randomUUID } from "node:crypto";
test("Klassenbuch mit getrennten Konten und Neustart", async (t) => {
  const directory = mkdtempSync(tmpdir() + "/nw-"),
    password = randomUUID(),
    next = randomUUID();
  let srv, url;
  async function boot() {
    srv = await app({ directory, admin: "admin", password, local: true });
    await new Promise((ok, no) =>
      srv.once("error", no).listen(0, "127.0.0.1", ok),
    );
    url = "http://127.0.0.1:" + srv.address().port;
  }
  const stop = () => new Promise((ok) => srv.close(ok));
  t.after(async () => {
    if (srv.listening) await stop();
    rmSync(directory, { recursive: true });
  });
  await boot();
  for (const file of [
    "/",
    "/style.css",
    "/app.js",
    "/aqua/notebook.svg",
    "/aqua/modern.svg",
    "/aqua/tide.svg",
    "/aqua/pen.svg",
    "/pdf.mjs",
    "/pdf.worker.mjs",
    "/health",
  ])
    assert.equal((await fetch(url + file)).status, 200);
  function client() {
    const jar = new Map();
    return async (op, data = {}, status = 200, origin = url) => {
      const r = await fetch(url + "/api", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Notizwerk": "1",
          cookie: [...jar].map((x) => x.join("=")).join("; "),
          origin,
        },
        body: JSON.stringify({ op, api: 2, ...data }),
      });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      for (const x of r.headers.getSetCookie())
        jar.set(...x.split(";")[0].split("="));
      return v;
    };
  }
  const admin = client(),
    teacher = client(),
    a = client(),
    b = client(),
    other = client();
  await admin(
    "login",
    { login: "admin", password },
    403,
    "https://other.invalid",
  );
  await admin("login", { login: "admin", password });
  for (const [login, c, role] of [
    ["lehrer", teacher, "teacher"],
    ["anna", a, "student"],
    ["ben", b, "student"],
    ["extern", other, "teacher"],
  ]) {
    await admin("createUser", { login, name: login, role, password });
    await c("login", { login, password });
    await c("courses", {}, 403);
    await c("password", { current: password, password: next });
  }
  const stranger = client();
  for (let i = 0; i < 12; i++)
    await stranger("login", { login: "lehrer", password: "x".repeat(12) }, 401);
  await stranger("login", { login: "lehrer", password: next }, 429);
  await teacher("login", { login: "lehrer", password: next });
  await b("login", { login: "lehrer", password: next }, 429);
  await a("users", {}, 403);
  await teacher("createUser", {}, 403);
  const course = (await teacher("createCourse", { title: "Chemie 9" })).id;
  const id = async (c) => (await c("me")).user.id,
    anna = await id(a),
    ben = await id(b);
  for (const user of [anna, ben])
    await teacher("member", { course, user, add: true });
  const cleo = client(),
    login = "cleo";
  await admin("createUser", { login, name: login, role: "student", password });
  await cleo("login", { login, password });
  await cleo("password", { current: password, password: next });

  // Old apps get a clear request to update.
  await teacher("course", { course, api: undefined }, 426);

  const see = async (c) => (await c("course", { course })).nodes;
  const named = async (c, title, area) =>
    (await see(c)).filter((n) => n.title === title && (!area || n.area === area));
  const make = (c, kind, title, at, status) =>
    c("createNode", { course, kind, title, ...at, ...(kind === "page" && { pages: [{ title }] }) }, status);

  // Every student starts with the default section. Others are invisible.
  assert.equal((await named(a, "Allgemein"))[0].owner, anna);
  assert.equal((await see(a)).length, 1);
  assert.equal((await see(teacher)).filter((n) => n.fixed).length, 2);
  for (const c of [other, cleo]) await c("course", { course }, 403);
  const annas = await a("course", { course });
  assert.deepEqual([annas.members, annas.groups, annas.trash, annas.course.owner], [[], [], [], undefined]);

  // Library and preparation.
  const prep = (await make(teacher, "folder", "Planung", { area: "prep" })).id;
  const alkane = (await make(teacher, "section", "Alkane", { parent: prep })).id;
  const ethan = await make(teacher, "page", "Ethan", { parent: alkane });
  const secret = await make(teacher, "page", "Geheim", { area: "prep" });
  await make(teacher, "section", "Falsch", { parent: alkane }, 400);
  await make(other, "folder", "X", { area: "prep" }, 403);
  await make(a, "folder", "X", { parent: prep }, 403);
  for (const id of [ethan.id, alkane, "gibt-es-nicht"]) await a("page", { id }, 403);
  assert.equal((await see(a)).length, 1);
  // Moving a folder publishes the whole branch and nothing beside it.
  await teacher("moveNode", { id: prep, area: "library", parent: null });
  assert.equal((await a("page", { id: ethan.id })).page.title, "Ethan");
  await a("page", { id: secret.id }, 403);
  await a("find", { id: secret.id }, 403);
  assert.equal((await a("find", { id: ethan.id })).course, course);
  await teacher("moveNode", { id: prep, parent: alkane }, 400);
  const nested = (await make(teacher, "book", "Heft", { parent: prep })).id;
  await teacher("moveNode", { id: prep, parent: nested }, 400);
  for (const c of [a, other]) {
    await c("moveNode", { id: prep, area: "library", parent: null }, 403);
    await c("renameNode", { id: prep, title: "X" }, 403);
    await c("deleteNode", { id: prep }, 403);
  }
  const chosen = randomUUID();
  assert.equal((await make(teacher, "page", "Von der App", { area: "prep", id: chosen })).id, chosen);
  await make(a, "page", "Doppelt", { id: chosen }, 409);
  await make(a, "page", "Falsch", { id: "x" }, 400);
  await teacher("deleteNode", { id: chosen });
  // Order.
  const second = (await make(teacher, "folder", "Zweiter", { area: "library" })).id;
  await teacher("moveNode", { id: second, area: "library", before: prep });
  assert.deepEqual((await see(teacher)).filter((n) => n.area === "library" && !n.parent).map((n) => n.id), [second, prep]);

  // Automatic update of the original.
  const update = { id: ethan.id, rev: 1, title: "Ethan 2", pages: [{ title: "Ethan 2" }],
    links: [{ page: 0, x: 0, y: 0, w: 0.5, h: 0.1, target: secret.id }] };
  await a("putPage", update, 403);
  await other("putPage", update, 403);
  await teacher("putPage", update);
  await teacher("putPage", update, 409);
  await teacher("putPage", { ...update, rev: 2, links: [{ page: 0, x: 2, y: 0, w: 1, h: 1, target: null }] }, 400);
  await admin("putPage", { ...update, rev: 2 }, 403);

  // A deleted folder hides everything below it, also through the direct address.
  await teacher("deleteNode", { id: prep });
  await a("page", { id: ethan.id }, 403);
  assert.equal((await named(a, "Ethan 2")).length, 0);
  assert.equal((await teacher("course", { course })).trash[0].id, prep);
  await a("restoreNode", { id: prep }, 403);
  await teacher("restoreNode", { id: prep });
  assert.equal((await a("page", { id: ethan.id })).page.rev, 2);

  // Groups may overlap. Everybody gets one copy.
  const one = (await teacher("saveGroup", { course, title: "Eins", members: [anna, ben] })).id;
  const two = (await teacher("saveGroup", { course, title: "Zwei", members: [anna] })).id;
  await teacher("saveGroup", { course, title: "Drei", members: [await id(cleo)] }, 400);
  await a("saveGroup", { course, title: "X", members: [] }, 403);
  await other("deleteGroup", { id: one }, 403);
  const send = { id: ethan.id, groups: [one, two], section: "Hausaufgaben" };
  const plan = await teacher("distribute", { ...send, check: true });
  assert.deepEqual([plan.count, plan.recipients.length, plan.blocked], [2, 2, ["Ethan 2"]]);
  assert.equal((await named(a, "Hausaufgaben")).length, 0, "Prüfen legt nichts an");
  assert.equal((await teacher("distribute", send)).count, 2);
  assert.equal((await teacher("distribute", send)).count, 0);
  assert.equal((await teacher("distribute", { ...send, fresh: true, groups: [two] })).count, 1);
  await a("distribute", send, 403);
  await other("distribute", send, 403);
  await teacher("distribute", { id: ethan.id, users: [await id(cleo)] }, 400);
  const mine = (await named(a, "Ethan 2", "student"))[0];
  assert.equal(mine.fixed, true);
  assert.equal(mine.source, undefined);
  assert.equal((await see(b)).filter((n) => n.owner && n.owner !== ben).length, 0);
  // Later members only get what is missing, the template may change meanwhile.
  await teacher("member", { course, user: await id(cleo), add: true });
  await teacher("putPage", { ...update, rev: 2, title: "Neu", pages: [{ title: "Neu" }, { title: "Neu" }] });
  assert.equal((await teacher("distribute", { id: ethan.id, all: true, section: "Hausaufgaben" })).count, 1);
  assert.equal((await a("page", { id: mine.id })).pages.length, 1);

  // A distributed folder keeps its outline. Links lead to the copies of the same person.
  const quiz = await make(teacher, "page", "Quiz", { parent: nested });
  const hint = await teacher("createNode", { course, kind: "page", title: "Hinweis", parent: nested, pages: [{ title: "H" }],
    links: [{ page: 0, x: 0, y: 0, w: 1, h: 1, target: quiz.id }] });
  assert.equal((await teacher("distribute", { id: nested, users: [ben] })).count, 2);
  const copies = (await see(b)).filter((n) => n.area === "student");
  const book = copies.find((n) => n.kind === "book");
  const copy = copies.find((n) => n.title === "Hinweis");
  assert.equal(copy.parent, book.id);
  const target = (await b("page", { id: copy.id })).links[0].target;
  assert.equal(target, copies.find((n) => n.title === "Quiz").id);
  await a("page", { id: target }, 403);
  await make(teacher, "page", "Nachtrag", { parent: nested });
  assert.equal((await teacher("distribute", { id: nested, users: [ben] })).count, 1);
  assert.equal((await named(b, "Heft", "student")).length, 1);
  await teacher("deleteNode", { id: hint.id });
  assert.equal((await b("page", { id: copy.id })).page.title, "Hinweis", "Kopie überlebt die Vorlage");

  // Students shape their own book but not what they were given.
  const folder = (await make(a, "folder", "Mein Ordner", {})).id;
  const note = await make(a, "page", "Meine Seite", { parent: folder });
  await a("renameNode", { id: folder, title: "Umbenannt" });
  await a("renameNode", { id: mine.id, title: "X" }, 403);
  await a("deleteNode", { id: mine.id }, 403);
  await a("deleteNode", { id: mine.parent }, 403);
  await a("moveNode", { id: note.id, parent: null });
  for (const c of [b, other]) await c("page", { id: note.id }, 403);
  for (const op of ["renameNode", "deleteNode", "moveNode"])
    await teacher(op, { id: note.id, title: "X", area: "prep" }, 403);
  await b("moveNode", { id: note.id, parent: null }, 403);

  // Own pages may grow, distributed ones keep their sheets.
  const two_ = { rev: 0, sheets: [{ title: "1" }, { title: "2" }], content: [{ answer: "a" }, { answer: "b" }] };
  await a("save", { id: note.id, ...two_ });
  assert.equal((await a("page", { id: note.id })).pages.length, 2);
  await a("save", { id: mine.id, ...two_ }, 400);

  // Work, hand in, correct.
  const j = mine.id;
  const content = [{ answer: "Meine Lösung", strokes: [{ points: [[0, 0], [1, 1]], color: "#003366", width: 3 }] }];
  const save = { id: j, rev: 0, content };
  for (const c of [b, teacher]) await c("save", save, 403);
  assert.equal((await a("save", save)).version, 1);
  await a("save", save, 409);
  const red = [{ strokes: [{ points: [[0, 1], [1, 0]], color: "#cc0000", width: 3 }], answer: "darf nicht" }];
  const correct = { id: j, rev: 0, base: 1, content: red };
  for (const c of [a, b, other]) await c("correct", correct, 403);
  await teacher("correct", correct);
  await teacher("correct", correct, 409);
  await teacher("correct", { ...correct, rev: 1, base: 9 }, 400);
  let seen = await a("page", { id: j });
  assert.equal(seen.content[0].answer, "Meine Lösung");
  assert.equal(seen.content[0].strokes.length, 1);
  assert.equal(seen.correction.content[0].strokes[0].color, "#cc0000");
  assert.equal(seen.correction.content[0].answer, "");
  assert.equal((await a("save", { ...save, rev: 1, submit: true })).version, 1);
  assert.equal((await a("page", { id: j })).correction.stale, false);
  await a("save", { ...save, rev: 2 }, 409);
  const review = { id: j, rev: 2, state: "returned", feedback: "Prüfe C2" };
  for (const c of [b, other]) await c("review", review, 403);
  await teacher("review", review);
  await a("save", { ...save, rev: 3, content: [{ answer: "Neu" }], submit: true });
  assert.equal((await a("page", { id: j })).correction.stale, true);
  await teacher("review", { ...review, rev: 4, state: "reviewed" });

  // Default sections.
  await a("standards", { course, titles: ["X"] }, 403);
  await teacher("standards", { course, titles: ["Mitschrift", "Hausaufgaben"] });
  assert.equal((await named(b, "Mitschrift"))[0].fixed, true);
  assert.equal((await named(b, "Hausaufgaben")).length, 1);
  await a("deleteNode", { id: (await named(a, "Allgemein"))[0].id });
  await a("deleteNode", { id: (await named(a, "Mitschrift"))[0].id }, 403);

  // Leaving and returning keeps the book.
  await teacher("member", { course, user: anna, add: false });
  await a("page", { id: j }, 403);
  await make(a, "page", "Entfernt", {}, 403);
  await teacher("member", { course, user: anna, add: true });
  assert.equal((await a("page", { id: j })).feedback, "Prüfe C2");
  await admin("disable", { user: ben, disabled: true });
  await b("me", {}, 401);
  assert.equal((await teacher("distribute", { id: secret.id, all: true })).recipients, 2);
  await stop();
  await boot();
  assert.equal((await a("page", { id: j })).page.state, "reviewed");
  await admin("reset", { user: anna, password: randomUUID() });
  await a("me", {}, 401);
});
