// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_outside_twin_answers, in jsdom against fake-indexeddb. The
// app calls the open, decompress, store and read twins with every outcome their
// own (bridge#280), and the old open and decompress, which are kept as they were,
// and logs each answer as a block: a line that starts with @ (the call), its
// constructor and, when JS wrote one, the text. The app starts its calls
// together, so the blocks come in the order the platform answers: they are
// sorted here. The platform is stood in for where jsdom has none or where an
// outcome cannot be had from the real one: a FileReader that fails, is aborted
// or throws (and an input whose files cannot be read), an indexedDB whose
// database cannot be opened, whose transaction aborts or whose transaction
// throws, a DecompressionStream that is missing or refuses its format, and a
// Response that cannot give the bytes. The constructors JS never gives are
// played with the same bridge.js rewritten where it hands the code over to the
// app: a code 9 and a handle (4242) JS did not hand out.
import 'fake-indexeddb/auto';
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_outside_twin_answers: ${Buffer.byteLength(src) <= 155599}`);

const rewrite = (from, to) => {
  if (!src.includes(from)) throw new Error(`bridge.js: ${from} not found`);
  return src.replace(from, to);
};

// gzip of "hello", 25 bytes
const GZIP = new Uint8Array([31, 139, 8, 0, 0, 0, 0, 0, 0, 3, 203, 72, 205, 201, 201, 7, 0, 134, 166, 16, 54, 5, 0, 0, 0]);

const realIndexedDB = globalThis.indexedDB;
const RealResponse = globalThis.Response;
const RealDecompressionStream = globalThis.DecompressionStream;

// The real Response, with a rejection told in words of our own: zlib's wording
// is not this test's
class Response {
  constructor(body) { this.real = new RealResponse(body); }
  arrayBuffer() { return this.real.arrayBuffer().catch(() => { throw new Error('not that compression'); }); }
}

// A FileReader that plays each file of the input "picker" by its name
class FileReader {
  readAsArrayBuffer(f) {
    if (f.name === 'throws') throw new TypeError('not a blob');
    setTimeout(() => {
      if (f.name === 'bad') { this.error = new Error('read failed'); this.onerror(); return; }
      if (f.name === 'abort') { this.error = null; if (this.onabort) this.onabort(); return; }
      if (f.name === 'badresult') Object.defineProperty(this, 'result', { get() { throw new Error('no result'); } });
      else this.result = new Uint8Array([1, 2, 3]).buffer;
      this.onload();
    });
  }
}

// An indexedDB whose database cannot be opened, whose transaction aborts (and
// whose read fails), or whose transaction throws
const brokenIndexedDB = (mode) => ({
  open() {
    const req = {};
    setTimeout(() => {
      if (mode === 'no-database') { req.error = new Error('blocked'); req.onerror(); return; }
      req.result = {
        transaction() {
          if (mode === 'throws') throw new Error('database closing');
          const tx = {
            error: new Error('quota'),
            objectStore: () => ({
              put() {},
              delete() {},
              get() { const rq = { error: new Error('read failed') }; setTimeout(() => rq.onerror()); return rq; },
            }),
          };
          setTimeout(() => { if (tx.onabort) tx.onabort(); });
          return tx;
        },
      };
      req.onsuccess();
    });
    return req;
  },
});

const setGlobal = (name, value) => Object.defineProperty(globalThis, name, { value, configurable: true, writable: true });

let n = 0;
async function play(title, text, keep, env = {}) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div>' +
    '<input id="picker" type="file"><input id="angry" type="file"></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  global.FileReader = FileReader;
  Object.defineProperty(document.getElementById('picker'), 'files',
    { value: ['ok', 'bad', 'abort', 'throws', 'badresult'].map((name) => ({ name })) });
  Object.defineProperty(document.getElementById('angry'), 'files',
    { get() { throw new Error('files unreadable'); } });
  setGlobal('indexedDB', env.indexedDB || realIndexedDB);
  setGlobal('Response', env.Response || Response);
  if ('DecompressionStream' in env) setGlobal('DecompressionStream', env.DecompressionStream);
  else setGlobal('DecompressionStream', RealDecompressionStream);
  if (env.DecompressionStream === null) delete globalThis.DecompressionStream;
  global.fetch = async (url) => {
    if (String(url) !== 'http://localhost/gzip') throw new Error('refused');
    return { ok: true, status: 200, url: 'http://localhost/gzip', headers: { get: () => null },
      arrayBuffer: async () => GZIP.buffer.slice(0) };
  };
  const lines = [];
  const consoleLog = console.log;
  console.log = (...parts) => lines.push(parts.join(' ').replace(/^\[bats:\w+\] /, ''));
  const tmp = join(tmpdir(), `bridge-outside-twin-answers-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await new Promise((r) => setTimeout(r, 500));
  console.log = consoleLog;
  // the text of an Error holds its stack, which names this machine's paths:
  // only its name and message are printed
  const plain = (l) => {
    if (!l.startsWith('{"name"')) return l;
    const e = JSON.parse(l);
    return `{"name":${JSON.stringify(e.name)},"message":${JSON.stringify(e.message)}}`;
  };
  const blocks = [];
  for (const l of lines) {
    if (l.startsWith('@')) blocks.push([l]);
    else blocks[blocks.length - 1].push(plain(l));
  }
  blocks.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
  for (const b of blocks) if (keep.test(b[0])) for (const l of b) console.log(l);
}

const everything = /^@/;
await play('the documented answers', src, everything);
await play('the database cannot be opened', src, /^@idb/, { indexedDB: brokenIndexedDB('no-database') });
await play('the transaction aborts and the read fails', src, /^@idb/, { indexedDB: brokenIndexedDB('aborts') });
await play('the database throws', src, /^@idb/, { indexedDB: brokenIndexedDB('throws') });
await play('no DecompressionStream', src, /^@decompress/, { DecompressionStream: null });
await play('the browser refuses the format', src, /^@decompress/, {
  DecompressionStream: class { constructor(format) { throw new TypeError(`no ${format}`); } },
});
await play('the bytes cannot be read', src, /^@decompress/, {
  Response: class { arrayBuffer() { return Promise.resolve({ get length() { throw new Error('no length'); } }); } },
});
const FILE_DONE = 'function outsideFileDone(id, code) {';
const DECOMPRESS_DONE = 'function outsideDecompressDone(id, code) {';
const forced = (code) => rewrite(FILE_DONE, `${FILE_DONE} code = ${code};`)
  .replace(DECOMPRESS_DONE, `${DECOMPRESS_DONE} code = ${code};`);
if (!src.includes(DECOMPRESS_DONE)) throw new Error('bridge.js: the decompression callback not found');
await play('a code JS never gives', forced(9), everything);
await play('a handle JS did not hand out', forced(4242), everything);
console.log('done');
