// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_storage_estimate, in jsdom, with navigator.storage as
// each case plays it (bridge#343). The app says whether estimate is there,
// asks for the estimate when it is, and logs the answer as its constructor
// with the digits and every text it holds, then done; each case ends when
// the app logs done. The cases: an estimate past 2^31 bytes, one of nothing
// used, an answer given with no promise, answers with no number usage or
// quota (a string, none, a fraction, a negative, one past what JSON writes
// as digits, not a number), an answer of nothing and one of null (reading
// their usage throws), a usage and a quota whose getter throws, a rejection
// with an error and with nothing, a call that throws, no estimate, no
// storage, and, by rewriting where the generated JS writes its code, a code
// JS never gives (the texts JS kept with it kept too). A TypeError's message
// and stack are the engine's, so they are named instead.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_storage_estimate: ${Buffer.byteLength(src) <= 178174}`);

// The bridge.js with the first `from` after `anchor` replaced by `to`
const rewrite = (anchor, from, to) => {
  const start = src.indexOf(anchor);
  const at = start < 0 ? -1 : src.indexOf(from, start);
  if (at < 0) throw new Error(`bridge.js: ${from} not found after ${anchor}`);
  return src.slice(0, at) + to + src.slice(at + from.length);
};

// An error without its stack, which names this machine's paths
const clean = (e) => { delete e.stack; return e; };
// The message and stack of a TypeError the engine made, named instead of
// quoted: the wording is the engine's, the stack names this machine's paths
const engineWords = (line) => line.startsWith('{"name":"TypeError"')
  ? line.replace(/"message":"(?:[^"\\]|\\.)*"/, '"message":"(the engine\'s own words)"')
    .replace(/"stack":"(?:[^"\\]|\\.)*"/, '"stack":"(the engine\'s stack)"') : line;

let n = 0;
async function play(title, storage, { text = src } = {}) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  Object.defineProperty(global, 'navigator', { value: storage === null ? {} : { storage }, configurable: true });
  const lines = [];
  const consoleLog = console.log;
  let ended;
  const done = new Promise((resolve) => { ended = resolve; });
  console.log = (...parts) => {
    const line = parts.join(' ').replace(/^\[bats:\w+\] /, '');
    if (line === 'done') ended(); else lines.push(line);
  };
  const tmp = join(tmpdir(), `bridge-storage-estimate-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await done;
  console.log = consoleLog;
  for (const l of lines) console.log(engineWords(l));
}

const estimating = (answer) => ({ estimate: () => { console.log('storage.estimate()'); return answer(); } });

await play('an estimate past 2^31 bytes',
  estimating(() => Promise.resolve({ usage: 123456789012, quota: 9007199254740991 })));
await play('nothing used, with the details Chromium adds',
  estimating(() => Promise.resolve({ usage: 0, quota: 1073741824, usageDetails: { indexedDB: 0 } })));
await play('an answer given with no promise',
  estimating(() => ({ usage: 5, quota: 6 })));
await play('a usage that is a string',
  estimating(() => Promise.resolve({ usage: '12', quota: 34 })));
await play('no usage',
  estimating(() => Promise.resolve({ quota: 34 })));
await play('no quota',
  estimating(() => Promise.resolve({ usage: 12 })));
await play('a usage that is a fraction',
  estimating(() => Promise.resolve({ usage: 1.5, quota: 34 })));
await play('a quota that is negative',
  estimating(() => Promise.resolve({ usage: 12, quota: -1 })));
await play('a quota JSON writes with an exponent',
  estimating(() => Promise.resolve({ usage: 12, quota: 1e21 })));
await play('a quota that is not a number at all',
  estimating(() => Promise.resolve({ usage: 12, quota: NaN })));
await play('an answer of nothing',
  estimating(() => Promise.resolve(undefined)));
await play('an answer of null',
  estimating(() => Promise.resolve(null)));
await play('an answer whose usage throws as it is read',
  estimating(() => Promise.resolve({ get usage() { throw clean(new Error('read usage')); }, quota: 34 })));
await play('an answer whose quota throws as it is read',
  estimating(() => Promise.resolve({ usage: 12, get quota() { throw clean(new Error('read quota')); } })));
await play('the platform rejects with an error',
  estimating(() => Promise.reject(clean(Object.assign(new Error('denied'), { code: 'SecurityError' })))));
await play('the platform rejects with nothing',
  estimating(() => Promise.reject(undefined)));
await play('the call throws as it is made',
  estimating(() => { throw clean(new Error('threw')); }));
await play('the storage has no estimate', {});
await play('there is no storage', null);
await play('a code JS never gives',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1;', 'return 9;') });
console.log('done');
