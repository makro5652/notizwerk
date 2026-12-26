// Reads and writes the RTF of NSAttributedString on Mac and iPad.
// A run is { text, face, size, color } plus what differs from plain text:
//   bold, italic, underline, strike: true · sup: 1 or -1 · back: highlight colour · link: address
// and for its paragraph:
//   align: "center" | "right" | "justify" · indent: of the first line in points · hang: further indent of the
//   other lines · line: multiple of the line height · list: "•" | "☐" | "☑" | "1." (information only)
// Line ends and list markers are part of the text, as in the app. Colours are six hex digits.
// face is "System", "Mono" (monospaced system font), a family or the full name of a special cut.
// lossy: true marks formatting that a run cannot express. writeRich refuses such runs.
const charsets = { 0: "windows-1252", 128: "shift_jis", 129: "euc-kr", 134: "gbk", 136: "big5", 161: "windows-1253", 162: "windows-1254", 177: "windows-1255", 178: "windows-1256", 186: "windows-1257", 204: "windows-1251", 238: "windows-1250" };
const double = [128, 129, 134, 136];
const listed = /^[\t ]*([•☐☑]|[0-9]+\.)[\t ]+/;
const hex = (...rgb) => rgb.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("").toUpperCase();

const families = Object.fromEntries(["Times New Roman", "Helvetica Neue", "Courier New", "Comic Sans MS", "Avenir Next", "Trebuchet MS", "American Typewriter", "Gill Sans", "Hoefler Text", "Noteworthy", "Bradley Hand"].map((n) => [n.replaceAll(" ", ""), n]));

// Name in the file -> { face, bold, italic }.
export function faceOf(name) {
  if (/^\.(AppleSystemUIFontMonospaced|SF(NS|UI)?Mono)/.test(name)) return { face: "Mono", bold: /Bold|Heavy|Black/.test(name), italic: /Italic|Oblique/.test(name) };
  if (name.startsWith(".")) return { face: "System", bold: /Bold|Heavy|Black/.test(name), italic: /Italic|Oblique/.test(name) };
  const [, base, cut = ""] = name.match(/^([^-]*)(?:-(.*))?$/) ?? [null, name];
  const style = cut.replace(/(PS)?MT$/, "");
  if (!/^(Regular|Roman|Bold|Italic|Oblique|BoldItalic|BoldOblique)?$/.test(style)) return { face: name };
  const short = base.replace(/(PS)?(MT)?$/, "");
  // Where the family is written with spaces, only known ones are split. Otherwise the full name stays.
  const face = families[short] ?? (/[a-z][A-Z]/.test(short) ? name : short);
  return { face, bold: style.startsWith("Bold"), italic: /Italic|Oblique/.test(style) };
}

const skipped = new Set(["info", "stylesheet", "listtable", "listoverridetable", "generator", "header", "footer", "pntext", "pn"]);
// Control words that may stand in the file without changing what a run says.
const harmless = new Set(("rtf ansi ansicpg deff deflang deflangfe cocoartf cocoatextscaling cocoaplatform cocoasubrtf uc pardirnatural pardirrtl pardirltr partightenfactor " +
  "strikec ulc tx tqr tqc tqdec deftab widowctrl nowidctlpar viewkind paperw paperh margl margr margt margb vieww viewh lang langfe langnp kerning ltrpar rtlpar ltrch rtlch " +
  "itap ilvl viewscale fbidis ql hyphauto hyphfactor slmult").split(" "));
// Allowed with the value 0 only.
const zero = new Set("expnd expndtw outl strokewidth strokec shad sa sb ri slleading slminimum slmaximum up dn embo impr caps scaps ls striked obliqueness glnam".split(" "));

export function readRich(base64) {
  const source = atob(base64), fonts = {}, colors = [], runs = [];
  if (!source.startsWith("{\\rtf")) return [];
  let lossy = false, extended = null, bytes = [], entry = null, rgb = [0, 0, 0], number = [], started = 0, skip = 0;
  const plain = { font: null, size: 12, bold: false, italic: false, underline: false, strike: false, sup: 0, cf: 0, cb: 0 };
  const start = { align: null, li: 0, fi: 0, line: 1, sl: 0 };
  let s = { ...plain, ...start, to: "text", link: null, uc: 1 };
  const stack = [];
  const flush = () => {
    if (!bytes.length) return;
    const list = new Uint8Array(bytes);
    bytes = [];
    put(new TextDecoder(charsets[fonts[s.font]?.charset] ?? "windows-1252").decode(list));
  };
  function put(text) {
    if (s.to === "text") {
      const run = runs.at(-1);
      if (run && run.s === s) run.text += text;
      else runs.push({ text, s });
    } else if (s.to === "font") entry.name += text;
    else if (s.to === "color") {
      for (const c of text) if (c === ";") colors.push(started ? hex(...rgb) : null), (rgb = [0, 0, 0]), (started = 0);
    } else if (s.to === "extended") {
      for (const c of text) {
        if (c !== ";") continue;
        if (extended === "srgb" && number.length === 3) colors[s.n.i] = hex(...number.map((v) => (v / 100000) * 255));
        if (extended === "gray" && number.length === 1) colors[s.n.i] = hex(...Array(3).fill((number[0] / 100000) * 255));
        // The first entries stand for "none" and white.
        if (extended === null && s.n.i < 2) colors[s.n.i] = null;
        s.n.i++;
        (extended = null), (number = []);
      }
    } else if (s.to === "address") s.field.address += text;
  }
  // Runs refer to their state, so every change gets a new one.
  const set = (change) => (s = { ...s, ...change });
  const token = /\\([a-zA-Z]+)(-?\d+)? ?|\\'([0-9a-fA-F]{2})|\\([^a-zA-Z'])|([{}])|([^\\{}\r\n]+)|[\r\n]+/gy;
  for (let m; (m = token.exec(source)); ) {
    const [, word, digits, code, sign, brace, text] = m, n = digits == null ? null : +digits;
    if (code) {
      if (skip) skip--;
      else bytes.push(parseInt(code, 16));
      continue;
    }
    // The second half of a wide character may be a plain letter.
    if (text && bytes.length && double.includes(fonts[s.font]?.charset) && open(bytes, fonts[s.font].charset)) {
      bytes.push(text.charCodeAt(0));
      flush();
      if (text.length > 1) put(text.slice(1));
      continue;
    }
    flush();
    if (text) {
      const rest = text.slice(skip);
      skip = Math.max(0, skip - text.length);
      if (rest) put(/[\x80-\xff]/.test(rest) ? new TextDecoder("windows-1252").decode(Uint8Array.from(rest, (c) => c.charCodeAt(0))) : rest);
    } else if (brace === "{") {
      skip = 0;
      stack.push(s);
      // Text behind the group must not join the run before it.
      s = { ...s };
    } else if (brace) {
      skip = 0;
      s = stack.pop() ?? s;
    } else if (sign) {
      if (sign === "*") set({ to: "unknown" });
      else if (sign === "\n" || sign === "\r") put("\n");
      else if (sign === "~") put("\u00a0");
      else if (sign === "_") put("\u2011");
      else if ("\\{}".includes(sign)) skip ? skip-- : put(sign);
    } else if (word) {
      const on = n !== 0;
      if (word === "fonttbl") set({ to: "font" });
      else if (word === "colortbl") set({ to: "color" });
      else if (word === "expandedcolortbl") set({ to: "extended", n: { i: 0 } });
      else if (word === "field") set({ field: { address: "" } });
      else if (word === "fldinst") set({ to: "address", field: s.field ?? { address: "" } });
      else if (word === "fldrslt") {
        const link = s.field?.address.match(/^\s*HYPERLINK\s+"([^"]*)"/)?.[1] ?? null;
        if (!link) lossy = true;
        set({ to: "text", link });
      } else if (skipped.has(word)) set({ to: "unknown" });
      else if (word === "pict" || word === "NeXTGraphic" || word === "object") (lossy = true), set({ to: "unknown" });
      else if (s.to === "unknown") continue;
      else if (s.to === "font") {
        if (word === "f") entry = fonts[n] = { name: "", charset: 0 };
        else if (word === "fcharset" && entry) entry.charset = n;
      } else if (s.to === "color") {
        const i = ["red", "green", "blue"].indexOf(word);
        if (i >= 0) (rgb[i] = n), (started = 1);
      } else if (s.to === "extended") {
        if (word === "cssrgb") extended = "srgb";
        else if (word === "csgray") extended = "gray";
        else if (word === "c") number.push(n);
        else if (word.startsWith("cs")) extended = "other";
      } else if (word === "u") {
        put(String.fromCharCode(n & 0xffff));
        skip = s.uc;
      } else if (word === "uc") set({ uc: n });
      else if (word === "par") put("\n");
      else if (word === "tab") put("\t");
      else if (word === "line") put("\u2028");
      else if (word === "f") set({ font: n });
      else if (word === "fs") set({ size: n / 2 });
      else if (word === "fsmilli") set({ size: n / 1000 });
      else if (word === "b") set({ bold: on });
      else if (word === "i") set({ italic: on });
      else if (word === "ul") set({ underline: on });
      else if (word === "ulnone") set({ underline: false });
      else if (word === "strike") set({ strike: on });
      else if (word === "super") set({ sup: on ? 1 : 0 });
      else if (word === "sub") set({ sup: on ? -1 : 0 });
      else if (word === "nosupersub") set({ sup: 0 });
      else if (word === "cf") set({ cf: n });
      else if (word === "cb" || word === "highlight") set({ cb: n });
      else if (word === "plain") set(plain);
      else if (word === "pard") set(start);
      else if (word === "ql") set({ align: null });
      else if (word === "qc") set({ align: "center" });
      else if (word === "qr") set({ align: "right" });
      else if (word === "qj") set({ align: "justify" });
      else if (word === "li") set({ li: n / 20 });
      else if (word === "fi") set({ fi: n / 20 });
      else if (word === "sl") set({ sl: n });
      else if (word === "listtext") lossy = true;
      else if (word === "emdash") put("—");
      else if (word === "endash") put("–");
      else if (word === "bullet") put("•");
      else if (word === "lquote") put("‘");
      else if (word === "rquote") put("’");
      else if (word === "ldblquote") put("“");
      else if (word === "rdblquote") put("”");
      else if (zero.has(word) ? n : !harmless.has(word)) lossy = true;
      if (word === "slmult") set({ line: s.sl > 0 ? s.sl / 240 : 1, sl: 0 });
      else if (word === "tx" && n % 560) lossy = true;
    }
  }
  flush();
  const out = [];
  let para = null;
  for (const { text, s: a } of runs) {
    const font = faceOf((fonts[a.font]?.name ?? "Helvetica").replace(/;.*$/, "").trim());
    if (a.sl) lossy = true; // A fixed line height.
    const run = { face: font.face, size: a.size, color: colors[a.cf] ?? "000000" };
    if (a.bold || font.bold) run.bold = true;
    if (a.italic || font.italic) run.italic = true;
    if (a.underline) run.underline = true;
    if (a.strike) run.strike = true;
    if (a.sup) run.sup = a.sup;
    if (colors[a.cb]) run.back = colors[a.cb];
    if (a.link) run.link = a.link;
    // The first characters of a paragraph decide about all of it.
    for (const part of text.match(/[^\n]*\n|[^\n]+/g) ?? []) {
      if (!para) {
        para = {};
        if (a.align) para.align = a.align;
        if (a.li + a.fi) para.indent = a.li + a.fi;
        if (a.fi) para.hang = -a.fi;
        if (a.line !== 1) para.line = a.line;
      }
      add(out, { text: part, ...run, ...para });
      if (part.endsWith("\n")) para = null;
    }
  }
  // List marker of each paragraph, when all of its text is known.
  let from = 0;
  const marker = (to) => {
    const m = out.slice(from, to).map((r) => r.text).join("").match(listed)?.[1];
    if (m) for (let i = from; i < to; i++) out[i].list = /\d/.test(m) ? "1." : m;
    from = to;
  };
  out.forEach((r, i) => r.text.endsWith("\n") && marker(i + 1));
  marker(out.length);
  const joined = [];
  for (const r of out) add(joined, r);
  if (lossy) for (const r of joined) r.lossy = true;
  return joined;
}
// True if the bytes end with the first half of a wide character.
function open(bytes, charset) {
  let half = false;
  for (const b of bytes) half = !half && b >= 0x81 && !(charset === 128 && b >= 0xa0 && b <= 0xdf);
  return half;
}
function add(list, run) {
  const last = list.at(-1), { text, ...style } = run;
  if (last) {
    const { text: before, ...old } = last;
    // A paragraph keeps its own run, unless the next one looks the same.
    if (JSON.stringify(old) === JSON.stringify(style)) return void (last.text = before + text);
  }
  list.push({ ...run });
}

const words = new Set("text face size color bold italic underline strike sup back link align indent hang line list lossy".split(" "));
const escape = (text) =>
  text.replace(/[\\{}]/g, "\\$&").replace(/\n/g, "\\\n").replace(/[^\x00-\x7f]/g, (c) => {
    const n = c.charCodeAt(0);
    return `\\uc0\\u${n > 32767 ? n - 65536 : n} `;
  });
// base64 of the RTF, or null if something could not be written without loss.
export function writeRich(runs) {
  const fonts = [], colors = [], body = [];
  const index = (list, v) => (list.includes(v) ? list.indexOf(v) : list.push(v) - 1);
  let fresh = true;
  for (const r of runs) {
    const { text, face = "System", size, color = "000000", back, align, indent = 0, line = 1, link } = r;
    const fine = typeof text === "string" && !r.lossy && Object.keys(r).every((k) => words.has(k)) && size > 0 && size < 2000 && /^[0-9a-f]{6}$/i.test(color)
      && (back == null || /^[0-9a-f]{6}$/i.test(back)) && [0, 1, -1].includes(r.sup ?? 0) && [undefined, null, "left", "center", "right", "justify"].includes(align)
      && (link == null || /^[\x21-\x7e]+$/.test(link)) && !/["\\{}]/.test(link ?? "") && /^[\x20-\x7e]+$/.test(face) && !/[\\{};]/.test(face) && !/[\0-\x08\x0b-\x1f\ufffc]/.test(text)
      && [indent, r.hang ?? 0, line].every(Number.isFinite) && line > 0;
    if (!fine) return null;
    if (!text) continue;
    const f = index(fonts, face === "System" ? ".AppleSystemUIFont" : face === "Mono" ? ".AppleSystemUIFontMonospaced-Regular" : face);
    const [cf, cb] = [index(colors, color.toUpperCase()) + 2, back ? index(colors, back.toUpperCase()) + 2 : 1];
    const half = size * 2, letters = `\\f${f}\\b${r.bold ? 1 : 0}\\i${r.italic ? 1 : 0}\\fs${Math.round(half)}${Number.isInteger(half) ? "" : `\\fsmilli${Math.round(size * 1000)}`} \\cf${cf} \\cb${cb} `
      + `${r.underline ? "\\ul" : "\\ulnone"} ${r.strike ? `\\strike \\strikec${cf}` : "\\strike0\\striked0"} ${r.sup === 1 ? "\\super" : r.sup === -1 ? "\\sub" : "\\nosupersub"} `;
    for (const part of text.match(/[^\n]*\n|[^\n]+/g)) {
      if (fresh) {
        const [first, rest] = [Math.round(indent * 20), Math.round((r.hang ?? 0) * 20)];
        const tabs = Array.from({ length: 12 }, (_, i) => `\\tx${560 * (i + 1)}`).join("");
        body.push(`\\pard${tabs}${first + rest ? `\\li${first + rest}` : ""}${rest ? `\\fi${-rest}` : ""}${line !== 1 ? `\\sl${Math.round(line * 240)}\\slmult1` : ""}\\pardirnatural`
          + `${{ center: "\\qc", right: "\\qr", justify: "\\qj" }[align] ?? ""}\\partightenfactor0\n`);
      }
      fresh = part.endsWith("\n");
      const words = letters + escape(part);
      body.push(link ? `{\\field{\\*\\fldinst{HYPERLINK "${link}"}}{\\fldrslt ${words}}}` : words);
    }
  }
  const parts = (c) => [0, 2, 4].map((i) => parseInt(c.slice(i, i + 2), 16));
  const rtf = `{\\rtf1\\ansi\\ansicpg1252\\cocoartf2822\n\\cocoatextscaling0\\cocoaplatform0{\\fonttbl${fonts.map((n, i) => `\\f${i}\\fnil\\fcharset0 ${n};`).join("")}}\n`
    + `{\\colortbl;\\red255\\green255\\blue255;${colors.map((c) => "\\red%\\green%\\blue%;".replace(/%/g, ((v) => () => v.shift())(parts(c)))).join("")}}\n`
    + `{\\*\\expandedcolortbl;;${colors.map((c) => "\\cssrgb" + parts(c).map((v) => `\\c${Math.round((v / 255) * 100000)}`).join("") + ";").join("")}}\n${body.join("")}}`;
  return btoa(rtf);
}
