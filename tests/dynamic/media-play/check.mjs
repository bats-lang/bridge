// Runs dist/pwa/app.wasm through the bridge.js that gen wrote (with the media
// play atom), in jsdom, over a page with an <audio> and a <video> that have
// ids, one of each with no id, an <audio> with a non-ASCII id, and a div. jsdom
// plays no media, so the engine's events are played: `play` events that do not
// bubble. The app logs each constructor it is told (history.pushState,
// spied here). Every constructor is played: MediaPlayed (audio, video),
// MediaPlayedNoId (audio, video), MediaPlayNotMedia (a div, the document),
// and, with the same bridge.js rewritten where it writes its code or fires,
// the answers JS never gives: MediaPlayUnexpected (code 9), MediaPlayNothing
// (no bytes), and MediaPlayedNoId for a code 1 with no id (bridge#292).
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/pwa/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_media_play: ${Buffer.byteLength(src) <= 147499}`);
console.log(`bridge.js has the platform, image error and media play atoms: ${src.includes('bats_js_platform_fact') && src.includes('bats_js_listen_image_error') && src.includes('bats_js_listen_media_play')}`);

const rewrite = (from, to) => {
  if (!src.includes(from)) throw new Error(`bridge.js: ${from} not found`);
  return src.replace(from, to);
};
const CODE = 'out[0] = media < 0 ? 5 : (body.length ? 1 : 3) + media;';
const FIRE = 'fireBytes(mediaPlayListener, out);';

let n = 0;
async function play(title, text, events) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root">' +
    '<audio id="narration"></audio><video id="clip"></video>' +
    '<audio data-anonymous="audio"></audio><video data-anonymous="video"></video>' +
    '<audio id="café"></audio><div id="plain"></div>' +
    '</div></body></html>',
    { url: 'http://localhost', pretendToBeVisual: true });
  const win = dom.window;
  global.document = win.document;
  global.window = win;
  const push = win.history.pushState.bind(win.history);
  win.history.pushState = (state, title, url) => { console.log(`app: ${url}`); push(state, title, url); };
  const tmp = join(tmpdir(), `bridge-media-play-${process.pid}-${n++}.mjs`);
  writeFileSync(tmp, text.slice(0, text.lastIndexOf(BOOT)) + '\n');
  const { loadWASM } = await import(tmp);
  unlinkSync(tmp);
  const bubbled = [];
  win.document.addEventListener('play', (e) => bubbled.push(e.target.id || 'no id'));
  await loadWASM(readFileSync('dist/pwa/app.wasm'), document.getElementById('bats-root'), {});
  const settle = () => new Promise(r => setTimeout(r, 50));
  const play = (el) => el.dispatchEvent(new win.Event('play', { bubbles: false }));
  const el = (id) => document.getElementById(id);
  const anon = (kind) => document.querySelector(`[data-anonymous=${kind}]`);
  await settle();
  await events({ win, play, el, anon });
  await settle();
  console.log(`a bubble-phase listener on the document heard (only an event of the document itself reaches it): ${bubbled.join(' ') || 'nothing'}`);
}

await play('the documented events', src, async ({ win, play, el, anon }) => {
  console.log('-- an audio with an id'); play(el('narration'));
  console.log('-- a video with an id'); play(el('clip'));
  console.log('-- an audio with no id'); play(anon('audio'));
  console.log('-- a video with no id'); play(anon('video'));
  console.log('-- an audio with a non-ASCII id'); play(el('café'));
  console.log('-- a div'); play(el('plain'));
  console.log('-- the document'); win.document.dispatchEvent(new win.Event('play'));
  console.log('-- a pause is not a play'); el('narration').dispatchEvent(new win.Event('pause'));
});
await play('a code JS never gives', rewrite(CODE, 'out[0] = 9;'), async ({ play, el }) => {
  play(el('narration'));
});
await play('a code 1 with no id', rewrite(CODE, 'out[0] = 1;'), async ({ play, anon }) => {
  play(anon('audio'));
});
await play('no bytes at all', rewrite(FIRE, 'fireBytes(mediaPlayListener, new Uint8Array(0));'), async ({ play, el }) => {
  play(el('narration'));
});
console.log('done');
