// Runs dist/debug/app.wasm through the bridge.js that gen wrote (the newest
// form, whose flush is the book flush) in Chrome, not jsdom: jsdom loads no
// media, and what is tested is the browser's own media load (keyword:
// stop-media, bridge#315). The page has "page" (an <audio id="voice"> whose src
// is a blob URL, a <video id="film"> whose blob URL is in a <source> child),
// "sheet", and buttons "stop" and "old"; the app clones "page" into "sheet" as
// "copy" at start.
//
// Once the four media of "page" and "copy" have fired loadstart, a button is
// clicked: the app then, in one flush, clones "page" again as "late" (its media
// have not yet fired loadstart, their resource selection is pending) and stops
// the media: "stop" by STOP_MEDIA on "page", "copy" and "late"; "old" by setting
// the src of "voice" and "film", the only media with ids, to "data:,". In the
// same task, right after the click, the page revokes both blob URLs.
//
// No sleep says when nothing more will come: a control made after the click, in
// the same task (an <audio> and a <video> with a <source>, each given a blob URL
// revoked at once), fails as an unstopped element does, and the browser runs
// those media tasks in order, so the page waits for the control's two error
// events and the test for its two failed requests. Then it prints, for each
// media element, its networkState, whether src and source children are left
// and its currentSrc; every error event outside the control; and every failed
// request outside the control, by URL, but those failed as net::ERR_ABORTED
// (the abort of a fetch that was running, which is what a stop does, and which
// comes or not depending on whether the fetch had ended).
import { chromium } from 'playwright-core';
import { readFileSync } from 'node:fs';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
const boot = src.lastIndexOf(BOOT);
if (boot < 0) throw new Error('bridge.js: boot code not found');
const bridge = src.slice(0, boot) + '\n';
const wasm = readFileSync('dist/debug/app.wasm');
const html = '<!DOCTYPE html><html><body><div id="bats-root">' +
  '<button id="stop">Stop</button><button id="old">Old</button><div id="sheet"></div>' +
  '</div></body></html>';

// The page's part: everything from the blob URLs to the control's errors
async function inPage(button) {
  // 800 samples of silence: an 8-bit mono WAV at 8 kHz
  const wav = () => {
    const n = 800, bytes = new Uint8Array(44 + n).fill(128), view = new DataView(bytes.buffer);
    const tag = (at, text) => { for (let i = 0; i < 4; i++) bytes[at + i] = text.charCodeAt(i); };
    tag(0, 'RIFF'); view.setUint32(4, 36 + n, true); tag(8, 'WAVE'); tag(12, 'fmt ');
    view.setUint32(16, 16, true); view.setUint16(20, 1, true); view.setUint16(22, 1, true);
    view.setUint32(24, 8000, true); view.setUint32(28, 8000, true); view.setUint16(32, 1, true);
    view.setUint16(34, 8, true); tag(36, 'data'); view.setUint32(40, n, true);
    return URL.createObjectURL(new Blob([bytes], { type: 'audio/wav' }));
  };
  const audioUrl = wav(), videoUrl = wav();
  const named = (url) => url === audioUrl ? 'the audio URL' : url === videoUrl ? 'the video URL' : url === '' ? 'empty' : url === 'data:,' ? '"data:,"' : 'another URL';
  const where = (el) => `${(el.closest('#page,#copy,#late,#control') || { id: 'outside' }).id} ${el.localName}`;
  const inControl = (el) => el instanceof Element && el.closest('#control') !== null;
  const errors = [];
  let controlErrors = 0, controlFailed;
  const controlDone = new Promise((resolve) => { controlFailed = resolve; });
  document.addEventListener('error', (e) => {
    if (!(e.target instanceof Element)) errors.push('error at a target that is no element');
    else if (!inControl(e.target)) errors.push(`error at ${where(e.target)}`);
    else if (++controlErrors === 2) controlFailed();
  }, true);
  const started = new Set();
  let allStarted;
  const fourStarted = new Promise((resolve) => { allStarted = resolve; });
  document.addEventListener('loadstart', (e) => {
    if (e.target.closest('#page,#copy')) started.add(e.target);
    if (started.size === 4) allStarted();
  }, true);

  const page = document.createElement('div');
  page.id = 'page';
  const voice = document.createElement('audio');
  voice.id = 'voice';
  voice.src = audioUrl;
  const film = document.createElement('video');
  film.id = 'film';
  const source = document.createElement('source');
  source.src = videoUrl;
  film.append(source);
  page.append(voice, film);
  const root = document.getElementById('bats-root');
  root.prepend(page);
  const { loadWASM } = await import('/bridge.mjs');
  await loadWASM(await (await fetch('/app.wasm')).arrayBuffer(), root, {});
  await fourStarted;

  // One task: the click (the app's flush), the revoke, the control
  document.getElementById(button).click();
  URL.revokeObjectURL(audioUrl);
  URL.revokeObjectURL(videoUrl);
  const control = document.createElement('div');
  control.id = 'control';
  const controlAudio = document.createElement('audio');
  controlAudio.src = wav();
  const controlVideo = document.createElement('video');
  const controlSource = document.createElement('source');
  controlSource.src = wav();
  controlVideo.append(controlSource);
  control.append(controlAudio, controlVideo);
  document.body.append(control);
  const controlUrls = [controlAudio.src, controlSource.src];
  for (const url of controlUrls) URL.revokeObjectURL(url);
  await controlDone;

  const media = [...document.querySelectorAll('#page audio, #page video, #copy audio, #copy video, #late audio, #late video')];
  const states = media.map((m) => `${where(m)}: networkState ${m.networkState === 0 ? 'NETWORK_EMPTY' : 'not NETWORK_EMPTY'}, ` +
    `src ${m.hasAttribute('src') ? named(m.getAttribute('src')) : 'removed'}, ` +
    `${m.querySelectorAll('source').length} source children, currentSrc ${named(m.currentSrc)}`);
  return { states, errors: errors.sort(), controlUrls, audioUrl, videoUrl };
}

const browser = await chromium.launch({ channel: 'chrome' });
try {
  for (const button of ['stop', 'old']) {
    console.log(`== ${button}`);
    const page = await browser.newPage();
    const failed = [];
    page.on('requestfailed', (request) => failed.push({ url: request.url(), text: (request.failure() || { errorText: 'no failure text' }).errorText }));
    page.on('pageerror', (error) => console.log(`page error: ${error.message}`));
    await page.route('http://bridge.test/**', (route) => {
      const path = new URL(route.request().url()).pathname;
      if (path === '/') return route.fulfill({ contentType: 'text/html', body: html });
      if (path === '/bridge.mjs') return route.fulfill({ contentType: 'text/javascript', body: bridge });
      if (path === '/app.wasm') return route.fulfill({ contentType: 'application/wasm', body: wasm });
      return route.fulfill({ status: 404, body: '' });
    });
    await page.goto('http://bridge.test/');
    const seen = await page.evaluate(inPage, button);
    // The control's two failed requests, which come after any of the others
    const failedOnce = (url) => new Promise((resolve) => {
      const heard = (request) => { if (request.url() === url) { page.off('requestfailed', heard); resolve(); } };
      page.on('requestfailed', heard);
      if (failed.some((f) => f.url === url)) { page.off('requestfailed', heard); resolve(); }
    });
    await Promise.all(seen.controlUrls.map(failedOnce));
    for (const line of seen.states) console.log(line);
    console.log(`error events: ${seen.errors.length ? seen.errors.join(', ') : 'none'}`);
    const named = (url) => url === seen.audioUrl ? 'the audio URL' : url === seen.videoUrl ? 'the video URL' : 'another URL';
    const others = failed.filter((f) => !seen.controlUrls.includes(f.url) && f.text !== 'net::ERR_ABORTED')
      .map((f) => `${named(f.url)} ${f.text}`).sort();
    console.log(`failed requests: ${others.length ? others.join(', ') : 'none'}`);
    await page.close();
  }
} finally {
  await browser.close();
}
