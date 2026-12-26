// Organisations, who belongs to them, operators of the server, settings and the log.
import { createCipheriv, createDecipheriv, randomBytes, randomInt, randomUUID } from "node:crypto";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { now, requireValue } from "./checks.mjs";

// Easy to copy from paper: no characters that look alike.
export const startPassword = () =>
  Array.from({ length: 12 }, () => "abcdefghjkmnpqrstuvwxyz23456789"[randomInt(31)]).join("").replace(/(.{4})(?=.)/g, "$1-");
export function loginName(x) {
  const n = typeof x === "string" ? x.trim().toLowerCase() : "";
  requireValue(/^[a-z0-9._-]{2,60}$/.test(n), "Kontoname braucht 2–60 Zeichen (a–z, Ziffern, . _ -).", 400);
  return n;
}
export const isMail = (x) => /^[a-z0-9.!#$%&'*+/=?^_{|}~-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(x);
export function email(x) {
  const m = typeof x === "string" ? x.trim().toLowerCase() : "";
  requireValue(m.length <= 150 && isMail(m), "Bitte eine gültige E-Mail-Adresse eingeben.", 400);
  return m;
}

// Only adds tables, so that server 0.23 still starts with the same database.
const schema = `
 CREATE TABLE IF NOT EXISTS orgs(id TEXT PRIMARY KEY,title TEXT NOT NULL,handle TEXT UNIQUE,
  disabled INTEGER NOT NULL DEFAULT 0,created INTEGER NOT NULL);
 CREATE TABLE IF NOT EXISTS people(user TEXT PRIMARY KEY REFERENCES users(id),org TEXT REFERENCES orgs(id),created INTEGER NOT NULL DEFAULT 0);
 CREATE INDEX IF NOT EXISTS people_org ON people(org);
 CREATE TABLE IF NOT EXISTS operators(user TEXT PRIMARY KEY REFERENCES users(id));
 CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY,value TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS audit(id INTEGER PRIMARY KEY,at INTEGER NOT NULL,actor TEXT NOT NULL,action TEXT NOT NULL,
  target TEXT NOT NULL,detail TEXT NOT NULL);
 CREATE INDEX IF NOT EXISTS sessions_user ON sessions(user);
 CREATE INDEX IF NOT EXISTS sessions_expires ON sessions(expires);
 CREATE INDEX IF NOT EXISTS devices_user ON devices(user);
 CREATE INDEX IF NOT EXISTS devices_expires ON devices(expires);
 CREATE INDEX IF NOT EXISTS members_user ON members(user);
 CREATE INDEX IF NOT EXISTS courses_owner ON courses(owner);
 -- Everybody with organisation and rights. A locked organisation locks its accounts.
 CREATE TEMP VIEW accounts AS SELECT u.id,u.login,u.name,u.role,u.pass,u.reset,
  (u.disabled OR coalesce(o.disabled,0)) AS disabled,p.org,o.title AS orgTitle,o.handle,
  EXISTS(SELECT 1 FROM operators x WHERE x.user=u.id) AS operator
  FROM users u LEFT JOIN people p ON p.user=u.id LEFT JOIN orgs o ON o.id=p.org;`;

export function orgs({ db, get, run, atomic, directory }) {
  db.exec(schema);
  // Accounts of older servers have no entry here. They belong to the first organisation.
  // Private people always have one, without an organisation.
  function adopt(grant) {
    atomic(() => {
      if (!get("select 1 from orgs limit 1")) grant(addOrg("Meine Einrichtung", null), "bestand");
      run(
        `insert into people select id,(select id from orgs order by rowid limit 1),?
         from users where id not in (select user from people)`,
        now(),
      );
      if (!get("select 1 from operators limit 1"))
        run("insert into operators select id from users where role='admin' order by rowid limit 1");
    });
  }
  function addOrg(title, handle) {
    const id = randomUUID();
    run("insert into orgs(id,title,handle,created) values(?,?,?,?)", id, title, handle, now());
    return id;
  }
  // No dot, so a name with a handle never looks like an address.
  function handleName(x) {
    const h = typeof x === "string" ? x.trim().toLowerCase() : "";
    requireValue(/^[a-z0-9-]{2,30}$/.test(h), "Das Kürzel braucht 2–30 Zeichen (a–z, Ziffern, -).", 400);
    return h;
  }
  const freeHandle = (h) => requireValue(!get("select 1 from orgs where handle=?", h), "Dieses Kürzel ist schon vergeben.", 409);
  function addAccount({ login, name, role, pass, org = null, reset = 1 }) {
    const id = randomUUID();
    run("insert into users(id,login,name,role,pass,reset) values(?,?,?,?,?,?)", id, login, name, role, pass, reset);
    run("insert into people values(?,?,?)", id, org, now());
    return id;
  }

  const setting = (key, other = "") => get("select value from settings where key=?", key)?.value ?? other;
  const set = (key, value) => run("insert or replace into settings values(?,?)", key, String(value));
  // Access data of other services. The key lies beside the database, a backup of the database alone reveals nothing.
  const file = resolve(directory, "schluessel");
  function setSecret(name, value) {
    if (!existsSync(file)) writeFileSync(file, randomBytes(32), { mode: 0o600, flag: "wx" });
    const iv = randomBytes(12), c = createCipheriv("aes-256-gcm", readFileSync(file), iv).setAAD(Buffer.from(name));
    const body = Buffer.concat([c.update(value, "utf8"), c.final()]);
    set("secret:" + name, Buffer.concat([iv, c.getAuthTag(), body]).toString("base64"));
  }
  function secret(name) {
    const saved = Buffer.from(setting("secret:" + name), "base64");
    if (!saved.length) return "";
    try {
      const d = createDecipheriv("aes-256-gcm", readFileSync(file), saved.subarray(0, 12))
        .setAAD(Buffer.from(name)).setAuthTag(saved.subarray(12, 28));
      return Buffer.concat([d.update(saved.subarray(28)), d.final()]).toString("utf8");
    } catch {
      // Restored without its key: counts as not set and has to be entered again.
      return "";
    }
  }
  const note = (actor, action, target = "", detail = "") => {
    run("delete from audit where at<?", now() - 365 * 86400);
    run("insert into audit(at,actor,action,target,detail) values(?,?,?,?,?)", now(), actor, action, target, detail);
  };
  return { adopt, addOrg, handleName, freeHandle, addAccount, setting, set, secret, setSecret, note };
}
