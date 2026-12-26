// Pictures and PDF pages of the objects. `get` answers at once, `ready` tells when there is more.
import { fileOf, names } from "./store.js";
let pdfjs;
export const pdfLib = () =>
  (pdfjs ??= import("/pdf.mjs").then((m) => {
    m.GlobalWorkerOptions.workerSrc = "/pdf.worker.mjs";
    return m;
  }));
export const openPDF = async (blob) => (await pdfLib()).getDocument({ data: new Uint8Array(await blob.arrayBuffer()), isEvalSupported: false }).promise;
const known = new Map(), documents = new Map();
const isPDF = (name) => /\.pdf$/i.test(name);
async function load(name, index) {
  if (!isPDF(name)) {
    const blob = await fileOf(name), image = new Image();
    image.src = URL.createObjectURL(/\.svg$/i.test(name) ? new Blob([blob], { type: "image/svg+xml" }) : blob);
    await image.decode().catch(() => {
      throw { missing: true };
    });
    return { image };
  }
  if (!documents.has(name)) documents.set(name, fileOf(name).then(openPDF));
  const doc = await documents.get(name).catch((e) => {
    documents.delete(name);
    throw e;
  });
  const page = await doc.getPage(Math.min(doc.numPages, Math.max(1, index)));
  // shortcut: one picture of 2400 dots for every zoom, draw sharper parts when somebody reads very small print.
  const size = page.getViewport({ scale: 1 }), viewport = page.getViewport({ scale: 2400 / Math.max(size.width, size.height) });
  const canvas = Object.assign(document.createElement("canvas"), { width: viewport.width, height: viewport.height });
  await page.render({ canvas, viewport }).promise;
  page.cleanup();
  return { pdf: doc, page: canvas };
}
export const media = {
  ready: () => {},
  get(name, index = 1) {
    if (!name) return null;
    if (!names.has(name)) return { missing: true };
    const key = isPDF(name) ? name + "#" + index : name;
    let e = known.get(key);
    if (!e) {
      known.set(key, (e = { value: null }));
      e.job = load(name, index)
        .then((v) => (e.value = v))
        .catch((x) => {
          e.value = x?.missing ? x : null;
          // Offline: another attempt after a while.
          if (!e.value) setTimeout(() => known.delete(key), 15000);
        })
        .finally(() => media.ready());
      // Pages of a PDF are large, only the last ones stay.
      const pages = [...known.keys()].filter((k) => k.includes("#"));
      if (pages.length > 24) known.delete(pages[0]);
    }
    return e.value;
  },
  // Waits until everything on a page is there. For output and small pictures.
  async all(page) {
    const list = page.items.filter((t) => t.kind === "Bild" || t.kind === "PDF");
    for (const t of list) this.get(t.asset, t.index);
    await Promise.all(list.map((t) => (known.get(t.asset) ?? known.get(t.asset + "#" + t.index))?.job));
  },
};
