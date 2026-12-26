// Load test against a throwaway database: node load.mjs [seconds] [people] [pause in ms]
// Everybody syncs, reads a page or writes one, then pauses. The server runs as its own process.
import { app } from "./server.mjs";
import { spawn } from "node:child_process";
import { createHash, randomBytes, randomUUID } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { createServer } from "node:net";
import { tmpdir } from "node:os";

const [seconds = 60, people = 300, pause = 1000] = process.argv.slice(2).map(Number);
const accounts = 5000, perBook = 40, body = JSON.stringify({ page: { name: "Seite", text: "x".repeat(30000) } });
const directory = mkdtempSync(tmpdir() + "/nw-last-"), password = "nur-ein-test-1";
const digest = (x) => createHash("sha256").update(x).digest("hex");
const port = await new Promise((ok) => {
  const s = createServer().listen(0, "127.0.0.1", () => {
    const { port } = s.address();
    s.close(() => ok(port));
  });
});
const first = await app({ directory, admin: "admin", password, local: true });
await new Promise((ok) => first.listen(0, "127.0.0.1", ok));
await new Promise((ok) => first.close(ok));

const db = new DatabaseSync(directory + "/kurse.sqlite");
const insert = (table, ...v) => db.prepare(`insert into ${table} values(${v.map(() => "?").join()})`).run(...v);
const { pass } = db.prepare("select pass from users").get(), active = [], stamp = Math.floor(Date.now() / 1000);
db.exec("BEGIN");
for (let i = 0; i < accounts; i++) {
  const id = randomUUID(), book = randomUUID(), key = randomBytes(32).toString("hex"), pages = [];
  insert("users", id, `person${i}@example.org`, "Person " + i, "student", pass, 0, 0);
  insert("people", id, null, stamp);
  insert("sessions", digest(key), id, stamp + 43200);
  insert("sync_books", id, book, "Heft", 1, stamp);
  insert("sync_web", id, book, null, null);
  insert("sync_entries", id, book, book, "node", 2, "{}", "[]");
  // Those who are active have a full notebook, the others a small one.
  for (let p = 0; p < (i < people ? perBook : 3); p++) {
    pages.push({ id: randomUUID(), rev: p + 3 });
    insert("sync_entries", id, book, pages[p].id, "page", p + 3, body, "[]");
  }
  insert("sync_seq", id, 1000);
  if (i < people) active.push({ i, book, key, pages, since: 1000 });
}
db.exec("COMMIT");
db.close();

const server = spawn(process.execPath, [import.meta.dirname + "/server.mjs"], {
  env: { ...process.env, LOCAL_ONLY: "1", PORT: String(port), DATA_DIR: directory }, stdio: ["ignore", "pipe", "inherit"],
});
await new Promise((ok) => server.stdout.once("data", ok));
const times = {}, errors = {};
async function call(name, op, data, cookie) {
  const start = performance.now();
  let status = 0, v;
  try {
    const r = await fetch(`http://127.0.0.1:${port}/api`, {
      method: "POST", headers: { "Content-Type": "application/json", "X-Notizwerk": "1", cookie }, body: JSON.stringify({ op, api: 2, ...data }),
    });
    status = r.status;
    v = await r.json();
  } catch {}
  (times[name] ??= []).push(performance.now() - start);
  if (status !== 200) errors[`${name} ${status}`] = (errors[`${name} ${status}`] ?? 0) + 1;
  return status === 200 ? v : null;
}
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
function report(title, length) {
  console.log("\n" + title);
  for (const [name, list] of Object.entries(times)) {
    list.sort((a, b) => a - b);
    const at = (q) => Math.round(list[Math.min(list.length - 1, Math.floor(list.length * q))]) + " ms";
    console.log(`${name.padEnd(16)} ${String(list.length).padStart(6)} · ${(list.length / length).toFixed(0)}/s · p50 ${at(0.5)} · p95 ${at(0.95)} · höchstens ${at(1)}`);
    delete times[name];
  }
}
try {
  let start = performance.now();
  await Promise.all(active.map((p) => call("Anmelden", "login", { login: `person${p.i}@example.org`, password }, "")));
  report(`${people} Anmeldungen im selben Moment`, (performance.now() - start) / 1000);
  start = performance.now();
  await Promise.all(active.map(async (p) => {
    const cookie = "nw=" + p.key;
    await wait(Math.random() * pause);
    while (performance.now() - start < seconds * 1000) {
      const page = p.pages[Math.floor(Math.random() * p.pages.length)], dice = Math.random();
      if (dice < 0.4) await call("Abgleich", "pull", { books: [{ id: p.book, born: 1, since: p.since }] }, cookie);
      else if (dice < 0.7) await call("Seite holen", "webPage", { book: p.book, id: page.id }, cookie);
      else {
        const v = await call("Seite schreiben", "push", { book: p.book, born: 1, entries: [{ id: page.id, kind: "page", base: page.rev, body }] }, cookie);
        if (v?.results[0].rev) p.since = page.rev = v.results[0].rev;
      }
      await wait(pause * (0.5 + Math.random()));
    }
  }));
  report(`${accounts} Konten, ${people} gleichzeitig, ${pause} ms Pause`, (performance.now() - start) / 1000);
  console.log("Fehler:", Object.keys(errors).length ? errors : "keine");
} finally {
  server.kill();
  await new Promise((ok) => server.once("exit", ok));
  rmSync(directory, { recursive: true });
}
