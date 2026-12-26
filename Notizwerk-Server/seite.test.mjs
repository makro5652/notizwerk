import { test } from "node:test";
import assert from "node:assert/strict";
import { changes, drawable, hit, merge, page, pictured, stroke } from "./public/seite.js";

test("Seiten im Browser: Zusammenführen, Vergleich mit dem Bild, Treffer", () => {
  const t = (id, value = "") => ({ id, value, kind: "Text", ink: {} });
  const ids = (l) => l.map((x) => x.id + x.value).join();
  const [a, b, c] = [t("a"), t("b"), t("c")];
  assert.equal(ids(merge([a, b], [a, b, c], [a, t("d"), b])), "a,d,b,c", "Neues von beiden");
  assert.equal(ids(merge([a, b], [b], [a, b, c])), "b,c", "Hier gelöscht");
  assert.equal(ids(merge([a, b], [a, b, c], [b])), "b,c", "Dort gelöscht");
  assert.equal(ids(merge([a], [], [t("a", "neu")])), "aneu", "Dort geändert, hier gelöscht");
  assert.equal(ids(merge([a], [t("a", "neu")], [])), "aneu", "Hier geändert, dort gelöscht");
  assert.equal(ids(merge([a], [t("a", "neu")], [t("a")])), "aneu");
  const both = merge([a], [t("a", "hier")], [t("a", "dort")]);
  assert.deepEqual([both.map((x) => x.value).sort(), new Set(both.map((x) => x.id)).size], [["dort", "hier"], 2]);
  // The same change on both sides, for example after a lost answer, is not doubled.
  assert.equal(ids(merge([a], [a, c], [t("a"), t("c")])), "a,c");

  const before = { items: [t("a"), { ...t("b"), hidden: true }, t("c")] };
  const now = { items: [t("a"), { ...t("b"), hidden: true }, t("c", "neu"), t("d")] };
  const seen = pictured(before, now), r = changes(seen, now);
  assert.deepEqual([[...r.hidden], ids(r.fresh)], [["c"], "cneu,d"]);
  assert.deepEqual([...changes(seen, { ...now, items: now.items.slice(1) }).hidden].sort(), ["a", "c"]);

  const s = stroke("Stift", [[10, 10], [110, 10]], { color: "000000", width: 4 });
  assert.deepEqual(s.box, [[8, 8], [104, 4]]);
  assert.ok(hit(s, [60, 13], 2) && !hit(s, [60, 20], 2) && drawable(s));
  assert.ok(hit({ ...s, angle: Math.PI / 2 }, [60, 50], 2) && !hit({ ...s, angle: Math.PI / 2 }, [100, 10], 2));
  assert.ok(!drawable({ ...s, ink: { ...s.ink, tip: {} } }));
  const p = page(crypto.randomUUID(), crypto.randomUUID(), "", "Endlos", "Punkte", new Date(2026, 11, 26)).page;
  assert.deepEqual([p.name, p.items[0].value, p.items[1].value], ["Samstag, 26. Dezember 2026", "", "Samstag, 26. Dezember 2026"]);
});
