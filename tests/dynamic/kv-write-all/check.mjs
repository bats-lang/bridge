// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_kv, in jsdom (bridge#332). The app reads the store (one
// key, then every entry), writes a batch of four operations (three puts and a
// delete) with kv_write_all, reads the store again, and logs each answer.
// Files have no transaction across files, so in the app the batch is written
// as one file first (store/journal.batch), applied, and the journal deleted;
// a call replays a journal that is there first. The stand-in Filesystem
// stops after its n-th call, for each n from 0 to the number of calls a whole
// run makes (every later call rejects, as if the app had died there), and a
// fresh page over the same files plays the app again: what its first reads
// show must be the batch entirely applied or entirely absent, never half.
// The same app is played in a browser (fake-indexeddb), where the batch is
// one transaction, and the two print the same entries.
import 'fake-indexeddb/auto';
import { IDBFactory } from 'fake-indexeddb';
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_kv: ${Buffer.byteLength(src) <= 166229}`);

const b64 = (s) => Buffer.from(s).toString('base64');

// A Filesystem that keeps its files in a map, as the plugin answers. It stops
// after `budget` calls: every call after that rejects, and has no effect
function filesystem(log, files, budget) {
  let made = 0;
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
      return files.has(o.path) ? Promise.resolve({ data: files.get(o.path) }) : Promise.reject(new Error('File does not exist'));
    },
    deleteFile: (o) => {
      const e = stops('deleteFile', o);
      if (e) return Promise.reject(e);
      if (!files.has(o.path)) return Promise.reject(new Error('File does not exist'));
      files.delete(o.path);
      return Promise.resolve();
    },
  };
}

let n = 0;
// Plays the app once; its log lines, and the calls it made, when it says done
async function play({ files = new Map(), budget = Infinity, browser = false } = {}) {
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const calls = [];
  globalThis.indexedDB = new IDBFactory();
  globalThis.Capacitor = browser ? undefined : {
    isNativePlatform: () => true,
    Plugins: { Filesystem: filesystem(calls, files, budget) },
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
  const tmp = join(tmpdir(), `bridge-kv-write-all-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, src.slice(0, src.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await done;
  console.log = consoleLog;
  return { lines, calls, files };
}

// The files of an app that has kept three keys: a, c, and a stranger
const seeded = () => new Map([['store/a', b64('old-a')], ['store/c', b64('old-c')]]);
const between = (lines, from, to) => lines.slice(lines.indexOf(from) + 1, lines.indexOf(to)).join(' | ');
const print = (title, run) => { console.log(`== ${title}`); for (const l of run.lines) console.log(l); console.log(`calls: ${run.calls.join('; ') || 'none'}`); };

const browser = await play({ browser: true });
print('a browser: IndexedDB', browser);
const whole = await play({ files: seeded() });
print('the app: a whole run', whole);
const empty = await play({});
console.log(`== the app over no files keeps what a browser keeps: ${between(empty.lines, 'state after', 'not a batch') === between(browser.lines, 'state after', 'not a batch')}`);

const absent = between(whole.lines, 'state before', 'write all');
const applied = between(whole.lines, 'state after', 'not a batch');
if (absent === applied) throw new Error('the batch changes nothing');
console.log(`== the app stopped after each of its ${whole.calls.length} calls, then played again over the same files`);
const outcomes = [];
for (let stop = 0; stop <= whole.calls.length; stop++) {
  const files = seeded();
  await play({ files, budget: stop });
  const again = await play({ files });
  const seen = between(again.lines, 'state before', 'write all');
  outcomes.push(`stop ${stop}: ${seen === absent ? 'absent' : seen === applied ? 'applied' : 'HALF ' + seen}`);
}
for (const o of outcomes) console.log(o);

// A journal that is no batch stays, and the batch is refused, not applied
const bad = seeded(); bad.set('store/journal.batch', b64('xyz'));
print('the app: a journal that is no batch', await play({ files: bad }));
// A journal left by a call that died after its rename is replayed by a read
const left = seeded();
await play({ files: left, budget: 14 });
console.log(`== the journal is there after the app stopped at 14: ${left.has('store/journal.batch')}; its put of a is ${left.get('store/a') === b64('new-a') ? 'applied' : 'not yet'}`);
console.log('done');
