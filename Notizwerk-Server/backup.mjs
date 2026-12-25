import { DatabaseSync } from "node:sqlite";
import { resolve } from "node:path";
import { createReadStream, unlinkSync } from "node:fs";
import { pipeline } from "node:stream/promises";
import { randomUUID } from "node:crypto";
if (process.stdout.isTTY) throw Error("Bitte Ausgabe in eine Datei umleiten.");
const directory = process.env.DATA_DIR || "./data";
const file = resolve(directory, randomUUID() + ".sqlite");
const db = new DatabaseSync(resolve(directory, "kurse.sqlite"), {
  readOnly: true,
});
try {
  db.prepare("VACUUM INTO ?").run(file);
  db.close();
  const copy = new DatabaseSync(file);
  copy.exec("DELETE FROM sessions; DELETE FROM devices; DELETE FROM tokens; DELETE FROM sync_guests; VACUUM");
  if (copy.prepare("PRAGMA integrity_check").get().integrity_check !== "ok")
    throw Error("Datenbankfehler");
  copy.close();
  await pipeline(createReadStream(file), process.stdout);
} finally {
  try {
    unlinkSync(file);
  } catch {}
}
