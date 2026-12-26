// Organisations, licenses, sign up, payment. Mail and Stripe are replaced, nothing leaves the machine.
import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash, createHmac, randomUUID } from "node:crypto";
import { mkdtempSync, rmSync, statSync, writeFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { tmpdir } from "node:os";
import { pathToFileURL } from "node:url";

const now = () => Math.floor(Date.now() / 1000);
async function world(t, options = {}, make = app) {
  const directory = mkdtempSync(tmpdir() + "/nw-pl-");
  const w = { directory, password: "nur-ein-test-1", mails: [], stripe: [], reply: {} };
  let srv;
  w.boot = async (f = app) => {
    srv = await f({
      directory, admin: "admin", password: w.password, local: true,
      connect: (o) => ((w.smtp = o), {
        async sendMail(m) {
          if (w.broken) throw Object.assign(Error("535 geheim-1"), { code: w.broken });
          w.mails.push({ to: m.to.address, subject: m.subject, text: m.text });
        },
      }),
      fetch: async (url, o) => {
        w.stripe.push({ path: new URL(url).pathname.slice(4), method: o.method, form: Object.fromEntries(o.body ?? []) });
        return { ok: true, json: async () => structuredClone(w.reply) };
      },
      ...options,
    });
    await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
    w.url = "http://127.0.0.1:" + srv.address().port;
  };
  w.stop = async () => {
    srv.closeAllConnections();
    await new Promise((ok) => srv.close(ok));
  };
  t.after(async () => {
    if (srv.listening) await w.stop();
    rmSync(directory, { recursive: true });
  });
  w.sql = (q, ...v) => {
    const db = new DatabaseSync(directory + "/kurse.sqlite");
    try {
      return db.prepare(q).all(...v);
    } finally {
      db.close();
    }
  };
  w.client = () => {
    const jar = new Map();
    const headers = (more) => ({ "X-Notizwerk": "1", cookie: [...jar].map((x) => x.join("=")).join("; "), ...more });
    const call = async (op, data = {}, status = 200) => {
      const r = await fetch(w.url + "/api", {
        method: "POST", headers: headers({ "Content-Type": "application/json" }), body: JSON.stringify({ op, api: 2, ...data }),
      });
      const v = await r.json();
      assert.equal(r.status, status, op + " " + JSON.stringify(v));
      for (const x of r.headers.getSetCookie()) jar.set(...x.split(";")[0].split("="));
      return v;
    };
    call.put = (bytes) =>
      fetch(`${w.url}/blob?hash=${createHash("sha256").update(bytes).digest("hex")}&offset=0&size=${bytes.length}`, { method: "POST", headers: headers(), body: bytes });
    return call;
  };
  // Signs in with a first password and chooses an own one.
  w.enter = async (login, first) => {
    const c = w.client();
    await c("login", { login, password: first });
    c.pass = "eigenes-" + first;
    c.user = (await c("password", { current: first, password: c.pass })).user;
    return c;
  };
  await w.boot(make);
  w.admin = w.client();
  await w.admin("login", { login: "admin", password: w.password });
  w.school = async (title, handle, seats = 30) => {
    const made = await w.admin("operatorCreate", { kind: "org", title, handle, name: "Leitung", login: "leitung", seats });
    return w.enter(made.login, made.password);
  };
  w.member = async (admin, login, role) => {
    await admin("createUser", { login, name: login, role, password: w.password });
    return w.enter(login + "@" + admin.user.org.handle, w.password);
  };
  w.single = async (login) => {
    const made = await w.admin("operatorCreate", { kind: "private", name: login, login });
    return w.enter(made.login, made.password);
  };
  return w;
}

test("Einrichtungen sehen und ändern nichts voneinander", async (t) => {
  const w = await world(t);
  const a = await w.school("Schule A", "aaa"), b = await w.school("Schule B", "bbb");
  const teacher = await w.member(a, "lehrer", "teacher"), pupil = await w.member(a, "anna", "student");
  const foreign = await w.member(b, "lehrer", "teacher"), other = await w.member(b, "anna", "student");
  const single = await w.single("person@example.org");
  const { id: course } = await teacher("createCourse", { title: "Chemie" });
  await teacher("member", { course, user: pupil.user.id, add: true });
  const { id: page } = await teacher("createNode", { course, area: "library", kind: "page", title: "Blatt", pages: [{ title: "Blatt" }] });
  await teacher("distribute", { id: page, all: true });
  const work = (await pupil("course", { course })).nodes.find((n) => n.owner && n.kind === "page").id;
  const { id: group } = await teacher("saveGroup", { course, title: "G", members: [pupil.user.id] });
  await teacher("deleteNode", { id: page });

  assert.deepEqual((await b("users")).users.map((u) => u.login).sort(), ["anna@bbb", "lehrer@bbb", "leitung@bbb"]);
  assert.deepEqual((await foreign("users")).users.map((u) => u.login), ["anna@bbb"]);
  assert.deepEqual((await w.admin("users")).users.map((u) => u.login), ["admin"], "Auch der Betreiber nur die eigene");
  assert.deepEqual((await foreign("teachers")).teachers.map((u) => u.id), [foreign.user.id]);
  for (const c of [b, foreign, other, w.admin, single]) {
    assert.deepEqual((await c("courses")).courses, []);
    const no = (op, data = {}) => c(op, { course, id: page, ...data }, 403);
    for (const op of ["course", "find", "page", "putPage", "createNode", "renameNode", "moveNode", "deleteNode", "restoreNode", "distribute", "standards", "renameCourse", "copyCourse", "code", "setCode", "endCode", "setDue"])
      await no(op, op === "createNode" ? { kind: "folder", title: "X", area: "library" } : { title: "X" });
    for (const op of ["page", "save", "withdraw", "review", "correct", "setDue"]) await no(op, { id: work });
    await no("archiveCourse", { archived: true });
    await no("saveGroup", { title: "X", members: [] });
    await no("deleteGroup", { id: group });
    await no("coTeacher", { user: foreign.user.id, add: true });
    await no("member", { user: other.user.id, add: true });
    await no("resetPupil", { user: pupil.user.id });
    await no("createUsers", { list: [{ name: "X" }] });
    await no("setClass", { user: pupil.user.id, class: "x" });
    await no("disable", { user: pupil.user.id, disabled: true });
    await no("reset", { user: teacher.user.id, password: w.password });
    await no("deleteUser", { user: pupil.user.id });
  }
  // The other way round: nobody from outside comes into an own course.
  await teacher("member", { course, user: other.user.id, add: true }, 403);
  await teacher("member", { course, user: single.user.id, add: true }, 403);
  await a("coTeacher", { course, user: foreign.user.id, add: true }, 400);
  // The same name elsewhere is a different person.
  const [made] = (await foreign("createUsers", { list: [{ name: "anna", class: "5a" }] })).list;
  assert.deepEqual([made.known, made.login], [true, "anna@bbb"]);
  const [fresh] = (await a("createUsers", { list: [{ name: "Leitung", class: "5a" }] })).list;
  assert.equal(fresh.login, "leitung2@aaa");
  for (const op of ["users", "teachers"]) await single(op, {}, 403);
  await single("createCourse", { title: "X" }, 403);
  assert.equal((await a("users")).users.find((u) => u.id === pupil.user.id).disabled, 0);

  // Only the operator reaches the operation, whatever the role.
  const operations = ["Overview", "Orgs", "Accounts", "Create", "Lock", "Plans", "SavePlan", "License", "Settings", "SaveSettings", "Mail", "MailTest", "Stripe", "Legal", "SaveLegal", "Log"];
  for (const c of [a, teacher, pupil, single]) for (const op of operations) await c("operator" + op, {}, 403);
  assert.ok(!JSON.stringify(await w.admin("operatorAccounts")).includes("pass"));

  // A locked organisation locks everybody in it at once, and only them.
  const { token } = await teacher("linkDevice", { name: "iPad" });
  await w.admin("operatorLock", { org: a.user.org.id, disabled: true });
  for (const c of [a, teacher, pupil]) await c("me", {}, 401);
  await w.client()("resume", { token }, 401);
  await w.client()("login", { login: "lehrer@aaa", password: teacher.pass }, 401);
  await foreign("me");
  await w.admin("operatorLock", { org: a.user.org.id, disabled: false });
  await teacher("me");
});

test("Einrichtung löscht Konten, Kurse bleiben", async (t) => {
  const w = await world(t);
  const a = await w.school("Schule", "aaa", 4);
  const teacher = await w.member(a, "lehrer", "teacher"), anna = await w.member(a, "anna", "student"), ben = await w.member(a, "ben", "student");
  const { id: course } = await teacher("createCourse", { title: "Chemie" });
  for (const p of [anna, ben]) await teacher("member", { course, user: p.user.id, add: true });
  await teacher("saveGroup", { course, title: "G", members: [anna.user.id, ben.user.id] });
  const { id: page } = await teacher("createNode", { course, area: "library", kind: "page", title: "Blatt", pages: [{ title: "Blatt" }] });
  await teacher("distribute", { id: page, all: true });
  await teacher("setCode", { id: page, expires: now() + 600 });
  const work = async (c) => (await c("course", { course })).nodes.find((n) => n.owner && n.kind === "page").id;
  const kept = await work(ben), gone = await work(anna);
  for (const p of [teacher, anna]) {
    const book = randomUUID(), { born } = await p("bookOn", { book, title: "Privat" });
    await p("push", { book, born, entries: [{ id: book, kind: "node", base: 0, body: "{}" }] });
    await p.put(Buffer.from("Bild"));
  }
  const { token } = await anna("linkDevice", { name: "iPad" });

  for (const c of [teacher, anna]) await c("deleteUser", { user: ben.user.id }, 403);
  for (const user of [a.user.id, "gibt-es-nicht"]) await a("deleteUser", { user }, 403);
  await a("deleteUser", { user: anna.user.id });
  await anna("me", {}, 401);
  await w.client()("resume", { token }, 401);
  await w.client()("login", { login: "anna@aaa", password: anna.pass }, 401);
  await a("page", { id: gone }, 403);
  await teacher("page", { id: kept });

  await a("deleteUser", { user: teacher.user.id });
  await teacher("me", {}, 401);
  assert.deepEqual((await a("users")).users.map((u) => u.login).sort(), ["ben@aaa", "leitung@aaa"]);
  assert.deepEqual((await a("courses")).courses.map((c) => [c.id, c.owner]), [[course, a.user.id]]);
  await a("page", { id: kept });
  await ben("page", { id: kept });
  const sql = (q) => w.sql("select count(*) as n from " + q)[0].n;
  assert.deepEqual([sql("sync_books"), sql("sync_entries"), sql("sync_blobs"), sql("node_codes")], [0, 0, 0, 1]);
  assert.equal(sql("sheets where id not in (select sheet from leaves)"), 0);
  for (const p of [teacher, anna]) assert.throws(() => statSync(`${w.directory}/medien/${p.user.id}`));
  assert.deepEqual(w.sql("pragma foreign_key_check"), []);
  // The seat and the name are free again.
  await w.member(a, "anna", "student");
});

test("Lizenzen: Anzahl, Speicher, Funktionen, Plätze, Ende", async (t) => {
  const w = await world(t);
  const me = await w.single("person@example.org"), user = me.user.id;
  const { license } = await me("me");
  assert.deepEqual([license.plan, license.books, license.booksUsed, license.features], ["frei", 3, 0, ["sync", "webapp"]]);
  const books = [1, 2, 3, 4].map(() => randomUUID());
  const born = {};
  for (const book of books.slice(0, 3)) born[book] = (await me("bookOn", { book, title: "Heft" })).born;
  const no = await me("bookOn", { book: books[3], title: "Heft" }, 402);
  assert.deepEqual([no.code, no.feature], ["license", "books"]);
  await me("webOn", { book: books[0], on: true });
  assert.equal((await me("share", { book: books[0], password: "passwort" }, 402)).feature, "share");
  // Unlimited by hand until tomorrow, then back: nothing is lost, existing notebooks go on.
  const grant = (data) => w.admin("operatorLicense", { user, plan: "privat", ...data });
  await grant({ until: now() + 86400 });
  await me("bookOn", { book: books[3], title: "Heft" });
  const { link } = await me("share", { book: books[0], password: "passwort" });
  const page = { id: randomUUID(), kind: "page", base: 0, body: "x".repeat(1000) }, root = { ...page, id: books[0], kind: "node" };
  await me("push", { book: books[0], born: born[books[0]], entries: [root] });
  const guest = w.client();
  await guest("guestLogin", { link, password: "passwort" });
  await grant({ until: 1 });
  assert.deepEqual([(await me("me")).license.plan, (await me("me")).license.state], ["frei", "ended"]);
  await guest("guestBook", { link }, 401);
  await me("bookOn", { book: books[3], title: "Heft" });
  await me("bookOn", { book: randomUUID(), title: "Heft" }, 402);
  await me("push", { book: books[0], born: born[books[0]], entries: [page] });
  // Full: no new media, but writing goes on.
  await grant({ custom: { storage: 5000, books: 3, features: ["sync"] } });
  assert.equal((await me.put(Buffer.alloc(2900, 1))).status, 200);
  const full = await me.put(Buffer.alloc(2900, 2));
  assert.deepEqual([full.status, (await full.json()).feature], [402, "storage"]);
  await me("push", { book: books[0], born: born[books[0]], entries: [{ ...page, id: randomUUID() }] });
  assert.equal((await me("push", { book: books[0], born: born[books[0]], entries: [{ ...page, id: randomUUID(), body: "x".repeat(4000) }] }, 402)).feature, "storage");
  assert.equal((await me("webPage", { book: books[0], id: page.id }, 402)).feature, "webapp");

  const school = await w.school("Schule", "sss", 3), teacher = await w.member(school, "lehrer", "teacher");
  const list = [{ name: "Eins" }, { name: "Zwei" }];
  assert.equal((await school("createUsers", { list }, 402)).feature, "seats");
  await school("createUsers", { list: list.slice(0, 1) });
  await school("createUser", { login: "xx", name: "X", role: "student", password: w.password }, 402);
  const id = (await school("users")).users.find((u) => u.name === "Eins").id;
  await school("disable", { user: id, disabled: true });
  await school("createUsers", { list: list.slice(1) });
  await school("disable", { user: id, disabled: false }, 402);
  const { id: course } = await teacher("createCourse", { title: "Bio" });
  const { id: node } = await teacher("createNode", { course, area: "library", kind: "folder", title: "F" });
  await w.admin("operatorLicense", { org: school.user.org.id, plan: "schule", until: 1, seats: 3 });
  assert.equal((await teacher("createCourse", { title: "Neu" }, 402)).feature, "courses");
  await teacher("copyCourse", { course, title: "Neu" }, 402);
  assert.equal((await teacher("setCode", { id: node, expires: now() + 600 }, 402)).feature, "codes");
  await teacher("course", { course });
});

test("Registrierung, Passwort vergessen, Adresse ändern, Konto löschen", async (t) => {
  const w = await world(t);
  const mail = { host: "smtp.example.org", port: 465, security: "tls", user: "post", password: "geheim-1", from: "Notizwerk <post@example.org>" };
  const settings = { signup: true, signupOrg: false, trialDays: 30, trialSeats: 30 };
  await w.admin("operatorSaveSettings", settings, 409);
  await w.admin("operatorMail", { ...mail, current: "falsches-passwort" }, 403);
  await w.admin("operatorMail", { ...mail, current: w.password });
  assert.equal((await w.admin("operatorSettings")).mail.password, true);
  // The password is in no answer, not readable in the database, and useless without the key beside it.
  const everything = JSON.stringify([await w.admin("operatorSettings"), await w.admin("operatorLog"), w.sql("select * from settings"), w.sql("select * from audit")]);
  assert.ok(!everything.includes("geheim-1"));
  assert.equal(statSync(w.directory + "/schluessel").mode & 0o777, 0o600);
  w.broken = "EAUTH";
  assert.equal((await w.admin("operatorMailTest", { to: "a@example.org" }, 409)).error, "Benutzer oder Passwort stimmt nicht.");
  w.broken = null;
  await w.admin("operatorMailTest", { to: "a@example.org" });
  assert.deepEqual([w.smtp.secure, w.smtp.requireTLS, w.smtp.auth.pass, w.smtp.tls], [true, true, "geheim-1", undefined]);

  const c = w.client();
  assert.equal((await c("legal", { page: "impressum" })).text, null, "Lücken bleiben verborgen");
  assert.match((await w.admin("operatorSaveSettings", settings, 409)).error, /Impressum, Datenschutz, AGB/);
  for (const page of ["impressum", "datenschutz", "agb"]) await w.admin("operatorSaveLegal", { page, text: "Vollständig" });
  const person = { kind: "private", name: "Kim", email: "Kim@example.org", password: "kims-passwort-1", terms: true };
  await c("signup", person, 403);
  await w.admin("operatorSaveSettings", settings);
  assert.ok((await w.admin("operatorOverview")).todo.every(([, text]) => /Preise|Zahlung/.test(text)));
  const site = await c("site");
  assert.deepEqual([site.signup, site.signupOrg, site.payment, site.plans.map((p) => p.id)], [true, false, false, ["frei", "privat"]]);
  await c("signup", { ...person, kind: "org", title: "S", handle: "sss" }, 403);
  await c("signup", { ...person, terms: false }, 400);

  const token = () => w.mails.at(-1).text.match(/#(?:neu\/)?([0-9a-f]{64})/)[1];
  assert.deepEqual(await c("signup", person), {});
  assert.equal(w.mails.at(-1).to, "kim@example.org");
  await c("login", { login: "kim@example.org", password: person.password }, 401);
  const first = token();
  assert.equal(w.sql("select count(*) as n from mail_tokens where key=?", first)[0].n, 0, "Nur der Prüfwert liegt in der Datenbank");
  await c("confirm", { token: first, password: "passwort-der-fremden" }, 403);
  await c("confirm", { token: first, password: person.password });
  await c("confirm", { token: first, password: person.password }, 410);
  const { user, license } = await c("login", { login: "kim@example.org", password: person.password });
  assert.deepEqual([user.org, user.role, user.operator, license.plan], [null, "student", false, "frei"]);
  // Known and unknown addresses get the same answers.
  assert.deepEqual(await c("signup", person), {});
  assert.match(w.mails.at(-1).subject, /besteht schon/);
  const sent = w.mails.length;
  assert.deepEqual(await c("forgot", { email: "niemand@example.org" }), {});
  assert.equal(w.mails.length, sent);
  const { token: device } = await c("linkDevice", { name: "Mac" });
  assert.deepEqual(await c("forgot", { email: "kim@example.org" }), {});
  const reset = token();
  await c("recover", { token: reset, password: "kurz" }, 400);
  await c("recover", { token: reset, password: "kims-passwort-2" });
  await c("recover", { token: reset, password: "kims-passwort-3" }, 410);
  assert.match(w.mails.at(-1).subject, /Passwort geändert/);
  await c("me", {}, 401);
  await c("resume", { token: device }, 401);
  await c("login", { login: "kim@example.org", password: "kims-passwort-2" });
  // An expired link.
  await c("forgot", { email: "kim@example.org" });
  w.sql("update mail_tokens set expires=1");
  await c("recover", { token: token(), password: "kims-passwort-4" }, 410);
  // Attempts per address are limited.
  await c("forgot", { email: "kim@example.org" });
  await c("forgot", { email: "kim@example.org" }, 429);

  await c("changeEmail", { email: "neu@example.org", password: "falsches-passwort" }, 403);
  await c("changeEmail", { email: "neu@example.org", password: "kims-passwort-2" });
  assert.equal(w.mails.at(-1).to, "neu@example.org");
  await c("confirm", { token: token(), password: "kims-passwort-2" });
  assert.equal(w.mails.at(-1).to, "kim@example.org");
  assert.equal((await c("me")).user.login, "neu@example.org");

  const book = randomUUID(), { born } = await c("bookOn", { book, title: "Heft" });
  await c("push", { book, born, entries: [{ id: book, kind: "node", base: 0, body: "{}" }] });
  await c.put(Buffer.from("Bild"));
  assert.equal((await c("exportAccount")).books.length, 1);
  await c("deleteAccount", { password: "falsches-passwort" }, 403);
  await c("deleteAccount", { password: "kims-passwort-2" });
  await c("me", {}, 401);
  assert.equal(w.sql("select count(*) as n from users")[0].n, 1);
  assert.equal(w.sql("select count(*) as n from sync_blobs")[0].n, 0);
  assert.deepEqual(w.sql("pragma foreign_key_check"), []);
  await w.admin("deleteAccount", { password: w.password }, 403);

  // Organisations as soon as the operator wants them.
  await w.admin("operatorSaveSettings", { ...settings, signupOrg: true });
  await c("signup", { ...person, email: "leitung@example.org", kind: "org", title: "Schule", handle: "sss" });
  await c("confirm", { token: token(), password: person.password });
  const head = await c("login", { login: "leitung@example.org", password: person.password });
  assert.deepEqual([head.user.role, head.user.org.handle, head.user.operator, head.license.state, head.license.seats], ["admin", "sss", false, "trial", 30]);
  // A backup without the key file: the password has to be entered again.
  await w.stop();
  writeFileSync(w.directory + "/schluessel", Buffer.alloc(32));
  await w.boot();
  assert.equal((await w.admin("operatorSettings")).mail.ready, false);
  assert.equal((await c("site")).signup, false);
});

test("Zahlung: Buchen, Signatur, Wiederholung, Reihenfolge", async (t) => {
  const secret = "whsec_test";
  const w = await world(t, { stripe: { key: "sk_test_x", secret } });
  const me = await w.single("person@example.org"), holder = me.user.id;
  const post = async (event, status, { stamp = now(), key = secret } = {}) => {
    const body = JSON.stringify(event);
    const v1 = createHmac("sha256", key).update(stamp + "." + body).digest("hex");
    const r = await fetch(w.url + "/stripe", { method: "POST", headers: { "stripe-signature": `t=${stamp},v1=${v1}` }, body });
    assert.equal(r.status, status, await r.text());
  };
  await me("checkout", { plan: "privat" }, 409);
  const plan = (await w.admin("operatorPlans")).plans.find((p) => p.id === "privat");
  await w.admin("operatorSavePlan", { ...plan, price: 300 });
  w.reply = { url: "https://checkout.example.org/x" };
  assert.equal((await me("checkout", { plan: "privat" })).url, w.reply.url);
  assert.deepEqual(
    ["line_items[0][price_data][unit_amount]", "subscription_data[metadata][holder]", "customer_email"].map((k) => w.stripe.at(-1).form[k]),
    ["300", holder, "person@example.org"],
  );
  await me("checkout", { plan: "schule" }, 409);

  const event = (id) => ({ id, type: "customer.subscription.updated", data: { object: { object: "subscription", id: "sub_1", status: "canceled" } } });
  const until = now() + 30 * 86400;
  w.reply = { id: "sub_1", status: "active", customer: "cus_1", current_period_end: until, metadata: { holder, plan: "privat" }, items: { data: [{ quantity: 1 }] } };
  const asked = w.stripe.length;
  await post(event("evt_1"), 400, { key: "whsec_falsch" });
  await post(event("evt_1"), 400, { stamp: now() - 900 });
  assert.equal((await fetch(w.url + "/stripe", { method: "POST", body: "{}" })).status, 400);
  assert.equal(w.stripe.length, asked);
  // What Stripe says now counts, not what the event says.
  await post(event("evt_1"), 200);
  const state = async () => ((l) => [l.plan, l.state, l.until])((await me("me")).license);
  assert.deepEqual(await state(), ["privat", "active", until]);
  await post(event("evt_1"), 200);
  assert.equal(w.stripe.length, asked + 1, "Dasselbe Ereignis zählt einmal");
  await me("checkout", { plan: "privat" }, 409);
  await w.admin("operatorLicense", { user: holder, plan: "frei" }, 409);
  // The end of another subscription does not matter.
  w.reply = { ...w.reply, id: "sub_0", status: "canceled" };
  await post(event("evt_2"), 200);
  assert.deepEqual(await state(), ["privat", "active", until]);
  w.reply = { ...w.reply, id: "sub_1" };
  await post(event("evt_3"), 200);
  assert.deepEqual((await state()).slice(0, 2), ["frei", "ended"]);
  // Who deletes the account stops paying.
  w.reply = { ...w.reply, status: "active" };
  await post(event("evt_4"), 200);
  await me("deleteAccount", { password: me.pass });
  assert.deepEqual([w.stripe.at(-1).method, w.stripe.at(-1).path], ["DELETE", "subscriptions/sub_1"]);
});

test("Ein Stand von 0.23 läuft weiter, auch zurück", async (t) => {
  const code = mkdtempSync(tmpdir() + "/nw-023-");
  t.after(() => rmSync(code, { recursive: true }));
  let old;
  try {
    for (const file of ["server.mjs", "checks.mjs", "notebook.mjs", "sync.mjs", "web.mjs", "codes.mjs"])
      writeFileSync(code + "/" + file, execFileSync("git", ["show", "e7f70b0:Notizwerk-Server/" + file], { cwd: import.meta.dirname, stdio: "pipe" }));
    old = (await import(pathToFileURL(code + "/server.mjs").href)).app;
  } catch {
    return t.skip("Stand 0.23 nicht in der Git-Historie");
  }
  const w = await world(t, {}, old);
  const add = async (login, role) => {
    await w.admin("createUser", { login, name: login, role, password: w.password });
    return w.enter(login, w.password);
  };
  const teacher = await add("lehrer", "teacher"), anna = await add("anna", "student");
  const { id: course } = await teacher("createCourse", { title: "Chemie" });
  await teacher("member", { course, user: anna.user.id, add: true });
  const book = randomUUID(), { born } = await anna("bookOn", { book, title: "Heft" });
  await anna("push", { book, born, entries: [{ id: book, kind: "node", base: 0, body: "{}" }] });
  const tables = ["users", "courses", "members", "nodes", "sync_books", "sync_entries", "tokens"];
  const { token } = await anna("linkDevice", { name: "iPad" });
  const rows = () => tables.map((x) => w.sql("select * from " + x));
  const before = rows();
  await w.stop();

  await w.boot();
  assert.deepEqual(rows(), before);
  const { user, license } = await w.admin("me");
  assert.deepEqual([user.operator, user.org.title, user.org.handle, license.plan, license.books], [true, "Meine Einrichtung", "", "bestand", null]);
  assert.equal((await w.client()("resume", { token })).license.features.length, 5);
  assert.equal((await teacher("me")).user.operator, false);
  assert.equal((await w.admin("courses")).courses.length, 1);
  await add("ben", "student");
  const single = await w.single("person@example.org");
  await w.stop();

  await w.boot(old);
  await w.admin("createUser", { login: "cleo", name: "cleo", role: "student", password: w.password });
  await w.stop();
  await w.boot();
  assert.deepEqual((await teacher("users")).users.map((u) => u.login), ["anna", "ben", "cleo"], "Privatpersonen gehören nicht dazu");
  assert.equal((await single("me")).user.org, null);
  assert.equal(w.sql("pragma user_version")[0].user_version, 2);
});
