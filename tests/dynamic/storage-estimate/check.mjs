// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_storage_estimate, in jsdom, with navigator as each case
// plays it (bridge#343). The app asks whether estimate is there and, when it
// is, asks for the estimate; it logs the answer as its constructor with the
// digits and every value it holds (its typeof, the form of its text and the
// text; a text over 4096 bytes as its length and first 64 bytes), then done,
// and each case ends when the app logs done. Every call is counted where it
// settles (the generated JS's bats_on_permission_result), and each must settle
// exactly once. The named cases play each outcome and bridge's fixed list of
// nasty values: numbers JSON writes as digits and ones it does not, values
// JSON has no form for, toJSON and toString that give digits, throwing
// getters and Proxy traps, a revoked Proxy, a cycle, thenables, lone
// surrogates, texts at the 1 MiB cap and just over it, a lookup of
// navigator.storage or of estimate that throws, a call that throws or gives
// no promise, and, by rewriting the generated JS, texts that cannot be kept
// and codes JS never gives. Then a fuzz from a fixed seed plays random
// answers and checks each outcome against what the platform's answer
// predicts. A TypeError's message and stack are the engine's, so they are
// named instead.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

// Every settle goes through estimateSettled, which counts it
const src = readFileSync('dist/bridge.js', 'utf-8')
  .replaceAll('instance.exports.bats_on_permission_result(', 'globalThis.estimateSettled(instance, ');
let settled = 0;
globalThis.estimateSettled = (instance, id, v) => { settled++; return instance.exports.bats_on_permission_result(id, v); };
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_storage_estimate: ${Buffer.byteLength(src) <= 179274}`);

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
let plays = 0;
let once = 0;
// The app's lines for one load with navigator as given; a call it asked
// must have settled exactly once, after one more turn of the event loop
async function run(nav, text) {
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  Object.defineProperty(global, 'navigator', { value: nav, configurable: true });
  settled = 0;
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
  await new Promise((resolve) => setImmediate(resolve));
  console.log = consoleLog;
  plays++;
  const asked = lines.includes('available') ? 1 : 0;
  if (settled === asked) once++;
  else console.log(`settled ${settled} times, asked ${asked}`);
  return lines.map(engineWords);
}

async function play(title, nav, { text = src } = {}) {
  console.log(`== ${title}`);
  for (const l of await run(nav, text)) console.log(l);
}

const estimating = (answer) => ({ storage: { estimate: () => { console.log('storage.estimate()'); return answer(); } } });

await play('an estimate past 2^31 bytes',
  estimating(() => Promise.resolve({ usage: 123456789012, quota: 9007199254740991 })));
await play('nothing used, with the details Chromium adds',
  estimating(() => Promise.resolve({ usage: 0, quota: 1073741824, usageDetails: { indexedDB: 0 } })));
await play('the call gives an answer with no promise',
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
await play('the storage has no estimate', { storage: {} });
await play('there is no storage', {});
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
await play('a usage whose text is over 1 MiB (1572866 bytes)',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1572864), quota: 34 })));
await play('a usage whose text is 1 MiB, the cap',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1048574), quota: 34 })));
await play('a usage whose text is one byte over the cap',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1048575), quota: 34 })));
await play('a usage that is true',
  estimating(() => Promise.resolve({ usage: true, quota: 34 })));
await play('a usage that is a lone surrogate (JSON escapes it)',
  estimating(() => Promise.resolve({ usage: '\uD800', quota: 34 })));
await play('a usage whose toString gives a lone surrogate (its JSON throws; written as U+FFFD)',
  estimating(() => Promise.resolve({ usage: { toJSON() { throw clean(new Error('no JSON')); }, toString: () => '1\uDC002' }, quota: 34 })));
await play('a navigator.storage that throws as it is looked up',
  { get storage() { throw clean(new Error('no storage')); } });
await play('an estimate that throws as it is looked up',
  { storage: { get estimate() { throw clean(new Error('no estimate')); } } });
let looked = 0;
await play('an estimate that is there, then throws as the call looks it up',
  { storage: { get estimate() { if (looked++ > 0) throw clean(new Error('gone')); return () => Promise.resolve({ usage: 1, quota: 2 }); } } });
await play('an estimate that is no function',
  { storage: { estimate: 5 } });
await play('a presence code JS never gives',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function batsJsStorageEstimateAvailable(', '? 1 : 2', '? 9 : 2') });
await play('an answer that is a cycle, with a usage that is a string',
  estimating(() => { const answer = { usage: '12', quota: 34 }; answer.self = answer; return Promise.resolve(answer); }));
await play('the call gives a thenable, not a promise',
  estimating(() => ({ then: (r) => r({ usage: 7, quota: 8 }) })));
await play('a promise of a thenable, which it takes on',
  estimating(() => Promise.resolve({ then: (r) => r({ usage: 7, quota: 8 }) })));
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
await play('a code JS never gives: a quota of form 4 (undefined) with the typeof of a number',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 3000000 +') });
await play('a code JS never gives: a text where the form of the quota says none (form 6, typeof number, text 2)',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 5000000 +') });
await play('a code JS never gives: no text where the form of the usage says one (form 1, typeof number)',
  estimating(() => Promise.resolve({ quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 27000 +') });
await play('a code JS never gives: a usage whose text is over the cap, with a quota of form 7',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1048577), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 6000000 +') });
await play('a code JS never gives: an answer whose text is over the cap, with a usage of form 7',
  estimating(() => Promise.resolve({ toJSON: () => 'x'.repeat(1048577), usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 70000 +') });
await play('a code JS never gives: a usage read that threw (step 6), an answer whose text is over the cap, with a usage fact of form 7',
  estimating(() => Promise.resolve({ toJSON: () => 'x'.repeat(1048577), get usage() { throw clean(new Error('no usage')); } })),
  { text: rewrite('function estimateAnswered(', 'return 6 +', 'return 6 + 70000 +') });
await play('a code JS never gives: a usage of typeof number written as String (form 2)',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 10000 +') });
await play('each text is handed over once: a second read of a slot finds none',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function batsJsStorageEstimateText(', 'function batsJsStorageEstimateText(id, slot) {',
    'function batsJsStorageEstimateText(id, slot) { estimateTextOnce(id, slot); return estimateTextOnce(id, slot); }\n  function estimateTextOnce(id, slot) {') });
await play('the call gives a promise whose then throws, which is a rejection',
  estimating(() => { const p = Promise.resolve({ usage: 1, quota: 2 }); p.then = () => { throw clean(new Error('then threw')); }; return p; }));
await play('the call gives a Proxy whose prototype cannot be read, which is no promise',
  estimating(() => new Proxy({}, { getPrototypeOf: () => { throw clean(new Error('no prototype')); } })));
// A value whose JSON throws, so googleSay writes it as String: its text is s
const stringy = (s) => ({ toJSON() { throw clean(new Error('no JSON')); }, toString: () => s });
await play('a code JS never gives: a usage and a quota both of form 7',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 7070000 +') });
await play('a code JS never gives: a usage read that threw (step 6), with the answer and the usage both of form 7',
  estimating(() => Promise.resolve({ get usage() { throw clean(new Error('no usage')); }, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 6 +', 'return 6 + 70700 +') });
await play('a usage of typeof number whose JSON text is a slash (written by String, its digits rewritten)',
  estimating(() => Promise.resolve({ usage: stringy('1/2'), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 8000 +') });
await play('a usage of typeof number whose JSON text is a colon (written by String, its digits rewritten)',
  estimating(() => Promise.resolve({ usage: stringy('1:2'), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 8000 +') });
await play('a usage of typeof number whose JSON text is 33 digits (written by String, its digits rewritten)',
  estimating(() => Promise.resolve({ usage: stringy('111111111111111111111111111111111'), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 8000 +') });
await play('a usage of typeof number whose JSON text is 32 digits (written by String, its digits rewritten)',
  estimating(() => Promise.resolve({ usage: stringy('11111111111111111111111111111111'), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 8000 +') });
await play('a usage whose JSON text is digits, with the typeof bigint',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 1000 +') });
await play('a usage whose JSON text is digits, with the typeof string',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 2000 +') });
await play('a usage whose JSON text is digits, with the typeof boolean',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 - 1000 +') });
await play('a usage whose JSON text is digits, with the typeof symbol',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 3000 +') });
await play('a usage whose JSON text is digits, with the typeof function',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 4000 +') });
await play('a usage whose JSON text is digits, with the typeof of no name here',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 5000 +') });
await play('a usage of typeof number whose text is digits in form 3 (its typeof)',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 20000 +') });
await play('a usage of typeof number whose text is digits in form 5 (its typeof kept)',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 40000 +') });
await play('a code JS never gives: a rejection whose fact has a form past 6, with a usage text kept',
  estimating(() => Promise.reject(clean(new Error('denied')))),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 + 10 * estimateKeep(id, 0, e)', "e => 2 + 700 + 10 * estimateKeep(id, 0, e) + 0 * estimateKeep(id, 1, 'u')") });
await play('a code JS never gives: an undefined quota (form 4) with a text',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 2700000 +') });
await play('a code JS never gives: a fact in a slot the rejection does not use',
  estimating(() => Promise.reject(undefined)),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 +', 'e => 1002 +') });
await play('a code JS never gives: a negative code',
  estimating(() => Promise.resolve({ usage: 1, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 + answer + used + 100000 * estimateKeep(id, 2, quota);',
    'return -(1 + answer + used + 100000 * estimateKeep(id, 2, quota));') });
await play('a code JS never gives: a step 9, with a usage whose text is over the cap',
  estimating(() => Promise.resolve({ usage: 'x'.repeat(1048577), quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 9 +') });
await play('a code JS never gives: an undefined usage (form 4) with the typeof of an object',
  estimating(() => Promise.resolve({ quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 1000 +') });
await play('a code JS never gives: a usage of typeof undefined with a form other than 4 (6, nothing kept)',
  estimating(() => Promise.resolve({ quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 1 +', 'return 1 + 20000 +') });
await play('a code JS never gives: a usage read that threw (step 6) with a fact in the quota slot',
  estimating(() => Promise.resolve({ get usage() { throw clean(new Error('no usage')); }, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 6 +', 'return 1200006 +') });
await play('a code JS never gives: a rejection (step 2) with a digit in the quota slot',
  estimating(() => Promise.reject(clean(new Error('denied')))),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 + 10', 'e => 2 + 1100000 + 10') });
await play('a code JS never gives: a rejection whose fact has a form past 6',
  estimating(() => Promise.reject(clean(new Error('denied')))),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 + 10', 'e => 2 + 700 + 10') });
await play('a code JS never gives: a step 0, from a rejection',
  estimating(() => Promise.reject(clean(new Error('denied')))),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 + 10', 'e => 0 + 10') });
await play('a code JS never gives: a step 8, from a rejection',
  estimating(() => Promise.reject(clean(new Error('denied')))),
  { text: rewrite('function batsJsStorageEstimate(', 'e => 2 + 10', 'e => 8 + 10') });
await play('a code JS never gives: a usage read that threw (step 6) with an answer fact of a form past 6',
  estimating(() => Promise.resolve({ get usage() { throw clean(new Error('no usage')); }, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 6 +', 'return 6 + 700 +') });
await play('a code JS never gives: a usage read that threw (step 6) with a usage fact of a form past 6',
  estimating(() => Promise.resolve({ get usage() { throw clean(new Error('no usage')); }, quota: 2 })),
  { text: rewrite('function estimateAnswered(', 'return 6 +', 'return 6 + 70000 +') });
await play('an estimate that answers only when called on navigator.storage (as a WebIDL method does)',
  (() => {
    const storage = {
      estimate() {
        console.log('storage.estimate(), on the storage: ' + (this === storage));
        return this === storage ? Promise.resolve({ usage: 1, quota: 2 }) : Promise.reject(clean(new TypeError('Illegal invocation')));
      },
    };
    return { storage };
  })());
await play('an estimate that is no function, with a call of its own (not called)',
  { storage: { estimate: { call: () => { console.log('the call of the object'); return Promise.resolve({ usage: 1, quota: 2 }); } } } });
await play('a typeof of no name here (a quota that is a function, its name dropped from the list)',
  estimating(() => Promise.resolve({ usage: 1, quota: () => 2 })),
  { text: rewrite('const estimateTypes = [', "'function']", "'other']") });
await play('a presence code JS never gives: a step 4 with the fact of what threw',
  { get storage() { throw clean(new Error('no storage')); } },
  { text: rewrite('function batsJsStorageEstimateAvailable(', 'return 3 + 10 * estimateKeep(-1, 0, e);',
    'return 4 + 10 * estimateKeep(-1, 0, e);') });
await play('a presence code JS never gives, with the text of what threw kept',
  { get storage() { throw clean(new Error('no storage')); } },
  { text: rewrite('function batsJsStorageEstimateAvailable(', 'return 3 + 10 * estimateKeep(-1, 0, e);',
    'return 3 + 10 * (30 + estimateKeep(-1, 0, e));') });

// The fuzz: answers made from a fixed seed (mulberry32), each outcome
// checked against what the answer predicts: the estimate only for a usage
// and a quota that are whole numbers at least 0 and under 10^21, with their
// digits as JSON writes them
let seed = 343;
const random = () => {
  seed = (seed + 0x6D2B79F5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const pick = (list) => list[Math.floor(random() * list.length)];
const values = [
  () => Math.floor(random() * 2 ** 40), () => Math.floor(random() * 100), () => 0, () => -0,
  () => -Math.floor(random() * 100) - 1, () => random() * 1000, () => NaN, () => Infinity, () => 1e21,
  () => 2 ** 53 + 2, () => String(Math.floor(random() * 100)), () => '\uDBFF', () => random() < 0.5,
  () => null, () => undefined, () => BigInt(Math.floor(random() * 100)), () => Symbol('s'),
  () => function f() {}, () => [Math.floor(random() * 9)], () => ({}), () => ({ toJSON: () => 12 }),
  () => new Proxy({}, { get() { throw clean(new Error('trap')); } }),
  () => { const r = Proxy.revocable({}, {}); r.revoke(); return r.proxy; },
  () => { const o = { n: 1 }; o.self = o; return o; },
];
const bytes = (x) => typeof x === 'number' && Number.isInteger(x) && x >= 0 && x < 1e21;
function fuzzCase() {
  const way = pick(['resolve', 'resolve', 'resolve', 'resolve', 'resolve', 'resolve', 'reject', 'throw', 'give', 'lookup', 'presence']);
  if (way === 'presence') return { nav: { get storage() { throw clean(new Error('fuzz')); } }, want: ['presence: the lookup threw'] };
  if (way === 'lookup') {
    let reads = 0;
    return { nav: { storage: { get estimate() { if (reads++ > 0) throw clean(new Error('fuzz')); return () => Promise.resolve({}); } } }, want: ['estimate: looking estimate up threw'] };
  }
  const v = pick(values)();
  if (way === 'reject') return { nav: { storage: { estimate: () => Promise.reject(v) } }, want: ['estimate: refused'] };
  if (way === 'throw') return { nav: { storage: { estimate: () => { throw v; } } }, want: ['estimate: thrown'] };
  if (way === 'give') return { nav: { storage: { estimate: () => v } }, want: ['estimate: no promise'] };
  const shape = pick(['fields', 'fields', 'fields', 'fields', 'usage throws', 'quota throws', 'no object']);
  if (shape === 'no object') {
    const answer = pick([undefined, null, 5, 'text', true]);
    const want = answer === undefined || answer === null ? ['estimate: reading usage threw'] : ['estimate: odd'];
    return { nav: { storage: { estimate: () => Promise.resolve(answer) } }, want };
  }
  // half the usages and quotas whole numbers, so the estimate is often the answer
  const field = () => (random() < 0.5 ? pick(values.slice(0, 4)) : pick(values))();
  const usage = field();
  const quota = field();
  const answer = { quota };
  if (shape === 'usage throws') Object.defineProperty(answer, 'usage', { get() { throw clean(new Error('fuzz')); }, enumerable: false });
  else answer.usage = usage;
  if (shape === 'quota throws') Object.defineProperty(answer, 'quota', { get() { throw clean(new Error('fuzz')); }, enumerable: false });
  let want;
  if (shape === 'usage throws') want = ['estimate: reading usage threw'];
  else if (shape === 'quota throws') want = ['estimate: reading quota threw'];
  else if (bytes(usage) && bytes(quota)) want = ['estimate: is', 'usage:', JSON.stringify(usage), 'quota:', JSON.stringify(quota)];
  else want = ['estimate: odd'];
  return { nav: { storage: { estimate: () => Promise.resolve(answer) } }, want };
}
const FUZZ = 300;
const outcomes = new Map();
let predicted = 0;
for (let i = 0; i < FUZZ; i++) {
  const { nav, want } = fuzzCase();
  const lines = await run(nav, src);
  const said = lines.filter((l) => l !== 'available');
  const at = said.indexOf(want[0]);
  const ok = at >= 0 && want.every((w, k) => said[at + k] === w);
  if (ok) predicted++;
  else console.log(`fuzz case ${i}: wanted ${JSON.stringify(want)}, the app said ${JSON.stringify(said.slice(0, 6))}`);
  const outcome = said.find((l) => l.startsWith('estimate: ') || l.startsWith('presence: '));
  outcomes.set(outcome, (outcomes.get(outcome) || 0) + 1);
}
console.log(`== fuzz: ${FUZZ} answers from the seed 343`);
for (const [outcome, count] of [...outcomes].sort()) console.log(`${count} ${outcome}`);
console.log(`fuzz: the outcome the answer predicts: ${predicted} of ${FUZZ}`);
console.log(`calls that settled exactly once (none when not asked): ${once} of ${plays}`);
console.log('done');
