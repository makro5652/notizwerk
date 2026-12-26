import { test } from "node:test";
import assert from "node:assert/strict";
import { bounds, finish, hit, matrix, apply } from "./public/app/format.js";
import { brushSamples, seed } from "./public/app/brushes.js";
import { readRich, writeRich } from "./public/app/rtf.js";

test("Seitenformat: Box, Drehung, Treffer, Pinsel", () => {
  const ink = { color: "000000", end: "00A991", gradient: false, width: 4, smooth: 0, enabled: true };
  const line = finish({ id: "a", kind: "Stift", ink, points: [[10, 10], [110, 10]] });
  assert.deepEqual([line.box, line.points], [[[8, 8], [104, 4]], [[2, 2], [102, 2]]]);
  const turned = { ...line, id: "b", angle: Math.PI / 2 };
  assert.deepEqual(bounds(turned).map(Math.round), [58, -42, 4, 104]);
  assert.deepEqual(apply(matrix({ ...line, sx: -1 }), [8, 8]), [112, 8]);
  const page = { items: [line, turned, { ...line, id: "c", locked: true }, { ...line, id: "d", layer: "Lösung" }, { id: "kaputt" }], off: ["Lösung"] };
  assert.equal(hit(page, [30, 10], 1).id, "a");
  assert.equal(hit(page, [60, 50], 1).id, "b");
  assert.equal(hit(page, [30, 10], 1, () => true).id, "c");
  assert.equal(hit(page, [30, 30], 1), null);
  const box = { id: "r", kind: "Rechteck", ink, box: [[0, 0], [100, 100]] };
  assert.equal(hit({ items: [box] }, [50, 50], 1), null);
  assert.equal(hit({ items: [{ ...box, fill: "FF0000" }] }, [50, 50], 1).id, "r");
  // The random numbers of the app, see Grain in Brushes.swift.
  const M = (1n << 64n) - 1n;
  for (const index of [0, 77, 2467287]) {
    let s = ((BigInt(index) + 1n) * 0x9e3779b97f4a7c15n) & M;
    s = ((s ^ (s >> 30n)) * 0xbf58476d1ce4e5b9n) & M;
    s ^= s >> 27n;
    const next = seed(index);
    for (let k = 0; k < 20; k++) {
      s = (s * 6364136223846793005n + 1442695040888963407n) & M;
      assert.equal(next(), Number(s >> 40n) / 16777216);
    }
  }
  // An erased piece keeps the pattern of the whole stroke.
  const dots = { ...line, ink: { ...ink, tip: "Perlen", spacing: 2 } }, piece = { ...dots, points: [[42, 2], [102, 2]], strokeStart: 40, strokeLength: 100 };
  const places = (t) => brushSamples(t).map((s) => [Math.round(s.x), s.index]);
  assert.deepEqual(places(piece), places(dots).filter(([x]) => x >= 42));
});

test("Formatierter Text: lesen, was die App schreibt, und verlustfrei zurück", () => {
  // Written by NSAttributedString on a Mac, shortened.
  const rtf = String.raw`{\rtf1\ansi\ansicpg1252\cocoartf2908
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fnil\fcharset0 .AppleSystemUIFont;\f1\froman\fcharset0 TimesNewRomanPS-BoldMT;\f2\fnil\fcharset134 PingFangSC-Regular;}
{\colortbl;\red255\green255\blue255;\red25\green36\blue49;\red255\green236\blue118;}
{\*\expandedcolortbl;;\cssrgb\c12549\c18824\c25098;\cssrgb\c100000\c93333\c53333;}
\pard\tx560\tx1120\li260\fi-260\sl360\slmult1\pardirnatural\qc\partightenfactor0

\f0\fs36 \cf2 \'95 Gr\'f6\'dfe \uc0\u9744  \u55357 \u56832 \
\pard\tx560\pardirnatural\partightenfactor0
\f1\b\fs26\fsmilli13300 \cf2 \cb3 fett\cb1  \f0\b0 H\sub 2\nosupersub O {\field{\*\fldinst{HYPERLINK "https://example.org/a?b=c"}}{\fldrslt \ul Ziel}}\ulnone \\\{x\}
\f2 \'c8\'d5\'b1\'be\'d5\'5a}`.replaceAll("\r", "");
  const runs = readRich(btoa(rtf)), base = { face: "System", size: 18, color: "203040" }, small = { ...base, size: 13.3 };
  assert.deepEqual(runs, [
    { text: "• Größe ☐ 😀\n", ...base, align: "center", hang: 13, line: 1.5, list: "•" },
    { text: "fett", ...small, face: "Times New Roman", bold: true, back: "FFEE88" },
    { text: " ", ...small, face: "Times New Roman", bold: true },
    { text: "H", ...small },
    { text: "2", ...small, sup: -1 },
    { text: "O ", ...small },
    { text: "Ziel", ...small, underline: true, link: "https://example.org/a?b=c" },
    { text: "\\{x}", ...small },
    { text: "日本語", ...small, face: "PingFangSC-Regular" },
  ]);
  assert.deepEqual(readRich(writeRich(runs)), runs);
  assert.equal(writeRich([{ text: "a", size: 12, schatten: 1 }]), null);
  assert.equal(writeRich([{ text: "a", size: 12, link: 'x"}' }]), null);
  // Spacing between paragraphs has no place in a run.
  assert.equal(writeRich(readRich(btoa(String.raw`{\rtf1\ansi{\fonttbl\f0 Arial;}\pard\sa120 \f0\fs24 x}`))), null);
  assert.deepEqual(readRich(btoa("kein RTF")), []);
});
