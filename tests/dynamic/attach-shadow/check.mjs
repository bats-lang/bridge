// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_attach_shadow, in jsdom (which has attachShadow, named
// slots and assignedNodes), over a page with hosts (bridge#363, keyword:
// attach-shadow). The app attaches a root to "h-slots" and makes a named and an
// unnamed slot and an element with one under it, changes the innermost twice by
// its id; fills, edits, empties and fills again other roots; says every other
// way the operation can end in one flush, an operation after each still
// applied (a second root on a host, a list, no element, a root as the host, a
// root id that names an element, and two hosts whose attachShadow this test
// makes throw an InvalidStateError and another kind of error, which the
// platform's own documentation gives and jsdom does not make); copies a host
// (CLONE_NODE: the copy has no root); and makes something under a root whose
// host left the page, which is made nowhere. Prints what each root holds,
// which children each slot holds, what console.error was told, and the ids in
// the document. Then the same app through the form before
// (bridge-package-info.js), which stops at operation 22, and the two bounds.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const BOOT = "\nconst root = document.getElementById('bats-root');";
const page = '<!DOCTYPE html><html><body><div id="bats-root">' +
  '<div id="h-slots"><p id="pa" slot="a">A</p><p id="pplain">plain</p><p id="pz" slot="z">Z</p></div>' +
  '<div id="h-edit"></div><div id="h-refill"></div><div id="h-plain"></div><span id="h-stub"></span>' +
  '<span id="h-stub-other"></span><div id="h-last"></div><div id="h-gone"></div><ul id="list"></ul>' +
  '<div id="marker">before</div><div id="sheet"></div>' +
  '</div></body></html>';

let runs = 0;
async function run(file, errors) {
  const dom = new JSDOM(page, { url: 'http://localhost', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const { DOMException } = dom.window;
  // The platform's documented refusals that jsdom does not make, as the
  // platform would throw them
  document.getElementById('h-stub').attachShadow = () => { throw new DOMException('stand-in', 'InvalidStateError'); };
  document.getElementById('h-stub-other').attachShadow = () => { throw new dom.window.RangeError('stand-in'); };
  console.error = (...what) => errors.push(what.join(' '));
  const src = readFileSync(file, 'utf-8');
  const boot = src.lastIndexOf(BOOT);
  if (boot < 0) throw new Error(`${file}: boot code not found`);
  const tmp = join(tmpdir(), `bridge-attach-shadow-${process.pid}-${runs++}.mjs`);
  writeFileSync(tmp, src.slice(0, boot) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  const root = document.getElementById('bats-root');
  let stopped = null;
  try {
    await loadWASM(readFileSync('dist/debug/app.wasm'), root, {});
  } catch (error) {
    stopped = error.message;
  }
  return { dom, root, stopped };
}

const errors = [];
const { root, stopped } = await run('dist/bridge.js', errors);
console.log(`stopped: ${stopped}`);
for (const line of errors) console.log(line);
const show = (id) => {
  const host = document.getElementById(id);
  const shadow = host && host.shadowRoot;
  console.log(`${id}: ${shadow ? shadow.innerHTML : 'no root'}`);
};
for (const id of ['h-slots', 'h-edit', 'h-refill', 'h-plain', 'h-stub', 'h-stub-other', 'h-last', 'h-gone', 'list', 'sheet']) show(id);
const slot = (root, id) => root.getElementById(id).assignedNodes().map((node) => node.id || node.nodeName);
const slots = document.getElementById('h-slots').shadowRoot;
console.log(`slot a holds: ${slot(slots, 's-named').join(' ')}`);
console.log(`slot default holds: ${slot(slots, 's-default').join(' ')}`);
const copy = document.getElementById('h-copy');
console.log(`copy: ${copy ? `there, root ${copy.shadowRoot ? 'yes' : 'none'}` : 'missing'}`);
console.log(`the host's root: ${document.getElementById('h-slots').shadowRoot ? 'yes' : 'none'}`);
console.log(`marker: ${document.getElementById('marker').textContent}`);
console.log(`late: ${document.getElementById('g-late') ? 'made' : 'not made'}`);
console.log(`ids: ${[...document.querySelectorAll('[id]')].map((el) => el.id).join(' ')}`);

// The form before it (produce_bridge_app_package_info) is kept beside it, has
// no operation 22, and stops at it as at any unknown operation; both forms
// are within their bounds
const newer = readFileSync('dist/bridge.js', 'utf-8');
const older = readFileSync('dist/bridge-package-info.js', 'utf-8');
console.log(`bridge.js within the bound of produce_bridge_app_attach_shadow: ${Buffer.byteLength(newer) <= 183037}`);
console.log(`bridge-package-info.js within the bound of produce_bridge_app_package_info: ${Buffer.byteLength(older) <= 181787}`);
console.log(`bridge-package-info.js has no shadow section: ${!older.includes('shadowRoots') && !older.includes('domOps[22]')}`);
const olderErrors = [];
const before = await run('dist/bridge-package-info.js', olderErrors);
console.log(`the form before: stopped: ${before.stopped}`);
console.log(`the form before: root ${document.getElementById('h-slots').shadowRoot ? 'yes' : 'none'}, errors ${olderErrors.length}`);
