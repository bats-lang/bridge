// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_kv, in jsdom (bridge#330). The app makes one fixed
// sequence of kv calls (list, get, put twice, get, a replacing put, get, list
// all, list a prefix, delete twice, get, list) and logs each answer. The same
// sequence is played in a browser (fake-indexeddb) and in the app (a stand-in
// Filesystem), and the two print the same answers: that is what kv is for.
// Then the app's failures (no plugin, a write, a rename, a read and a listing
// the plugin rejects) and a browser whose IndexedDB cannot be opened, each an
// outcome of its own, and the codes JS never gives, by rewriting the JS.
import 'fake-indexeddb/auto';
import { IDBFactory } from 'fake-indexeddb';
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_kv: ${Buffer.byteLength(src) <= 162529}`);

// The bridge.js with the first `from` after `anchor` replaced by `to`
const rewrite = (anchor, from, to) => {
  const start = src.indexOf(anchor);
  const at = start < 0 ? -1 : src.indexOf(from, start);
  if (at < 0) throw new Error(`bridge.js: ${from} not found after ${anchor}`);
  return src.slice(0, at) + to + src.slice(at + from.length);
};
const clean = (e) => { delete e.stack; return e; };

// A Filesystem that keeps its files in a map, as the plugin answers
function filesystem(log, { writeFile, rename, readdir, readFile, deleteFile } = {}) {
  const files = new Map();
  const dirs = new Set();
  const note = (call, o) => log.push(`${call} ${o.path !== undefined ? JSON.stringify(o.path) : o.from + ' -> ' + o.to}`);
  const fs = {
    writeFile: (o) => {
      note('writeFile', o);
      if (writeFile) return writeFile(o);
      files.set(o.path, o.data); dirs.add(o.path.split('/')[0]);
      return Promise.resolve({ uri: 'file:///' + o.path });
    },
    rename: (o) => {
      note('rename', o);
      if (rename) return rename(o);
      if (!files.has(o.from)) return Promise.reject(new Error('Source does not exist'));
      files.set(o.to, files.get(o.from)); files.delete(o.from);
      return Promise.resolve();
    },
    readdir: (o) => {
      note('readdir', o);
      if (readdir) return readdir(o);
      if (o.path === '') return Promise.resolve({ files: [...dirs].map((name) => ({ name, type: 'directory' })) });
      if (!dirs.has(o.path)) return Promise.reject(new Error('Directory does not exist'));
      return Promise.resolve({ files: [...files.keys()].filter((k) => k.startsWith(o.path + '/')).map((k) => ({ name: k.slice(o.path.length + 1), type: 'file' })) });
    },
    readFile: (o) => {
      note('readFile', o);
      if (readFile) return readFile(o, files);
      return files.has(o.path) ? Promise.resolve({ data: files.get(o.path) }) : Promise.reject(new Error('File does not exist'));
    },
    deleteFile: (o) => {
      note('deleteFile', o);
      if (deleteFile) return deleteFile(o);
      files.delete(o.path);
      return Promise.resolve();
    },
  };
  return fs;
}

let n = 0;
async function play(title, { text = src, plugin = true, browser = false, indexedDB = new IDBFactory(), ...fsOptions } = {}) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const calls = [];
  globalThis.indexedDB = indexedDB;
  globalThis.Capacitor = browser ? undefined : {
    isNativePlatform: () => true,
    Plugins: plugin ? { Filesystem: filesystem(calls, fsOptions) } : {},
  };
  const lines = [];
  const consoleLog = console.log;
  console.log = (...parts) => lines.push(parts.join(' ').replace(/^\[bats:\w+\] /, ''));
  const tmp = join(tmpdir(), `bridge-kv-${process.pid}-${n++}.mjs`);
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
  for (const l of lines) console.log(plain(l).replace(/[\x00-\x1f]/g, (c) => `<${c.charCodeAt(0)}>`));
  console.log(`calls: ${calls.join('; ') || 'none'}`);
}

await play('a browser: IndexedDB', { browser: true });
await play('the app: files, the same answers');
await play('the app has no Filesystem plugin', { plugin: false });
await play('the app: the plugin rejects the write', { writeFile: () => Promise.reject(clean(new Error('disk full'))) });
await play('the app: the plugin rejects the rename', { rename: () => Promise.reject(clean(new Error('exists'))) });
await play('the app: the listing rejects', { readdir: () => Promise.reject(clean(new Error('denied'))) });
await play('the app: the read rejects', { readFile: () => Promise.reject(clean(new Error('unreadable'))) });
await play('the app: a file that holds nothing', { readFile: () => Promise.resolve({ data: '' }) });
await play('the app: the delete rejects', { deleteFile: () => Promise.reject(clean(new Error('busy'))) });
await play('a browser whose IndexedDB cannot be opened', { browser: true, indexedDB: { open() { throw clean(new Error('no database')); } } });
await play('the app: a prefix read rejects', { readFile: () => Promise.reject(clean(new Error('unreadable'))) });
await play('a code JS never gives for the keys', { text: rewrite('function kvKeysNow(', 'found.length ? kvPack(found, null) : 0', '9') });
await play('a code JS never gives for the prefix', { text: rewrite('function kvPrefixNow(', '!found.length ? 0 :', '9 ||') });
console.log('done');
