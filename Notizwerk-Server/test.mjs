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
    let cookie = "";
    return async (op, data = {}, status = 200, origin = url) => {
      const r = await fetch(url + "/api", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Notizwerk": "1",
          cookie,
          origin,
        },
        body: JSON.stringify({ op, ...data }),
      });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      if (r.headers.has("set-cookie"))
        cookie = r.headers.get("set-cookie").split(";")[0];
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
  await a("users", {}, 403);
  await teacher("createUser", {}, 403);
  const course = (await teacher("createCourse", { title: "Chemie 9" })).id;
  const id = async (c) => (await c("me")).user.id,
    anna = await id(a),
    ben = await id(b);
  for (const user of [anna, ben])
    await teacher("member", { course, user, add: true });
  await other("course", { course }, 403);
  await a("section", { course }, 403);
  const section = (await teacher("section", { course, title: "Alkane" })).id;
  const publish = (title) =>
    teacher("publish", { section, title, pages: [{ title, body: "Zeichne" }] });
  const material = (await publish("Ethan")).id;
  await publish("Butan");
  assert.equal(
    (await teacher("distribute", { section, students: [anna], material }))
      .count,
    1,
  );
  assert.equal((await b("course", { course })).jobs.length, 0);
  assert.equal((await teacher("distribute", { section })).count, 3);
  assert.equal((await teacher("distribute", { section })).count, 0);
  const j = (await a("course", { course })).jobs[0].id;
  for (const c of [b, other]) await c("job", { id: j }, 403);
  const content = [
    {
      answer: "Meine Lösung",
      strokes: [
        {
          points: [
            [0, 0],
            [1, 1],
          ],
          color: "#003366",
          width: 3,
        },
      ],
    },
  ];
  const save = { id: j, rev: 0, content };
  await b("save", save, 403);
  await a("save", save);
  await a("save", save, 409);
  assert.equal(
    (await teacher("job", { id: j })).content[0].answer,
    "Meine Lösung",
  );
  await a("save", { ...save, rev: 1, submit: true });
  await a("save", { ...save, rev: 2 }, 409);
  const review = { id: j, rev: 2, state: "returned", feedback: "Prüfe C2" };
  await b("review", review, 403);
  await teacher("review", review);
  await a("save", { ...save, rev: 3, submit: true });
  await teacher("review", { ...review, rev: 4, state: "reviewed" });
  await teacher("member", { course, user: anna, add: false });
  await a("job", { id: j }, 403);
  await teacher("member", { course, user: anna, add: true });
  await admin("disable", { user: ben, disabled: true });
  await b("me", {}, 401);
  await stop();
  await boot();
  assert.equal((await a("job", { id: j })).job.state, "reviewed");
  await admin("reset", { user: anna, password: randomUUID() });
  await a("me", {}, 401);
});
