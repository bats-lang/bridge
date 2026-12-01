// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_outside_answer, in jsdom. The app asks each URL of the old
// fetch_outside and of fetch_outside_answer (bridge#280) and logs the old
// answer and the constructor of the new one, with the text JS wrote. A
// stand-in fetch plays the platform: a body, a final URL that is data:, an
// empty final URL, a rejection with an Error, and (for "http://") a URL the
// URL parser refuses, so something throws before any fetch. The constructors
// JS never gives are played with the same bridge.js rewritten where it hands
// the code to the app: a code 9 and a handle (4242) JS did not hand out.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_outside_answer: ${Buffer.byteLength(src) <= 149349}`);

const rewrite = (from, to) => {
  if (!src.includes(from)) throw new Error(`bridge.js: ${from} not found`);
  return src.replace(from, to);
};

let n = 0;
async function play(title, text) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const asked = [];
  const answer = (url) => ({ ok: true, status: 200, url, headers: { get: () => null }, arrayBuffer: async () => new TextEncoder().encode('hello').buffer });
  global.fetch = async (url) => {
    asked.push(String(url));
    switch (String(url)) {
      case 'http://localhost/hello': return answer('http://localhost/hello');
      case 'http://localhost/to-data': return answer('data:text/plain,hello');
      case 'http://localhost/no-url': return answer('');
      default: throw new Error('refused');
    }
  };
  const lines = [];
  const consoleLog = console.log;
  console.log = (...parts) => lines.push(parts.join(' ').replace(/^\[bats:\w+\] /, ''));
  const tmp = join(tmpdir(), `bridge-outside-answer-${process.pid}-${n++}.mjs`);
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
  for (const l of lines) console.log(plain(l));
  console.log(`asked: ${asked.join(' ') || 'nothing'}`);
}

await play('the documented answers', src);
const CALL = 'instance.exports.bats_on_fetch_complete(resolverId, code);';
const first = src.indexOf('async function batsJsFetchOutsideAnswer(');
if (first < 0) throw new Error('bridge.js: the answer function not found');
const at = src.indexOf(CALL, first);
const cut = (to) => src.slice(0, at) + to + src.slice(at + CALL.length);
await play('a code JS never gives', cut('instance.exports.bats_on_fetch_complete(resolverId, 9);'));
await play('a handle JS did not hand out', cut('instance.exports.bats_on_fetch_complete(resolverId, 4242);'));
console.log('done');
