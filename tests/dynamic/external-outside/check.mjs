// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_book, in jsdom: the app asks for four files with
// external_next_outside (keyword: external outside). The native app hands a
// URL before the bridge loads, the page is opened at ?shared=1 with one file
// in the cache bats-shared (as the service worker keeps a share), the system
// opens the app with a file (launchQueue), and the native app hands a URL
// that is not there. Prints what the app logged, in order, then what the
// stand-in fetch was asked and what is left in the cache.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const dom = new JSDOM(
  '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
  { url: 'http://localhost/?shared=1', pretendToBeVisual: true });
global.document = dom.window.document;
global.window = dom.window;
const asked = [];
global.fetch = async (url) => {
  asked.push(String(url));
  return String(url) === '/doc.epub'
    ? { ok: true, status: 200, headers: { get: () => null }, arrayBuffer: async () => new Uint8Array([1, 2, 3]).buffer }
    : { ok: false, status: 404, headers: { get: () => null }, arrayBuffer: async () => new ArrayBuffer(0) };
};
const sharedKey = { url: 'http://localhost/shared/0/Shared.epub' };
const kept = new Map([[sharedKey, new Uint8Array([7, 8, 9])]]);
global.caches = {
  open: async (name) => (name !== 'bats-shared' ? null : {
    keys: async () => [...kept.keys()],
    match: async (k) => ({ arrayBuffer: async () => kept.get(k).buffer }),
    delete: async (k) => kept.delete(k),
  }),
};
let consumer = null;
global.launchQueue = { setConsumer: (f) => { consumer = f; } };
const lines = [];
const consoleLog = console.log;
console.log = (...parts) => lines.push(parts.join(' '));

// bridge.js boots itself at its end; keep only loadWASM (and the early
// code, which defines batsNative)
const src = readFileSync('dist/bridge.js', 'utf-8');
const boot = src.lastIndexOf("\nconst root = document.getElementById('bats-root');");
if (boot < 0) throw new Error('bridge.js: boot code not found');
const tmp = join(tmpdir(), `bridge-external-outside-${process.pid}.mjs`);
writeFileSync(tmp, src.slice(0, boot) + '\n');
const { loadWASM } = await import(tmp);
unlinkSync(tmp);

globalThis.batsNative.deliverFile('/doc.epub', 'Doc.epub');
const root = document.getElementById('bats-root');
await loadWASM(readFileSync('dist/debug/app.wasm'), root, {});
await new Promise(r => setTimeout(r, 50));
consumer({ files: [{ getFile: async () => ({ name: 'notes.txt', arrayBuffer: async () => new Uint8Array([4, 5, 6]).buffer }) }] });
await new Promise(r => setTimeout(r, 50));
globalThis.batsNative.deliverFile('/missing', 'Gone.epub');
await new Promise(r => setTimeout(r, 100));
console.log = consoleLog;
for (const l of lines) console.log(l);
console.log(`fetched: ${asked.join(' ')}`);
console.log(`left in bats-shared: ${kept.size}`);
