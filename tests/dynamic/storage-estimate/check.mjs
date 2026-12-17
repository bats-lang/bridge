// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_storage_estimate, in jsdom, with navigator.storage as
// each case plays it (bridge#343). The app says whether estimate is there,
// asks for the estimate when it is, and logs the answer as its constructor
// with the digits and every value it holds (its typeof, the form of its text
// and the text), then done; each case ends when the app logs done. The cases:
// an estimate past 2^31 bytes, one of nothing used, an answer given with no
// promise and one given as a thenable, answers with no number usage or quota
// (a string, none, a fraction, a negative, one past what JSON writes as
// digits, not a number, an object whose toJSON or toString gives digits, a
// BigInt, a symbol, a function, a thenable, a Proxy whose traps throw, a
// revoked Proxy, a text over 1 MiB), an answer that is a cycle with an odd
// usage, an answer of nothing and one of null (reading their usage throws), a
// Proxy answer whose reads throw, a usage and a quota whose getter throws, a
// rejection with an error and with nothing, a Proxy answer whose then throws
// (the promise rejects), a call that throws, no estimate, no storage, and, by
// rewriting the generated JS: a text that cannot be kept (its typeof kept),
// one whose typeof cannot be kept either, and codes JS never gives (a step 9,
// a form 7, a typeof 0, a text where its form says none, a fact in a slot the
// step does not use, a negative code), the texts JS kept with each kept too.
// A TypeError's message and stack are the engine's, so they are named instead.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_storage_estimate: ${Buffer.byteLength(src) <= 178674}`);

// The bridge.js (or base) with the first `from` after `anchor` replaced by `to`
const rewrite = (anchor, from, to, base = src) => {
  const start = base.indexOf(anchor);
  const at = start < 0 ? -1 : base.indexOf(from, start);
  if (at < 0) throw new Error(`bridge.js: ${from} not found after ${anchor}`);
  return base.slice(0, at) + to + base.slice(at + from.length);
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
await play('a usage that is an object whose toJSON gives digits',
  estimating(() => Promise.resolve({ usage: { toJSON: () => 12 }, quota: 34 })));
await play('a usage that is an object whose toString gives digits (its JSON throws)',
  estimating(() => Promise.resolve({ usage: { toJSON() { throw clean(new Error('no JSON')); }, toString: () => '12' }, quota: 34 })));
await play('a usage that is a BigInt',
  estimating(() => Promise.resolve({ usage: 12n, quota: 34 })));
await play('a usage that is a symbol',
  estimating(() => Promise.resolve({ usage: Symbol('twelve'), quota: 34 })));
await play('a quota that is a function',
  estimating(() => Promise.resolve({ usage: 12, quota: function quota() { return 34; } })));
await play('a usage that is a thenable',
  estimating(() => Promise.resolve({ usage: { then: (r) => r(12) }, quota: 34 })));
const trapping = { get() { throw clean(new Error('trap')); }, ownKeys() { throw clean(new Error('trap')); } };
await play('a usage that is a Proxy whose traps throw',
  estimating(() => Promise.resolve({ usage: new Proxy({}, trapping), quota: 34 })));
const revoked = Proxy.revocable({}, {});
revoked.revoke();
await play('a quota that is a revoked Proxy',
  estimating(() => Promise.resolve({ usage: 12, quota: revoked.proxy })));
await play('a usage whose text is over 1 MiB',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1572864), quota: 34 })));
await play('an answer that is a cycle, with a usage that is a string',
  estimating(() => { const answer = { usage: '12', quota: 34 }; answer.self = answer; return Promise.resolve(answer); }));
await play('an answer given as a thenable',
  estimating(() => ({ then: (r) => r({ usage: 7, quota: 8 }) })));
await play('an answer that is a Proxy whose reads throw',
  estimating(() => Promise.resolve(new Proxy({}, { get: (t, k) => { if (k === 'then') return undefined; throw clean(new Error('read ' + String(k))); } }))));
await play('an answer that is a Proxy whose then throws',
  estimating(() => Promise.resolve(new Proxy({}, { get: (t, k) => { throw clean(new Error('read ' + String(k))); } }))));
await play('a text that cannot be kept, its typeof kept',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateKeep(', 'pendBlob(utf8.encode(text))', 'pendBlob(utf8.encode(Symbol()))') });
await play('a text that cannot be kept, nor its typeof',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateKeep(', 'pendBlob(utf8.encode(typeof v))', 'pendBlob(utf8.encode(Symbol()))',
    rewrite('function estimateKeep(', 'pendBlob(utf8.encode(text))', 'pendBlob(utf8.encode(Symbol()))')) });
await play('a code JS never gives: a step 9',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 9 +') });
await play('a code JS never gives: a form 7 for the answer',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 601 +') });
await play('a code JS never gives: a typeof 0 for the usage',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 4000 +') });
await play('a code JS never gives: a text where the form of the quota says none',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 3000000 +') });
await play('a code JS never gives: a fact in a slot the rejection does not use',
  estimating(() => Promise.reject(undefined)),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 +', 'e => 1002 +') });
await play('a code JS never gives: a negative code',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 + answer + used + 100000 * estimateKeep(id, 2, quota);',
    'return -(1 + answer + used + 100000 * estimateKeep(id, 2, quota));') });
console.log('done');
