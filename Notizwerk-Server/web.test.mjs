import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { createHash, randomUUID } from "node:crypto";
import { DatabaseSync } from "node:sqlite";

test("Hefte im Browser: Anmeldung, Passwort je Heft, nur Lehrkräfte", async (t) => {
  const directory = mkdtempSync(tmpdir() + "/nw-web-"), password = randomUUID();
  const srv = await app({ directory, admin: "admin", password, local: true });
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  t.after(async () => {
    srv.closeAllConnections();
    await new Promise((ok) => srv.close(ok));
    rmSync(directory, { recursive: true });
  });
  const url = "http://127.0.0.1:" + srv.address().port;
  const client = () => {
    const jar = new Map();
    const headers = (more) => ({ "X-Notizwerk": "1", cookie: [...jar].map((x) => x.join("=")).join("; "), ...more });
    const call = async (op, data = {}, status = 200) => {
      const r = await fetch(url + "/api", { method: "POST", headers: headers({ "Content-Type": "application/json" }), body: JSON.stringify({ op, api: 2, ...data }) });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      for (const x of r.headers.getSetCookie()) jar.set(...x.split(";")[0].split("="));
      return v;
    };
    call.get = (path) => fetch(url + path, { headers: headers() });
    call.put = (hash, body) => fetch(`${url}/blob?hash=${hash}&offset=0&size=${body.length}`, { method: "POST", headers: headers(), body });
    return call;
  };
  const admin = client();
  await admin("login", { login: "admin", password });
  const person = async (login, role) => {
    const first = randomUUID(), pass = randomUUID(), c = client();
    await admin("createUser", { login, name: login, role, password: first });
    await c("login", { login, password: first });
    await c("password", { current: first, password: pass });
    return c;
  };
  const [teacher, other, pupil] = [await person("lehrer", "teacher"), await person("zweite", "teacher"), await person("anna", "student")];
  const file = Buffer.from("%PDF-1.4 Seite"), hash = createHash("sha256").update(file).digest("hex");
  async function fill(c, title) {
    const book = randomUUID(), page = randomUUID(), part = randomUUID();
    const { born } = await c("bookOn", { book, title });
    await c("push", { book, born, title, entries: [
      { id: book, kind: "node", base: 0, body: JSON.stringify({ v: 1, node: { id: book, title, kind: "book" } }), files: [] },
      { id: part, kind: "node", base: 0, body: JSON.stringify({ v: 1, node: { id: part, parent: book.toUpperCase(), title: "Teil", kind: "section" } }), files: [] },
      { id: page, kind: "page", base: 0, body: JSON.stringify({ v: 1, page: { items: [{ value: "GEHEIM", hidden: true }] } }), files: [] },
    ] });
    await c("webViews", { book }, 404);
    await c("webOn", { book, on: true });
    const view = { id: page, source: "a1", title: "Zelle", node: part, text: "Mitochondrium", hash };
    await c("putViews", { book, pages: [{ ...view, hash: "0".repeat(64) }] }, 409);
    assert.equal((await c.put(hash, file)).status, 200);
    await c("putViews", { book, pages: [view] });
    return { book, page, part, born };
  }
  const a = await fill(teacher, "Bio 9"), b = await fill(teacher, "Chemie 9");
  assert.deepEqual((await teacher("webViews", { book: a.book })).views, [{ id: a.page, source: "a1" }]);

  // After signing in, only the own ones.
  assert.deepEqual((await teacher("webState")).books.map((x) => x.title), ["Bio 9", "Chemie 9"]);
  assert.deepEqual((await other("webState")).books, []);
  await other("webBook", { book: a.book }, 404);
  assert.equal((await other.get(`/view?book=${a.book}&page=${a.page}`)).status, 404);
  const own = await teacher("webBook", { book: a.book });
  assert.equal(own.nodes.find((n) => n.id === a.part).parent, a.book);
  assert.ok(!JSON.stringify(own).includes("GEHEIM"), "Rohinhalt darf nicht hinaus");
  const r = await teacher.get(`/view?book=${a.book}&page=${a.page}`);
  assert.equal(r.headers.get("content-type"), "application/pdf");
  assert.equal(r.headers.get("x-robots-tag"), "noindex, nofollow");
  assert.deepEqual(Buffer.from(await r.arrayBuffer()), file);

  // The owner gets the content to write on it, and what the picture shows until the app sends the next one.
  const load = (c = teacher, status) => c("webPage", { book: a.book, id: a.page }, status);
  await load(other, 404);
  await load(client(), 401);
  assert.deepEqual([(await load()).picture, (await load()).shown], [true, null], "Ältere App ohne Angaben");
  const sheets = JSON.stringify([{ box: [0, 0, 595, 842], items: ["A"] }]);
  const view = (rev, source) => teacher("putViews", { book: a.book, pages: [{ id: a.page, source, title: "Zelle", node: a.part, text: "", hash, rev, sheets }] });
  const first = await load();
  await view(first.rev, "a2");
  assert.deepEqual((await load()).shown, { sheets, body: first.body });
  const put = (base, body) => teacher("push", { book: a.book, born: own.born, entries: [{ id: a.page, kind: "page", base, body, files: [] }] });
  const next = (await put(first.rev, '{"v":1,"page":{"name":"Zwei"}}')).results[0].rev;
  assert.equal((await put(first.rev, "{}")).results[0].conflict, true, "Alter Stand überschreibt nichts");
  const third = (await put(next, '{"v":1,"page":{"name":"Drei"}}')).results[0].rev;
  const now = await load();
  assert.deepEqual([now.rev, now.shown.body], [third, first.body], "Das Bild zeigt noch den ersten Stand");
  await view(next, "a3");
  assert.equal((await teacher("webViews", { book: a.book })).views[0].source, "a2", "Bild eines überholten Standes zählt nicht");
  await view(third, "a4");
  assert.equal((await load()).shown.body, now.body);
  await teacher("putViews", { book: a.book, pages: [{ id: a.page, source: "a5", title: "Zelle", node: a.part, text: "Mitochondrium", hash }] });
  assert.equal((await load()).shown, null);
  // A page from the browser is listed before the app has sent a picture.
  const extra = randomUUID();
  await teacher("push", { book: a.book, born: own.born, entries: [{ id: extra, kind: "page", base: 0, body: JSON.stringify({ v: 1, page: { name: "Neu", node: a.part.toUpperCase() } }), files: [] }] });
  assert.deepEqual((await teacher("webBook", { book: a.book })).pages.at(-1), { id: extra, title: "Neu", node: a.part, text: "" });

  // Only teachers share. Every notebook has its own password.
  const p = await fill(pupil, "Annas Heft");
  await pupil("share", { book: p.book, password: "langgenug" }, 403);
  await other("share", { book: a.book, password: "langgenug" }, 404);
  await teacher("share", { book: a.book, password: "kurz" }, 400);
  const { link } = await teacher("share", { book: a.book, password: "Zellkern" });
  const second = (await teacher("share", { book: b.book, password: "Protonen" })).link;
  assert.match(link, /^[0-9a-f]{32}$/);
  assert.notEqual(link, second);
  const guest = client();
  const blind = await guest("guestBook", { link }, 401);
  assert.ok(!JSON.stringify(blind).includes("Bio"), "Titel erst nach dem Passwort");
  assert.deepEqual(blind, await guest("guestBook", { link: "0".repeat(32) }, 401));
  assert.equal((await guest.get(`/view?link=${link}&page=${a.page}`)).status, 401);
  const wrong = await guest("guestLogin", { link, password: "Protonen" }, 401);
  assert.deepEqual(wrong, await guest("guestLogin", { link: "0".repeat(32), password: "Protonen" }, 401));
  assert.equal((await guest("guestLogin", { link, password: "Zellkern" })).title, "Bio 9");
  assert.equal((await guest.get(`/view?link=${link}&page=${a.page}`)).status, 200);
  assert.equal((await guest.get(`/view?link=${link}&page=${b.page}`)).status, 404);
  assert.equal((await guest.get(`/view?link=${second}&page=${b.page}`)).status, 401);
  assert.equal((await guest.get(`/view?book=${a.book}&page=${a.page}`)).status, 401);
  assert.equal((await guest.get(`/blob?hash=${hash}`)).status, 401);
  await guest("webState", {}, 401);

  // A new password ends the visit, the address stays. Ending the share makes the address worthless.
  assert.equal((await teacher("share", { book: a.book, password: "Ribosomen" })).link, link);
  await guest("guestBook", { link }, 401);
  await guest("guestLogin", { link, password: "Zellkern" }, 401);
  await guest("guestLogin", { link, password: "Ribosomen" });
  // Twelve hours at most.
  const db = new DatabaseSync(directory + "/kurse.sqlite");
  t.after(() => db.close());
  db.exec("PRAGMA busy_timeout=2000; UPDATE sync_guests SET expires=1");
  await guest("guestBook", { link }, 401);
  await guest("guestLogin", { link, password: "Ribosomen" });
  await teacher("share", { book: a.book, password: null });
  await guest("guestBook", { link }, 401);
  await guest("guestLogin", { link, password: "Ribosomen" }, 401);

  // A whole class at once, then somebody who keeps guessing.
  await Promise.all(Array.from({ length: 30 }, () => client()("guestLogin", { link: second, password: "Protonen" })));
  await guest("guestLogin", { link: second, password: "Protonen" });
  // Too short to be hashed, but counted like any other wrong password.
  for (let i = 0; i < 40; i++) await client()("guestLogin", { link: second, password: "x" }, 401);
  await client()("guestLogin", { link: second, password: "Protonen" }, 429);
  await guest("guestBook", { link: second });

  // The right to share is checked with every visit.
  const id = (await admin("users")).users.find((u) => u.login === "lehrer").id;
  db.exec("UPDATE users SET role='student' WHERE login='lehrer'");
  await guest("guestBook", { link: second }, 401);
  db.exec("UPDATE users SET role='teacher' WHERE login='lehrer'");
  await guest("guestBook", { link: second });
  await admin("disable", { user: id, disabled: true });
  await guest("guestBook", { link: second }, 401);
  await admin("disable", { user: id, disabled: false });
  await guest("guestBook", { link: second });

  // Deleted pages and notebooks that are no longer synchronised disappear.
  await pupil("push", { book: p.book, born: p.born, title: "Annas Heft", entries: [{ id: p.page, kind: "page", base: (await pupil("pull", { books: [{ id: p.book, born: p.born, since: 0 }] })).books[0].entries.find((e) => e.id === p.page).rev, body: null }] });
  assert.deepEqual((await pupil("webBook", { book: p.book })).pages, []);
  assert.equal((await pupil.get(`/view?book=${p.book}&page=${p.page}`)).status, 404);
  await pupil("webOn", { book: p.book, on: false });
  await pupil("webBook", { book: p.book }, 404);
});
