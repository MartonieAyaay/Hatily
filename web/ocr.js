// Receipt OCR for the web build. Tesseract.js runs in a Web Worker using
// WebAssembly, so the photo never leaves the browser. Returns one entry per
// text line with its bounding box, as JSON, for the Dart row grouper.
let workerPromise = null;

function getWorker() {
  if (!workerPromise) {
    workerPromise = Tesseract.createWorker('eng').then(async (w) => {
      // psm 4: a single column of text of variable sizes - suits receipts.
      await w.setParameters({ tessedit_pageseg_mode: '4' });
      return w;
    });
    workerPromise.catch(() => { workerPromise = null; });
  }
  return workerPromise;
}

function collectLines(data) {
  if (Array.isArray(data.lines) && data.lines.length) return data.lines;
  const out = [];
  for (const b of data.blocks || [])
    for (const p of b.paragraphs || [])
      for (const l of p.lines || []) out.push(l);
  return out;
}

window.hatilyOcr = async function (bytes) {
  const worker = await getWorker();
  const blob = new Blob([bytes]);
  const { data } = await worker.recognize(blob, {}, { blocks: true });
  const lines = collectLines(data)
    .filter((l) => l.text && l.text.trim())
    .map((l) => ({ t: l.text.trim(), x0: l.bbox.x0, y0: l.bbox.y0, x1: l.bbox.x1, y1: l.bbox.y1 }));
  return JSON.stringify(lines);
};
