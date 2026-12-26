import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { createHash, randomBytes, randomUUID } from "node:crypto";

const sha = (b) => createHash("sha256").update(b).digest("hex");
async function world(t, options = {}) {
  const directory = mkdtempSync(tmpdir() + "/nw-sync-");
  const password = randomUUID();
  const srv = await app({ directory, admin: "admin", password, local: true, ...options });
  await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
  t.after(async () => {
    srv.closeAllConnections();
    await new Promise((ok) => srv.close(ok));
    rmSync(directory, { recursive: true });
  });
  const url = "http://127.0.0.1:" + srv.address().port;
  function client() {
    const jar = new Map();
    const headers = (more) => ({ "X-Notizwerk": "1", cookie: [...jar].map((x) => x.join("=")).join("; "), ...more });
    const call = async (op, data = {}, status = 200) => {
      const r = await fetch(url + "/api", {
        method: "POST",
        headers: headers({ "Content-Type": "application/json" }),
        body: JSON.stringify({ op, api: 2, ...data }),
      });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      for (const x of r.headers.getSetCookie()) jar.set(...x.split(";")[0].split("="));
      return v;
    };
    call.put = async (hash, offset, size, body, status = 200) => {
      const r = await fetch(`${url}/blob?hash=${hash}&offset=${offset}&size=${size}`, { method: "POST", headers: headers(), body });
      const v = await r.json();
      assert.equal(r.status, status, JSON.stringify(v));
      return v;
    };
    call.file = (hash) => fetch(`${url}/blob?hash=${hash}`, { headers: headers() });
    return call;
  }
  const admin = client();
  await admin("login", { login: "admin", password });
  async function person(login, role) {
    const first = randomUUID(), pass = randomUUID();
    await admin("createUser", { login, name: login, role, password: first });
    const c = client();
    await c("login", { login, password: first });
    await c("password", { current: first, password: pass });
    c.pass = pass;
    return c;
  }
  return { directory, client, admin, person };
}
const node = (id, title) => ({ id, kind: "node", base: 0, body: JSON.stringify({ title }) });

test("Hefte abgleichen: Fassungen, Löschen, Trennung der Konten", async (t) => {
  const { person, client } = await world(t);
  const a = await person("anna", "student"), b = await person("ben", "teacher");
  const book = randomUUID(), page = randomUUID();
  const { born } = await a("bookOn", { book, title: "Bio" });
  assert.equal((await a("bookOn", { book, title: "Bio" })).born, born);
  const first = await a("push", { book, born, entries: [node(book, "Bio"), { id: page, kind: "page", base: 0, body: "eins" }] });
  const rev = first.results[1].rev;
  assert.ok(rev > first.results[0].rev);
  const all = await a("pull", { books: [{ id: book, born, since: 0 }] });
  assert.deepEqual(all.books[0].entries.map((e) => e.body), [JSON.stringify({ title: "Bio" }), "eins"]);
  assert.equal(all.books[0].since, rev);
  assert.deepEqual((await a("pull", { books: [{ id: book, born, since: rev }] })).books, []);
  // An outdated version never overwrites a newer one.
  const second = (await a("push", { book, born, entries: [{ id: page, kind: "page", base: rev, body: "zwei" }] })).results[0].rev;
  assert.deepEqual((await a("push", { book, born, entries: [{ id: page, kind: "page", base: rev, body: "alt" }] })).results, [{ id: page, conflict: true }]);
  assert.deepEqual((await a("push", { book, born, entries: [{ id: page, kind: "page", base: 0, body: "neu" }] })).results, [{ id: page, conflict: true }]);
  const news = await a("pull", { books: [{ id: book, born, since: rev }] });
  assert.equal(news.books[0].entries[0].body, "zwei");
  // Deleted entries stay known, so that nobody brings them back by accident.
  await a("push", { book, born, entries: [{ id: page, kind: "page", base: second, body: null }] });
  const gone = await a("pull", { books: [{ id: book, born, since: second }] });
  assert.equal(gone.books[0].entries[0].body, null);
  assert.equal((await a("books")).books[0].pages, 0);
  // Other accounts see nothing, not even with the same identity.
  assert.deepEqual((await b("books")).books, []);
  assert.deepEqual((await b("pull", { books: [{ id: book, born, since: 0 }] })).books, [{ id: book, gone: true }]);
  await b("push", { book, born, entries: [] }, 410);
  await b("bookOff", { book });
  assert.equal((await a("books")).books.length, 1);
  await client()("pull", { books: [] }, 401);
  // Switched off everywhere and on again: devices with the old state notice it.
  await a("bookOff", { book });
  const again = await a("bookOn", { book, title: "Bio" });
  assert.notEqual(again.born, born);
  assert.equal((await a("pull", { books: [{ id: book, born, since: second }] })).books[0].gone, true);
  await a("push", { book, born, entries: [] }, 410);
  await a("push", { book, born: again.born, entries: [{ id: "x", kind: "page", base: 0, body: "" }] }, 400);
});

test("Große Hefte kommen in mehreren Teilen vollständig an", async (t) => {
  const { person } = await world(t);
  const a = await person("anna", "student");
  const book = randomUUID();
  const { born } = await a("bookOn", { book, title: "Groß" });
  const body = "x".repeat(5 * 1024 * 1024);
  const ids = Array.from({ length: 5 }, () => randomUUID());
  for (const id of ids) await a("push", { book, born, entries: [{ id, kind: "page", base: 0, body }] });
  let since = 0, seen = [], rounds = 0, more = true;
  while (more) {
    const r = await a("pull", { books: [{ id: book, born, since }] });
    for (const e of r.books[0]?.entries ?? []) seen.push(e.id);
    since = r.books[0]?.since ?? since;
    more = r.more;
    assert.ok(++rounds < 9);
  }
  assert.deepEqual(seen, ids);
  assert.ok(rounds > 1);
});

test("Medien: in Teilen, geprüft, nur für das eigene Konto", async (t) => {
  const { person, directory } = await world(t);
  const a = await person("anna", "student"), b = await person("ben", "student");
  const data = randomBytes(3_000_000), hash = sha(data), book = randomUUID();
  const { born } = await a("bookOn", { book, title: "Bio" });
  const entry = { id: randomUUID(), kind: "page", base: 0, body: "bild", files: [{ name: "A.png", hash }] };
  await a("push", { book, born, entries: [entry] }, 409);
  assert.deepEqual((await a("blobs", { hashes: [hash] })).missing, [{ hash, offset: 0 }]);
  await a.put(hash, 0, data.length, data.subarray(0, 1_000_000));
  // Continues after an interruption.
  assert.equal((await a("blobs", { hashes: [hash] })).missing[0].offset, 1_000_000);
  await a.put(hash, 0, data.length, data, 409);
  assert.equal((await a.put(hash, 1_000_000, data.length, data.subarray(1_000_000))).done, true);
  assert.deepEqual((await a("blobs", { hashes: [hash] })).missing, []);
  await a("push", { book, born, entries: [entry] });
  assert.equal(sha(Buffer.from(await (await a.file(hash)).arrayBuffer())), hash);
  assert.equal((await b.file(hash)).status, 404);
  assert.equal((await b("blobs", { hashes: [hash] })).missing.length, 1);
  // Damaged data never becomes a file.
  const other = sha("anderes");
  await a.put(other, 0, 4, Buffer.from("kapu"), 422);
  assert.equal((await a("blobs", { hashes: [other] })).missing[0].offset, 0);
  await a.put("../../etc/passwd", 0, 4, Buffer.from("kapu"), 400);
  assert.equal(readdirSync(directory + "/medien").length, 1);
  await a("push", { book, born, entries: [{ ...entry, id: randomUUID(), files: [{ name: "../x", hash }] }] }, 400);
  assert.ok(!existsSync(directory + "/x"));
});

test("Speicherplatz ist begrenzt, Löschen geht immer", async (t) => {
  const { person } = await world(t, { quota: 1 });
  const a = await person("anna", "student"), book = randomUUID(), id = randomUUID();
  const { born } = await a("bookOn", { book, title: "Bio" });
  const { results } = await a("push", { book, born, entries: [{ id, kind: "page", base: 0, body: "x".repeat(900_000) }] });
  await a("push", { book, born, entries: [{ id: randomUUID(), kind: "page", base: 0, body: "x".repeat(900_000) }] }, 402);
  await a.put(sha("x"), 0, 900_000, Buffer.alloc(10), 402);
  await a("push", { book, born, entries: [{ id, kind: "page", base: results[0].rev, body: null }] });
});

test("Gerätezugang: ohne Passwort anmelden, sperren, Passwortwechsel", async (t) => {
  const { person, client, admin } = await world(t);
  const a = await person("anna", "student"), b = await person("ben", "student");
  const { token, id } = await a("linkDevice", { name: "iPad" });
  const pad = client();
  assert.equal((await pad("resume", { token })).user.login, "anna");
  await pad("books");
  assert.equal((await a("devices")).devices[0].name, "iPad");
  await b("unlinkDevice", { id });
  await client()("resume", { token });
  await a("unlinkDevice", { id });
  await client()("resume", { token }, 401);
  await client()("resume", { token: "falsch" }, 401);
  const second = await a("linkDevice", { name: "Mac" });
  const next = randomUUID();
  await a("password", { current: a.pass, password: next });
  await client()("resume", { token: second.token }, 401);
  const third = await a("linkDevice", { name: "Mac" });
  const user = (await admin("users")).users.find((u) => u.login === "anna").id;
  await admin("disable", { user, disabled: true });
  await client()("resume", { token: third.token }, 401);
});
