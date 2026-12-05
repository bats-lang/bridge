// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_book, in jsdom: the app asks for six files with
// external_next_outside (keyword: external outside). The native app hands a
// URL before the bridge loads, the page is opened at ?shared=1 with one file
// in the cache bats-shared (as the service worker keeps a share), the system
// opens the app with a file (launchQueue), and the native app hands a URL
// whose answer is 404, one whose fetch is rejected and one whose body cannot
// be read. The constructors JS never gives are played with the same bridge.js
// rewritten where it hands the code to the app: a code 9 and a handle (4242)
// JS did not hand out, each for a URL whose fetch is rejected. Prints what the
// app logged, in order, then what the stand-in fetch was asked and what is
// left in the cache.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
// bridge.js boots itself at its end; keep only loadWASM (and the early
// code, which defines batsNative)
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_book: ${Buffer.byteLength(src) <= 146499}`);

let n = 0;
async function play(title, text, hand) {
  console.log(`== ${title}`);
  // the bridge of the play before set these: each play hands to its own
  delete globalThis.batsExternalDeliver;
  delete globalThis.batsExternalEarly;
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/?shared=1', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const asked = [];
  const answer = (status, body) => ({ ok: status === 200, status, headers: { get: () => null }, arrayBuffer: body });
  global.fetch = async (url) => {
    asked.push(String(url));
    switch (String(url)) {
      case '/doc.epub': return answer(200, async () => new Uint8Array([1, 2, 3]).buffer);
      case '/missing': return answer(404, async () => new ArrayBuffer(0));
      case '/torn': return answer(200, async () => { throw new Error('torn'); });
      default: throw new Error('refused');
    }
  };
  const sharedKey = { url: 'http://localhost/shared/0/Shared.epub' };
  const kept = new Map(hand ? [] : [[sharedKey, new Uint8Array([7, 8, 9])]]);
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
  const tmp = join(tmpdir(), `bridge-external-outside-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  if (hand) globalThis.batsNative.deliverFile('/refused', 'Refused.epub');
  else globalThis.batsNative.deliverFile('/doc.epub', 'Doc.epub');
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await new Promise(r => setTimeout(r, 50));
  if (!hand) {
    consumer({ files: [{ getFile: async () => ({ name: 'notes.txt', arrayBuffer: async () => new Uint8Array([4, 5, 6]).buffer }) }] });
    await new Promise(r => setTimeout(r, 50));
    globalThis.batsNative.deliverFile('/missing', 'Gone.epub');
    globalThis.batsNative.deliverFile('/refused', 'Refused.epub');
    globalThis.batsNative.deliverFile('/torn', 'Torn.epub');
  }
  await new Promise(r => setTimeout(r, 200));
  console.log = consoleLog;
  // the text of an Error holds its stack, which names this machine's paths:
  // only its name and message are printed
  const plain = (l) => {
    const t = l.replace(/^\[bats:info\] /, '');
    if (!t.startsWith('{"name"')) return l;
    const e = JSON.parse(t);
    return `[bats:info] {"name":${JSON.stringify(e.name)},"message":${JSON.stringify(e.message)}}`;
  };
  for (const l of lines) console.log(plain(l));
  console.log(`fetched: ${asked.join(' ')}`);
  console.log(`left in bats-shared: ${kept.size}`);
}

await play('the documented answers', src, false);
const CALL = 'settle(id, code);';
const first = src.indexOf('async function externalHandOutside(');
if (first < 0) throw new Error('bridge.js: externalHandOutside not found');
const at = src.indexOf(CALL, first);
if (at < 0) throw new Error('bridge.js: its settle call not found');
const cut = (to) => src.slice(0, at) + to + src.slice(at + CALL.length);
await play('a code JS never gives', cut('settle(id, 9);'), true);
await play('a handle JS did not hand out', cut('settle(id, 4242);'), true);
console.log('done');
