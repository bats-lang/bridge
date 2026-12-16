// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_outside_keys, in jsdom against fake-indexeddb, each case
// with a factory of its own (bridge#341). The app lists the keys of bats-outside
// twice, one call after the other, and logs each answer as its constructor with
// the keys, the reason or the text it holds. The cases: no database (the first
// listing makes it, the second finds it empty), keys as file_idb_put_outside
// writes them, an empty store, keys that have no u16 length (a number, an
// array, a string over 65535 bytes), an open that throws, a database of a
// newer version, a database with no store files, a read that throws, a
// transaction that aborts, a request that fails with no error, and, by
// rewriting where the generated JS writes its code, a code JS never gives, a
// kind that carries a handle it never gives, and a handle it did not hand out.
// After each case, what the factory holds: the listing makes the database as
// openOutsideDB does (version 1, one store files) and changes nothing else.
import { IDBFactory, IDBObjectStore } from 'fake-indexeddb';
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_outside_keys: ${Buffer.byteLength(src) <= 176081}`);

// The bridge.js with the first `from` after `anchor` replaced by `to`
const rewrite = (anchor, from, to) => {
  const start = src.indexOf(anchor);
  const at = start < 0 ? -1 : src.indexOf(from, start);
  if (at < 0) throw new Error(`bridge.js: ${from} not found after ${anchor}`);
  return src.slice(0, at) + to + src.slice(at + from.length);
};
const LIST = 'function batsJsFileIdbListKeysOutside(';

// A database made before the app runs: its version, its stores and what each holds
function made(factory, version, stores) {
  return new Promise((resolve, reject) => {
    const req = factory.open('bats-outside', version);
    req.onupgradeneeded = () => { for (const name of Object.keys(stores)) req.result.createObjectStore(name); };
    req.onsuccess = () => {
      const db = req.result;
      const names = Object.keys(stores);
      if (!names.length) { db.close(); resolve(); return; }
      const tx = db.transaction(names, 'readwrite');
      for (const name of names) for (const [key, value] of stores[name]) tx.objectStore(name).put(value, key);
      tx.oncomplete = () => { db.close(); resolve(); };
      tx.onabort = () => reject(tx.error);
    };
    req.onerror = () => reject(req.error);
  });
}

const bytes = (s) => new TextEncoder().encode(s);
const getAllKeys = IDBObjectStore.prototype.getAllKeys;

let n = 0;
async function play(title, { text = src, before = async () => {}, factory = new IDBFactory(), stand = null, patch = null } = {}) {
  console.log(`== ${title}`);
  await before(factory);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  globalThis.indexedDB = stand || factory;
  if (patch) IDBObjectStore.prototype.getAllKeys = patch;
  const lines = [];
  const consoleLog = console.log;
  console.log = (...parts) => lines.push(parts.join(' ').replace(/^\[bats:\w+\] /, ''));
  const tmp = join(tmpdir(), `bridge-outside-keys-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await new Promise((r) => setTimeout(r, 500));
  console.log = consoleLog;
  IDBObjectStore.prototype.getAllKeys = getAllKeys;
  for (const l of lines) console.log(l.replace(/[\x00-\x1f]/g, (c) => `<${c.charCodeAt(0)}>`));
  const all = await factory.databases();
  const there = all.find((d) => d.name === 'bats-outside');
  if (!there) { console.log('bats-outside: none'); return; }
  const db = await new Promise((resolve, reject) => {
    const req = factory.open('bats-outside');
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
  console.log(`bats-outside: version ${db.version}, stores ${[...db.objectStoreNames].join(',')}`);
  db.close();
}

await play('no database: the first listing makes it, the second finds it empty');
await play('keys as file_idb_put_outside writes them, in IndexedDB order', {
  before: (f) => made(f, 1, { files: [['book/1', bytes('one')], ['a', bytes('two')], ['é', bytes('three')], ['', bytes('four')]] }),
});
await play('an empty store', { before: (f) => made(f, 1, { files: [] }) });
await play('a key that is a number', { before: (f) => made(f, 1, { files: [['a', bytes('x')], [7, bytes('y')]] }) });
await play('a key that is an array', { before: (f) => made(f, 1, { files: [[[1, 'x'], bytes('y')]] }) });
await play('a key over 65535 bytes', { before: (f) => made(f, 1, { files: [['k'.repeat(65536), bytes('y')]] }) });
await play('the open throws', {
  stand: { open: () => { throw new DOMException('blocked', 'SecurityError'); } },
});
await play('the database is of a newer version', { before: (f) => made(f, 2, { files: [['a', bytes('x')]] }) });
await play('the database has no store files', { before: (f) => made(f, 1, { other: [['a', bytes('x')]] }) });
await play('the read throws', {
  before: (f) => made(f, 1, { files: [['a', bytes('x')]] }),
  patch: function () { throw new DOMException('broken', 'UnknownError'); },
});
await play('the transaction aborts during the read', {
  before: (f) => made(f, 1, { files: [['a', bytes('x')]] }),
  patch: function () { const req = getAllKeys.call(this); this.transaction.abort(); return req; },
});
await play('the read fails with no error', {
  before: (f) => made(f, 1, { files: [['a', bytes('x')]] }),
  patch: function () { const req = {}; setTimeout(() => req.onerror(), 0); return req; },
});
await play('a code JS never gives', {
  text: rewrite(LIST, 'answer(made ? -3 : 0)', 'answer(-5)'),
  before: (f) => made(f, 1, { files: [] }),
});
await play('the kind of no database with a handle JS never gives with it', {
  text: rewrite(LIST, 'answer(made ? -3 : 0)', 'answer(() => -(3 + 8 * pendBlob(new Uint8Array([1]))))'),
  before: (f) => made(f, 1, { files: [] }),
});
await play('a handle JS did not hand out', {
  text: rewrite(LIST, 'answer(() => kvPack(found, null))', 'answer(4242)'),
  before: (f) => made(f, 1, { files: [['a', bytes('x')]] }),
});
console.log('done');
