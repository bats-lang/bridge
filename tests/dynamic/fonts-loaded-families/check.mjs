// Runs dist/debug/app.wasm through the bridge.js that gen wrote (the fonts
// families atom, bridge#324), in jsdom, playing document.fonts (jsdom has
// none) as an EventTarget whose `loadingdone` events carry `fontfaces`. The
// app logs each constructor it is told (history.pushState, spied here).
// Every constructor is played: FaceLoaded, FaceError, FaceLoading,
// FaceUnloaded (each with an ordinary, a non-ASCII and an empty family),
// FaceStatusUnexpected (an undocumented status, an empty one, a null one and a
// family that is a number), FacesNone (no fontfaces), FacesEmpty (an empty
// list), FacesUnreadable (the list's getter throws, a face's getter throws),
// and, with the same bridge.js rewritten where it writes its code or fires,
// the answers JS never gives: FaceUnexpected (code 9, and code 5 with too few
// bytes or a length past them) and FacesNothing (no bytes).
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_fonts_families: ${Buffer.byteLength(src) <= 151599}`);
console.log(`bridge.js has the fonts families atom beside the old one: ${src.includes('bats_js_listen_fonts_families') && src.includes('bats_js_listen_fonts:')}`);

const rewrite = (from, to) => {
  if (!src.includes(from)) throw new Error(`bridge.js: ${from} not found`);
  return src.replace(from, to);
};
const CODE = 'out[0] = code;';
const FIRE = 'fireBytes(fontsFamiliesListener, out);';

let n = 0;
async function play(title, text, events) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost', pretendToBeVisual: true });
  const win = dom.window;
  global.document = win.document;
  global.window = win;
  const fonts = new win.EventTarget();
  fonts.status = 'loaded';
  Object.defineProperty(win.document, 'fonts', { value: fonts, configurable: true });
  const push = win.history.pushState.bind(win.history);
  win.history.pushState = (state, title, url) => { console.log(`app: ${url}`); push(state, title, url); };
  const tmp = join(tmpdir(), `bridge-fonts-families-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  await loadWASM(readFileSync('dist/debug/app.wasm'), document.getElementById('bats-root'), {});
  const settle = () => new Promise(r => setTimeout(r, 50));
  const done = async (label, faces) => {
    console.log(`-- ${label}`);
    const e = new win.Event('loadingdone');
    if (typeof faces === 'function') faces(e); else e.fontfaces = faces;
    fonts.dispatchEvent(e);
    await settle();
  };
  await settle();
  await events({ win, fonts, done, settle });
}

await play('the documented events', src, async ({ win, fonts, done, settle }) => {
  await done('every documented status', [
    { family: 'Noto Serif', status: 'loaded' }, { family: 'Missing', status: 'error' },
    { family: 'Slow', status: 'loading' }, { family: 'Idle', status: 'unloaded' }]);
  await done('a non-ASCII and an empty family', [
    { family: 'Café', status: 'loaded' }, { family: '', status: 'loaded' }]);
  await done('an undocumented status, an empty one, a null one and a numeric family', [
    { family: 'Odd', status: 'weird' }, { family: 'Odd', status: '' }, { family: 42, status: null }]);
  await done('the event has no fontfaces', (e) => {});
  await done('the event lists no face', []);
  await done('reading the faces throws', (e) => {
    Object.defineProperty(e, 'fontfaces', { get() { throw new TypeError('boom'); } });
  });
  await done('reading a face throws', [
    { family: 'Before', status: 'loaded' },
    { get family() { return 'Broken'; }, get status() { throw new RangeError('boom'); } },
    { family: 'After', status: 'loaded' }]);
  console.log('-- a loadingerror is not a load done');
  fonts.dispatchEvent(new win.Event('loadingerror'));
  await settle();
});
await play('a code JS never gives', rewrite(CODE, 'out[0] = 9;'), async ({ done }) => {
  await done('a face', [{ family: 'Noto Serif', status: 'loaded' }]);
});
await play('a code 5 with too few bytes', rewrite(CODE, 'out[0] = 5;'), async ({ done }) => {
  await done('a family of three bytes', [{ family: 'abc', status: 'loaded' }]);
});
await play('a code 5 whose length runs past the bytes', rewrite(CODE, 'out[0] = 5;'), async ({ done }) => {
  await done('a family of four bytes', [{ family: 'abcd', status: 'loaded' }]);
});
await play('no bytes at all', rewrite(FIRE, 'fireBytes(fontsFamiliesListener, new Uint8Array(0));'), async ({ done }) => {
  await done('a face', [{ family: 'Noto Serif', status: 'loaded' }]);
});
console.log('done');
