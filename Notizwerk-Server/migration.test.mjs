import { app } from "./server.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readdirSync, rmSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { tmpdir } from "node:os";
// Tables of server 0.12. Server 0.10 lacks the last three.
const old = `
 CREATE TABLE users(id TEXT PRIMARY KEY,login TEXT UNIQUE,name TEXT,role TEXT,pass TEXT,disabled INTEGER DEFAULT 0,reset INTEGER DEFAULT 0);
 CREATE TABLE courses(id TEXT PRIMARY KEY,title TEXT,owner TEXT REFERENCES users(id));
 CREATE TABLE members(course TEXT REFERENCES courses(id),user TEXT REFERENCES users(id),PRIMARY KEY(course,user));
 CREATE TABLE sections(id TEXT PRIMARY KEY,course TEXT REFERENCES courses(id),title TEXT,UNIQUE(course,title));
 CREATE TABLE materials(id TEXT PRIMARY KEY,section TEXT REFERENCES sections(id),title TEXT,pages TEXT,created INTEGER);
 CREATE TABLE jobs(id TEXT PRIMARY KEY,material TEXT REFERENCES materials(id),student TEXT REFERENCES users(id),state TEXT,rev INTEGER,updated INTEGER,content TEXT,feedback TEXT,UNIQUE(material,student));
 INSERT INTO users(id,login,name,role) VALUES('l','lehrer','L','teacher'),('a','anna','Anna','student'),('b','ben','Ben','student');
 INSERT INTO courses VALUES('k','Chemie','l');
 INSERT INTO members VALUES('k','a');
 INSERT INTO sections VALUES('s1','k','Allgemein'),('s2','k','Alkane');
 INSERT INTO materials VALUES('m1','s2','Ethan','[{"title":"E"}]',5),('m2','s2','Butan','[{"title":"B"}]',5);
 INSERT INTO jobs VALUES('j1','m1','a','reviewed',4,9,'[{"answer":"42"}]','Gut'),('j2','m1','b','open',0,9,null,'');`;
const newer = `
 CREATE TABLE shared_materials(material TEXT PRIMARY KEY REFERENCES materials(id));
 CREATE TABLE notebook_notes(material TEXT PRIMARY KEY REFERENCES materials(id));
 CREATE TABLE live_pages(id TEXT PRIMARY KEY,section TEXT REFERENCES sections(id),author TEXT REFERENCES users(id),title TEXT,pages TEXT,rev INTEGER,updated INTEGER);
 INSERT INTO materials VALUES('m3','s1','Eigene','[{"title":"N"}]',5);
 INSERT INTO notebook_notes VALUES('m3');
 INSERT INTO jobs VALUES('j3','m3','a','open',1,9,'[{"answer":"n"}]','');
 INSERT INTO shared_materials VALUES('m1');
 INSERT INTO live_pages VALUES('p1','s2','l','Tafel','[{"title":"T"}]',7,9);`;
function prepare(t, sql) {
  const directory = mkdtempSync(tmpdir() + "/nw-");
  t.after(() => rmSync(directory, { recursive: true }));
  const open = () => new DatabaseSync(directory + "/kurse.sqlite");
  const db = open();
  db.exec(sql);
  db.close();
  const start = async () => {
    const srv = await app({ directory, local: true });
    await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
    await new Promise((ok) => srv.close(ok));
  };
  return { directory, open, start };
}
const backups = (d) => readdirSync(d).filter((f) => f.startsWith("kurse-vor-"));
test("Umstellung einer Datenbank 0.12", async (t) => {
  const { directory, open, start } = prepare(t, old + newer);
  await start();
  await start();
  assert.equal(backups(directory).length, 1);
  const db = open();
  const rows = db
    .prepare(
      `select n.id,n.area,n.owner,n.fixed,n.source,p.title as section,l.rev,l.state,l.feedback,l.content,l.author
       from nodes n join leaves l on l.node=n.id left join nodes p on p.id=n.parent order by n.id`,
    )
    .all();
  const brief = Object.fromEntries(rows.map((r) => [r.id, [r.area, r.section, r.owner, r.fixed, r.source, r.rev, r.state]]));
  assert.deepEqual(brief, {
    j1: ["student", "Alkane", "a", 1, "m1", 4, "reviewed"],
    j2: ["student", "Alkane", "b", 1, "m1", 0, "open"],
    j3: ["student", "Allgemein", "a", 0, null, 1, "open"],
    m1: ["library", "Alkane", null, 0, null, 1, null],
    m2: ["prep", "Alkane", null, 0, null, 1, null],
    p1: ["library", "Alkane", null, 0, null, 7, null],
  });
  assert.equal(rows[0].feedback, "Gut");
  assert.equal(rows[0].content, '[{"answer":"42"}]');
  assert.equal(db.prepare("select count(*) as n from sheets").get().n, 4);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(), []);
  db.close();
});
test("Umstellung einer Datenbank 0.10", async (t) => {
  const { open, start } = prepare(t, old);
  await start();
  const db = open();
  assert.equal(db.prepare("select count(*) as n from leaves").get().n, 4);
  db.close();
});
test("Abbruch lässt die alte Datenbank unverändert", async (t) => {
  const { directory, open, start } = prepare(
    t,
    old + "INSERT INTO materials VALUES('m9',null,'Ohne Abschnitt','[]',5);",
  );
  await assert.rejects(start());
  const db = open();
  assert.equal(db.prepare("select count(*) as n from jobs").get().n, 2);
  assert.equal(db.prepare("select count(*) as n from sqlite_master where name='nodes'").get().n, 0);
  assert.equal(db.prepare("PRAGMA user_version").get().user_version, 0);
  assert.equal(backups(directory).length, 1);
  db.close();
});
