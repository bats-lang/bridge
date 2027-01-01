// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_kv_update, in jsdom (bridge#333). The app reads the store,
// begins two updates of one key in the same tick, an update that keeps what it
// read, an update whose closure answers a batch of four operations, reads the
// store again, and updates a key whose file holds nothing (and, in a run of its own, a key whose file the plugin cannot read); each
// closure logs what it was given and each answer is logged. The second of two
// updates begun together must be given what the first wrote. The stand-in
// Filesystem stops after its n-th call, for each n from 0 to the number of
// calls a whole run makes (every later call rejects, as if the app had died
// there), and a fresh page over the same files plays the app again: what its
// first reads show must have the batch entirely applied or entirely absent,
// never half. The same app is played in a browser (fake-indexeddb), where the
// update is one transaction, and the two print the same lines.
import 'fake-indexeddb/auto';
import { IDBFactory } from 'fake-indexeddb';
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_kv_update: ${Buffer.byteLength(src) <= 169629}`);

const b64 = (s) => Buffer.from(s).toString('base64');

// A Filesystem that keeps its files in a map, as the plugin answers. It stops
// after `budget` calls: every call after that rejects, and has no effect
// (journalGone: once a key's file k is written, a journal another page left is there,
// which that page deletes as this one asks to read it: between its listing and its read;
// rejectJournal: the journal is there and its read is rejected; goneAtDelete: another
// page deletes each file as this one asks to delete it)
function filesystem(log, files, budget, { rejectRead, journalGone, rejectJournal, goneAtDelete }) {
  let made = 0, gone = false;
  const note = (call, o) => log.push(`${call} ${o.path !== undefined ? JSON.stringify(o.path) : o.from + ' -> ' + o.to}`);
  const stops = (call, o) => {
    note(call, o);
    return ++made > budget ? new Error('the app stopped here') : null;
  };
  const dirs = () => new Set([...files.keys()].map((k) => k.split('/')[0]));
  return {
    writeFile: (o) => {
      const e = stops('writeFile', o);
      if (e) return Promise.reject(e);
      files.set(o.path, o.data);
      return Promise.resolve({ uri: 'file:///' + o.path });
    },
    rename: (o) => {
      const e = stops('rename', o);
      if (e) return Promise.reject(e);
      if (!files.has(o.from)) return Promise.reject(new Error('Source does not exist'));
      files.set(o.to, files.get(o.from)); files.delete(o.from);
      if (journalGone && o.to === 'store/k') { journalGone = false; files.set('store/journal.batch', b64('\x02\x01\x00x')); gone = true; }
      return Promise.resolve();
    },
    readdir: (o) => {
      const e = stops('readdir', o);
      if (e) return Promise.reject(e);
      if (o.path === '') return Promise.resolve({ files: [...dirs()].map((name) => ({ name, type: 'directory' })) });
      if (!dirs().has(o.path)) return Promise.reject(new Error('Directory does not exist'));
      return Promise.resolve({ files: [...files.keys()].filter((k) => k.startsWith(o.path + '/')).map((k) => ({ name: k.slice(o.path.length + 1), type: 'file' })) });
    },
    readFile: (o) => {
      const e = stops('readFile', o);
      if (e) return Promise.reject(e);
      if (gone && o.path === 'store/journal.batch') { gone = false; files.delete(o.path); }
      if (rejectRead && o.path === 'store/r') return Promise.reject({ name: 'Error', message: 'the file cannot be read' });
      if (rejectJournal && o.path === 'store/journal.batch') return Promise.reject({ name: 'Error', message: 'the journal cannot be read' });
      return files.has(o.path) ? Promise.resolve({ data: files.get(o.path) }) : Promise.reject(new Error('File does not exist'));
    },
    deleteFile: (o) => {
      const e = stops('deleteFile', o);
      if (e) return Promise.reject(e);
      if (goneAtDelete) files.delete(o.path);
      if (!files.has(o.path)) return Promise.reject(new Error('File does not exist'));
      files.delete(o.path);
      return Promise.resolve();
    },
  };
}

let n = 0;
// Plays the app once; its log lines, and the calls it made, when it says done
async function play({ files = new Map(), budget = Infinity, browser = false, ...faults } = {}) {
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const calls = [];
  globalThis.indexedDB = new IDBFactory();
  globalThis.Capacitor = browser ? undefined : {
    isNativePlatform: () => true,
    Plugins: { Filesystem: filesystem(calls, files, budget, faults) },
  };
  const lines = [];
  const consoleLog = console.log;
  let finished;
  const done = new Promise((resolve) => { finished = resolve; });
  console.log = (...parts) => {
    const line = parts.join(' ').replace(/^\[bats:\w+\] /, '');
    lines.push(line.replace(/[\x00-\x1f]/g, (c) => `<${c.charCodeAt(0)}>`));
    if (line === 'done') finished();
  };
  const tmp = join(tmpdir(), `bridge-kv-update-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, src.slice(0, src.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await done;
  console.log = consoleLog;
  return { lines, calls, files };
}

// The files of an app that has kept a, c, and r, a file that holds nothing
const seeded = () => new Map([['store/a', b64('old-a')], ['store/c', b64('old-c')], ['store/r', b64('')]]);
const between = (lines, from, to) => lines.slice(lines.indexOf(from) + 1, lines.indexOf(to)).join(' | ');
const print = (title, run) => { console.log(`== ${title}`); for (const l of run.lines) console.log(l); console.log(`calls: ${run.calls.join('; ') || 'none'}`); };

const browser = await play({ browser: true });
print('a browser: IndexedDB', browser);
const whole = await play({ files: seeded() });
print('the app: a whole run', whole);
print('the app: a file the plugin cannot read', await play({ files: seeded(), rejectRead: true }));
// A journal that is there and cannot be replayed: each closure is run all the same, told the key could not be read, and
// each update says why it was not made (bats-lang/quire#1667)
const unreplayed = seeded(); unreplayed.set('store/journal.batch', b64('xyz'));
print('the app: a journal that is no batch', await play({ files: unreplayed }));
// A journal another page replayed and deleted between this page's listing and its read is replayed: the write goes on
print('the app: a journal gone at its read', await play({ files: seeded(), journalGone: true }));
// A journal that is still there and whose read the plugin rejects stops each write, and the update's answer keeps the plugin's text
const unread = seeded(); unread.set('store/journal.batch', b64('\x02\x01\x00x'));
print('the app: a journal whose read is rejected', await play({ files: unread, rejectJournal: true }));
// A file another page deleted between this page's listing and its delete (the batch's key c, then the journal) is deleted
print('the app: a file gone at its delete', await play({ files: seeded(), goneAtDelete: true }));
const empty = await play({});
const shared = (run) => between(run.lines, 'update 1', 'state after');
console.log(`== the app over no files gives a browser's answers for the updates: ${shared(empty) === shared(browser)}`);
console.log(`== the second update was given what the first wrote: ${whole.lines.join('|').includes('second closure given|found|one')}`);

// The sweep: classified by the batch's own keys (new-b and new-d are made only by it, old-c is deleted by it)
const classify = (lines) => {
  const seen = between(lines, 'state before', 'update 1');
  const b = seen.includes('new-b'), d = seen.includes('new-d'), a = seen.includes('new-a'), c = seen.includes('old-c');
  return !b && !d && !a && c ? 'absent' : b && d && a && !c ? 'applied' : 'HALF ' + seen;
};
console.log(`== the app stopped after each of its ${whole.calls.length} calls, then played again over the same files`);
const outcomes = [];
for (let stop = 0; stop <= whole.calls.length; stop++) {
  const files = seeded();
  await play({ files, budget: stop });
  const again = await play({ files });
  outcomes.push(`stop ${stop}: ${classify(again.lines)}`);
}
for (const o of outcomes) console.log(o);
console.log('done');
