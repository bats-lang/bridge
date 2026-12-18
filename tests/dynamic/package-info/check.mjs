// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_package_info, in jsdom, with a stand-in for Capacitor
// and its PackageInfo plugin as each case plays it (bridge#344). The app says
// whether the plugin is there for each atom, asks for the app's package and
// then the WebView's, and logs each answer as its constructor with every
// field and value it holds (a value: its typeof, the form of its text and
// the text; a text over 4096 bytes as its length and first 64 bytes), then
// done, and each case ends when the app logs done. Every call is counted
// where it settles (the generated JS's bats_on_permission_result), and each
// of the two must settle exactly once. The named cases play every outcome
// the plugin documents (the packages, no WebView package, each code each
// method documents with its message, UNIMPLEMENTED, no plugin in a browser),
// every field of each answer as each JSON kind and each flaw, rejections of
// every shape, and bridge's fixed list of nasty values: values JSON has no
// form for, throwing getters and Proxy traps, a cycle, thenables, texts over
// 1 MiB, a lookup of the plugin or of its method that throws, a call that
// throws or gives no promise, and, by rewriting the generated JS, texts that
// cannot be kept, JSON the json package does not parse and codes JS never
// gives. Then a fuzz from a fixed seed plays random answers and checks each
// outcome against what the answer predicts. A TypeError's message and stack
// are the engine's, so they are named instead. Last, the package.json lines
// of the plugins, in both forms of produce_plugin_dependencies.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { createHash } from 'node:crypto';

// Every call the app asks goes through packageAsked and every settle through
// packageSettled, which counts it for the newest call of its number (a number
// is used again once its call settled)
const src = readFileSync('dist/bridge.js', 'utf-8')
  .replaceAll('instance.exports.bats_on_permission_result(', 'globalThis.packageSettled(instance, ')
  .replace('bats_js_package_info: batsJsPackageInfo,',
    'bats_js_package_info: (id, method) => { globalThis.packageAsked(id); return batsJsPackageInfo(id, method); },');
let calls = [];
globalThis.packageAsked = (id) => { calls.push({ id, settles: 0 }); };
globalThis.packageSettled = (instance, id, v) => {
  const call = calls.findLast((c) => c.id === id);
  if (call) call.settles++; else calls.push({ id, settles: 1, unasked: true });
  return instance.exports.bats_on_permission_result(id, v);
};
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_package_info: ${Buffer.byteLength(src) <= 181787}`);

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
// The app's lines for one load with globalThis.Capacitor as given (none when
// undefined); the two calls it asks must each have settled exactly once,
// after one more turn of the event loop
async function run(capacitor, text) {
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  if (capacitor === undefined) delete globalThis.Capacitor;
  else Object.defineProperty(globalThis, 'Capacitor', { value: capacitor, configurable: true, writable: true });
  calls = [];
  const lines = [];
  const consoleLog = console.log;
  let ended;
  const done = new Promise((resolve) => { ended = resolve; });
  console.log = (...parts) => {
    const line = parts.join(' ').replace(/^\[bats:\w+\] /, '');
    if (line === 'done') ended(); else lines.push(line);
  };
  const tmp = join(tmpdir(), `bridge-package-info-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  await done;
  await new Promise((resolve) => setImmediate(resolve));
  console.log = consoleLog;
  plays++;
  if (calls.length === 2 && calls.every((c) => c.settles === 1 && !c.unasked)) once++;
  else console.log(`settles of each call: ${calls.map((c) => (c.unasked ? 'unasked ' : '') + c.settles).join(', ') || 'none'}, asked two calls once each`);
  return lines.map(engineWords);
}

async function play(title, capacitor, { text = src } = {}) {
  console.log(`== ${title}`);
  for (const l of await run(capacitor, text)) console.log(l);
}

const sha = (s) => createHash('sha256').update(s).digest('hex');
const D1 = sha('the upload key'), D2 = sha('the app signing key');
const appIs = (fields = {}) => Object.assign({
  packageName: 'org.example.quire', versionName: '2026.12.11.13575', firstInstallTime: '1765400000000',
  lastUpdateTime: '1765900000000', signingCertificatesSha256: [D1],
}, fields);
const webIs = (fields = {}) => ({ webViewPackage: Object.assign({
  packageName: 'com.google.android.webview', versionName: '131.0.6778.135', lastUpdateTime: '1765000000000',
}, fields) });
// A field left out: the answer without it
const without = (answer, key) => { const copy = { ...answer }; delete copy[key]; return copy; };
const webWithout = (key) => ({ webViewPackage: without(webIs().webViewPackage, key) });
// The plugin's rejection, as Capacitor makes one: an Error with a code
const refusal = (code, message) => clean(Object.assign(new Error(message), { code }));
// Capacitor in the native app with the plugin given; each method logs that it was called
const native = (plugin) => ({ isNativePlatform: () => true, Plugins: { PackageInfo: plugin } });
const answering = (app, web) => native({
  getAppPackage: () => { console.log('getAppPackage()'); return app(); },
  getWebViewPackage: () => { console.log('getWebViewPackage()'); return web(); },
});
const both = (app, web) => answering(() => Promise.resolve(app), () => Promise.resolve(web));

await play('both packages, two signing certificates', both(appIs({ signingCertificatesSha256: [D1, D2] }), webIs()));
await play('no version names, one certificate, and the platform reports no WebView package',
  both(appIs({ versionName: null }), { webViewPackage: null }));
await play('empty version names', both(appIs({ versionName: '' }), webIs({ versionName: '' })));
await play('fields the atoms do not read are kept in the answer',
  both(appIs({ longVersionCode: '42' }), { webViewPackage: { ...webIs().webViewPackage, extra: 1 }, other: true }));
await play('a key one byte from a key the atoms read is not that key',
  both({ ...appIs(), packageNamf: 'other' }, webIs()));
await play('a key that begins with a key the atoms read, before it, is not that key',
  both({ packageNames: 'other', ...appIs() }, { webViewPackages: null, ...webIs() }));
await play('the app NAME_NOT_FOUND, the WebView UNEXPECTED, each with its message',
  answering(() => Promise.reject(refusal('NAME_NOT_FOUND', 'org.example.quire')),
    () => Promise.reject(refusal('UNEXPECTED', 'IllegalStateException: no WebView'))));
await play('the app UNEXPECTED, the WebView INVALID_OPTIONS with an empty message',
  answering(() => Promise.reject(refusal('UNEXPECTED', 'The package info has no signingInfo')),
    () => Promise.reject(refusal('INVALID_OPTIONS', ''))));
await play('the app INVALID_OPTIONS; NAME_NOT_FOUND from the WebView, which getWebViewPackage does not document',
  answering(() => Promise.reject(refusal('INVALID_OPTIONS', 'getAppPackage takes no options, and was given: x')),
    () => Promise.reject(refusal('NAME_NOT_FOUND', 'webview'))));
await play('UNIMPLEMENTED from both (a platform with no implementation)',
  answering(() => Promise.reject(refusal('UNIMPLEMENTED', 'not implemented on ios')),
    () => Promise.reject(refusal('UNIMPLEMENTED', 'not implemented on ios'))));
await play('a browser: no Capacitor', undefined);
await play('Capacitor, not native', { isNativePlatform: () => false, Plugins: { PackageInfo: {} } });
await play('the native app without the plugin', { isNativePlatform: () => true, Plugins: {} });

// Each field of each answer as each JSON kind and each flaw
const kinds = [['left out', undefined], ['null', null], ['true', true], ['a number', 5], ['empty', ''],
  ['a list', ['x']], ['an object', { x: 1 }]];
for (const key of ['packageName', 'versionName', 'firstInstallTime', 'lastUpdateTime', 'signingCertificatesSha256']) {
  for (const [name, value] of kinds) {
    if (key === 'versionName' && (value === null || value === '')) continue;
    const app = value === undefined ? without(appIs(), key) : appIs({ [key]: value });
    const webKey = key === 'firstInstallTime' ? 'lastUpdateTime' : key === 'signingCertificatesSha256' ? 'packageName' : key;
    const web = value === undefined ? webWithout(webKey) : webIs({ [webKey]: value });
    await play(`the app's ${key} and the WebView's ${webKey}: ${name}`, both(app, web));
  }
}
for (const [name, value] of kinds) {
  if (value === null) continue;
  await play(`the WebView answer's webViewPackage: ${name}`,
    both(appIs(), value === undefined ? {} : { webViewPackage: value }));
}
for (const time of ['12a', '-5', '1.5', ' 12']) {
  await play(`times that are not decimal digits: ${JSON.stringify(time)}`,
    both(appIs({ lastUpdateTime: time }), webIs({ lastUpdateTime: time })));
}
for (const [name, list] of [['none', []], ['in uppercase', [D1.toUpperCase()]], ['63 digits', [D1.slice(1)]],
  ['65 digits', [D1 + '0']], ['a second that is a number', [D1, 5]], ['a third that is not hex', [D1, D2, 'x'.repeat(64)]],
  ['one that is null', [null]], ['a second that is a list', [D1, [D2]]], ['three', [D1, D2, sha('a third')]],
  ['one with a hex letter past f', ['g' + D1.slice(1)]], ['one with a byte just past 9', [':' + D1.slice(1)]],
  ['one with a byte just before 0', ['/' + D1.slice(1)]], ['one with a byte just before a', ['`' + D1.slice(1)]]]) {
  await play(`signing certificates: ${name}`, both(appIs({ signingCertificatesSha256: list }), webIs()));
}

// Rejections of every shape
const rejecting = (reason) => answering(() => Promise.reject(reason), () => Promise.reject(reason));
await play('a rejection with no code', rejecting(clean(new Error('no code'))));
await play('a rejection whose code is a number', rejecting(refusal(5, 'five')));
await play('a rejection whose code is empty', rejecting(refusal('', 'empty')));
await play('a rejection whose code is null', rejecting(refusal(null, 'null')));
await play('a rejection whose code no method documents', rejecting(refusal('DENIED', 'denied')));
await play('a rejection whose code is one byte from NAME_NOT_FOUND', rejecting(refusal('NAME_NOT_FOUNE', 'x')));
await play('a rejection whose code begins with UNEXPECTED', rejecting(refusal('UNEXPECTEDLY', 'x')));
await play('a rejection with a code and no message', rejecting({ code: 'UNEXPECTED' }));
await play('a rejection whose message is a number', rejecting({ code: 'UNEXPECTED', message: 5 }));
await play('a rejection whose message is null', rejecting({ code: 'INVALID_OPTIONS', message: null }));
await play('a rejection whose message is a list', rejecting({ code: 'INVALID_OPTIONS', message: ['x'] }));
await play('a rejection whose message is an object', rejecting({ code: 'UNEXPECTED', message: { x: 1 } }));
await play('UNIMPLEMENTED with a message that is a number (the message is not read)', rejecting({ code: 'UNIMPLEMENTED', message: 5 }));
await play('a rejection whose code is a list', rejecting({ code: ['UNEXPECTED'], message: 'x' }));
await play('a rejection whose code is an object', rejecting({ code: { c: 1 }, message: 'x' }));
await play('a rejection whose code is true', rejecting({ code: true, message: 'x' }));
await play('a rejection that is a text', rejecting('denied'));
await play('a rejection that is a number', rejecting(5));
await play('a rejection that is null', rejecting(null));
await play('a rejection that is a list', rejecting(['UNEXPECTED']));
await play('a rejection that is true', rejecting(true));
await play('a rejection of nothing', rejecting(undefined));
await play('a rejection whose JSON throws (written as String)',
  rejecting({ toJSON() { throw clean(new Error('no JSON')); }, toString: () => 'UNEXPECTED' }));
await play('a rejection whose text is over 1 MiB', rejecting({ code: 'UNEXPECTED', message: 'x'.repeat(1048576) }));

// Answers that are not an object of JSON
const resolving = (answer) => answering(() => Promise.resolve(answer), () => Promise.resolve(answer));
await play('an answer of nothing', resolving(undefined));
await play('an answer of null', resolving(null));
await play('an answer that is a text', resolving('org.example.quire'));
await play('an answer that is a number', resolving(5));
await play('an answer that is true', resolving(true));
await play('an answer that is a list', resolving([appIs()]));
await play('an answer that is a BigInt (JSON writes its digits)', resolving(12n));
await play('an answer that is a cycle (written as String)',
  resolving((() => { const a = appIs(); a.self = a; return a; })()));
await play('an answer whose JSON and String both throw (written as its typeof)',
  resolving({ toJSON() { throw clean(new Error('no JSON')); }, toString() { throw clean(new Error('no text')); } }));
await play('an answer that is a symbol (written as String)', resolving(Symbol('package')));
await play('an answer whose text is over 1 MiB', resolving(appIs({ packageName: 'x'.repeat(1048576) })));
await play('an answer whose text is 1 MiB, the cap (a name of 1048576 bytes less the rest of its JSON)',
  both(appIs({ packageName: 'x'.repeat(1048576 - JSON.stringify(appIs({ packageName: '' })).length) }), webIs()));
await play('an answer that is a Proxy whose traps throw (written as its typeof)',
  resolving(new Proxy({}, { get: (t, k) => { if (k === 'then') return undefined; throw clean(new Error('read ' + String(k))); } })));
await play('a promise of a thenable, which it takes on',
  answering(() => Promise.resolve({ then: (r) => r(appIs()) }), () => Promise.resolve(webIs())));
await play('names with UTF-8 and a lone surrogate (JSON escapes it)',
  both(appIs({ packageName: 'org.exämple.\uD800' }), webIs({ versionName: '\u{1F600}' })));

// The lookups, the call and its answer
await play('Capacitor.Plugins throws as it is looked up',
  { isNativePlatform: () => true, get Plugins() { throw clean(new Error('no plugins')); } });
let lookups = 0;
await play('the plugin is there (two reads of Capacitor.Plugins for each presence check), then throws as each call looks it up',
  { isNativePlatform: () => true, get Plugins() { if (lookups++ > 3) throw clean(new Error('gone')); return { PackageInfo: {} }; } });
await play('looking the method up throws',
  native({ get getAppPackage() { throw clean(new Error('no method')); }, get getWebViewPackage() { throw clean(new Error('no method')); } }));
await play('the method is no function', native({ getAppPackage: 5, getWebViewPackage: 'x' }));
await play('the call throws as it is made',
  answering(() => { throw clean(new Error('threw')); }, () => { throw clean(new TypeError('threw')); }));
await play('the call gives an answer with no promise', answering(() => appIs(), () => webIs()));
await play('the call gives nothing', answering(() => undefined, () => null));
await play('the call gives a thenable, not a promise',
  answering(() => ({ then: (r) => r(appIs()) }), () => ({ then: (r) => r(webIs()) })));
await play('the call gives a promise whose then throws, which is a rejection',
  answering(() => { const p = Promise.resolve(appIs()); p.then = () => { throw clean(new Error('then threw')); }; return p; },
    () => Promise.resolve(webIs())));
await play('the call gives a Proxy whose prototype cannot be read, which is no promise',
  answering(() => new Proxy({}, { getPrototypeOf: () => { throw clean(new Error('no prototype')); } }), () => Promise.resolve(webIs())));
await play('methods that answer only when called on the plugin (as Capacitor\'s are), with no arguments',
  (() => {
    const plugin = {
      getAppPackage() {
        console.log('getAppPackage(), on the plugin: ' + (this === plugin) + ', arguments: ' + arguments.length);
        return this === plugin ? Promise.resolve(appIs()) : Promise.reject(refusal('UNEXPECTED', 'not on the plugin'));
      },
      getWebViewPackage() {
        console.log('getWebViewPackage(), on the plugin: ' + (this === plugin) + ', arguments: ' + arguments.length);
        return this === plugin ? Promise.resolve(webIs()) : Promise.reject(refusal('UNEXPECTED', 'not on the plugin'));
      },
    };
    return native(plugin);
  })());

// The generated JS rewritten: texts that cannot be kept, JSON the json
// package does not parse, and codes JS never gives
const fine = () => both(appIs(), webIs());
await play('a text that cannot be kept, its typeof kept', fine(),
  { text: rewrite('function estimateKeep(', 'pendBlob(utf8.encode(text))', 'pendBlob(utf8.encode(Symbol()))') });
await play('a text that cannot be kept, nor its typeof', fine(),
  { text: rewrite('function estimateKeep(', 'pendBlob(utf8.encode(typeof v))', 'pendBlob(utf8.encode(Symbol()))',
    rewrite('function estimateKeep(', 'pendBlob(utf8.encode(text))', 'pendBlob(utf8.encode(Symbol()))')) });
await play('a JSON text the json package does not parse', fine(),
  { text: rewrite('function googleSay(', "return [1, t];", "return [1, t + '}'];") });
await play('a JSON text that is empty', fine(),
  { text: rewrite('function googleSay(', "return [1, t];", "return [1, ''];") });
await play('a rejection whose JSON text the json package does not parse', rejecting(refusal('UNEXPECTED', 'x')),
  { text: rewrite('function googleSay(', "return [1, t];", "return [1, t + '}'];") });
await play('a rejection whose JSON text is empty', rejecting(refusal('UNEXPECTED', 'x')),
  { text: rewrite('function googleSay(', "return [1, t];", "return [1, ''];") });
await play('a key given twice: the first is taken', fine(),
  { text: rewrite('function googleSay(', "return [1, t];",
    "return [1, t.replace('{', '{\"packageName\":\"the first\",\"versionName\":\"1\",\"firstInstallTime\":\"2\",\"lastUpdateTime\":\"3\",\"signingCertificatesSha256\":[\"' + 'a'.repeat(64) + '\"],\"code\":\"UNEXPECTED\",\"message\":\"the first\",\"webViewPackage\":null,')];") });
await play('a rejection with a key given twice: the first is taken',
  rejecting(refusal('NAME_NOT_FOUND', 'the second')),
  { text: rewrite('function googleSay(', "return [1, t];", "return [1, t.replace('{', '{\"code\":\"INVALID_OPTIONS\",\"message\":\"the first\",')];") });
await play('a code JS never gives: no plugin with a fact (17)', undefined,
  { text: rewrite('function batsJsPackageInfo(', 'settle(id, 7)', 'settle(id, 17)') });
await play('a code JS never gives: a step 9', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 9 + 10') });
await play('a code JS never gives: a step 7 with a fact (no plugin has none)', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 7 + 10') });
await play('a code JS never gives: a step 8', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 8 + 10') });
await play('a code JS never gives: a step 0', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 0 + 10') });
await play('a code JS never gives: a negative code', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10 * estimateKeep(id, 0, v)', 'v => -(1 + 10 * estimateKeep(id, 0, v))') });
await play('a code JS never gives: a fact of form 7', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 700 + 10') });
await play('a code JS never gives: a fact past two digits', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 10000 + 10') });
await play('a code JS never gives: undefined (form 4) with a text', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 290 + 10') });
await play('a code JS never gives: an answer, written as JSON, with no text', resolving(undefined),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 - 270 + 10') });
await play('a code JS never gives: a rejection of a form past 6, with its text kept',
  rejecting(refusal('UNEXPECTED', 'x')),
  { text: rewrite('function batsJsPackageInfo(', 'e => 2 + 10', 'e => 2 + 700 + 10') });
await play('an answer written as JSON whose typeof is a string (JSON is read whatever the typeof)', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 40 + 10') });
await play('an answer written as String whose text is JSON of an object (not read as JSON)', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 100 + 10') });
await play('an answer written as its typeof whose text is JSON of an object (not read as JSON)', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 200 + 10') });
await play('an answer written as its typeof kept whose text is JSON of an object (not read as JSON)', fine(),
  { text: rewrite('function batsJsPackageInfo(', 'v => 1 + 10', 'v => 1 + 400 + 10') });
await play('each text is handed over once: a second read finds none', fine(),
  { text: rewrite('function batsJsStorageEstimateText(', 'function batsJsStorageEstimateText(id, slot) {',
    'function batsJsStorageEstimateText(id, slot) { estimateTextOnce(id, slot); return estimateTextOnce(id, slot); }\n  function estimateTextOnce(id, slot) {') });
await play('a presence code JS never gives', fine(),
  { text: rewrite('function batsJsPackageInfoAvailable(', '? 1 : 2', '? 9 : 2') });
await play('a presence code JS never gives: a step 4 with the fact of what threw',
  { isNativePlatform: () => true, get Plugins() { throw clean(new Error('no plugins')); } },
  { text: rewrite('function batsJsPackageInfoAvailable(', 'return 3 + 10 * estimateKeep(-1, 1, e);',
    'return 4 + 10 * estimateKeep(-1, 1, e);') });
await play('a presence code JS never gives, with the text of what threw kept',
  { isNativePlatform: () => true, get Plugins() { throw clean(new Error('no plugins')); } },
  { text: rewrite('function batsJsPackageInfoAvailable(', 'return 3 + 10 * estimateKeep(-1, 1, e);',
    'return 3 + 10 * (30 + estimateKeep(-1, 1, e));') });
await play('a presence code JS never gives: a negative one', fine(),
  { text: rewrite('function batsJsPackageInfoAvailable(', '? 1 : 2', '? -3 : 2') });

// The fuzz: answers made from a fixed seed (mulberry32), each outcome
// checked against what the answer predicts: the first field, in the order
// the atom reads them, that the plugin's documentation rules out, and the
// package when there is none
let seed = 344;
const random = () => {
  seed = (seed + 0x6D2B79F5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const pick = (list) => list[Math.floor(random() * list.length)];
const digits = () => String(Math.floor(random() * 2 ** 50));
const fieldValues = [undefined, null, true, 5, '', 'x', ['x'], { x: 1 }, '12a', '\uDBFF'];
const field = (good) => (random() < 0.6 ? good() : pick(fieldValues));
const certificate = () => (random() < 0.8 ? sha(String(random())) : pick(fieldValues));
// The flaw a value of a field has, or none
const textFlaw = (v) => (v === undefined ? 'missing' : typeof v !== 'string' ? 'not a string' : v === '' ? 'empty' : null);
const timeFlaw = (v) => textFlaw(v) || (/^[0-9]+$/.test(v) ? null : 'not decimal digits');
const versionFlaw = (v) => (v === undefined ? 'missing' : v === null || typeof v === 'string' ? null : 'not a string');
const listFlaw = (v) => (v === undefined ? 'missing' : !Array.isArray(v) ? 'not a list' : v.length === 0 ? 'no certificate'
  : v.every((d) => typeof d === 'string' && /^[0-9a-f]{64}$/.test(d)) ? null : 'not a SHA-256 in lowercase hex');
const set = (o, k, v) => { if (v !== undefined) o[k] = v; return o; };
function fuzzCase() {
  const app = {};
  set(app, 'packageName', field(() => 'org.example.' + digits()));
  set(app, 'versionName', field(() => digits()));
  set(app, 'firstInstallTime', field(digits));
  set(app, 'lastUpdateTime', field(digits));
  const list = random() < 0.7 ? Array.from({ length: 1 + Math.floor(random() * 3) }, certificate) : pick(fieldValues);
  set(app, 'signingCertificatesSha256', list);
  const checks = [['packageName', textFlaw], ['versionName', versionFlaw], ['firstInstallTime', timeFlaw],
    ['lastUpdateTime', timeFlaw], ['signingCertificatesSha256', listFlaw]];
  const appFirst = checks.map(([k, f]) => [k, f(app[k])]).find(([, f]) => f !== null);
  const appWant = appFirst ? ['app: unexpected', 'unexpected: a field', `field: ${appFirst[0]}`, `flaw: ${appFirst[1]}`] : ['app: is'];
  let web;
  let webWant;
  const shape = random();
  if (shape < 0.15) { web = { webViewPackage: null }; webWant = ['webview: none']; }
  else if (shape < 0.25) {
    const v = pick([undefined, true, 5, 'x', ['x']]);
    web = set({}, 'webViewPackage', v);
    webWant = ['webview: unexpected', 'unexpected: a field', 'field: webViewPackage', `flaw: ${v === undefined ? 'missing' : 'neither an object nor null'}`];
  } else {
    const inner = {};
    set(inner, 'packageName', field(() => 'com.google.android.webview'));
    set(inner, 'versionName', field(() => digits()));
    set(inner, 'lastUpdateTime', field(digits));
    web = { webViewPackage: inner };
    const first = [['packageName', textFlaw], ['versionName', versionFlaw], ['lastUpdateTime', timeFlaw]]
      .map(([k, f]) => [k, f(inner[k])]).find(([, f]) => f !== null);
    webWant = first ? ['webview: unexpected', 'unexpected: a field', `field: ${first[0]}`, `flaw: ${first[1]}`] : ['webview: is'];
  }
  return { capacitor: both(app, web), want: [appWant, webWant] };
}
const FUZZ = 200;
const outcomes = new Map();
let predicted = 0;
for (let i = 0; i < FUZZ; i++) {
  const { capacitor, want } = fuzzCase();
  const lines = await run(capacitor, src);
  const ok = want.every((w) => {
    const at = lines.indexOf(w[0]);
    return at >= 0 && w.every((line, k) => lines[at + k] === line);
  });
  if (ok) predicted++;
  else console.log(`fuzz case ${i}: wanted ${JSON.stringify(want)}, the app said ${JSON.stringify(lines)}`);
  for (const prefix of ['app: ', 'webview: ']) {
    const at = lines.findIndex((l) => l.startsWith(prefix));
    const outcome = lines[at] === `${prefix}unexpected` ? `${lines[at]}, ${lines[at + 2]}, ${lines[at + 3]}` : lines[at];
    outcomes.set(outcome, (outcomes.get(outcome) || 0) + 1);
  }
}
console.log(`== fuzz: ${FUZZ} answers from the seed 344`);
for (const [outcome, count] of [...outcomes].sort()) console.log(`${count} ${outcome}`);
console.log(`fuzz: the outcome the answer predicts: ${predicted} of ${FUZZ}`);
console.log(`plays whose two calls each settled exactly once: ${once} of ${plays}`);

// The plugins' package.json lines: the old form without PackageInfo, the new one with it
console.log('== produce_plugin_dependencies (the old form, the table without PackageInfo)');
console.log(readFileSync('dist/dependencies-old.txt', 'utf-8'));
console.log(`within its bound of 640: ${Buffer.byteLength(readFileSync('dist/dependencies-old.txt')) <= 640}`);
console.log('== produce_plugin_dependencies_package_info');
console.log(readFileSync('dist/dependencies.txt', 'utf-8'));
console.log(`within its bound of 737: ${Buffer.byteLength(readFileSync('dist/dependencies.txt')) <= 737}`);
console.log('done');
