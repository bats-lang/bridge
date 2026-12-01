// Runs dist/pwa/service-worker.js, as pwa generated it, with its scope
// at https://example.org/app/, and sends it GETs: which it answers
// (the app's own files, directly in the scope) and which it leaves to
// the network (a path in a subdirectory of the scope, such as pages
// published beside the app, one outside the scope, another origin's,
// Capacitor's files, and a POST that is not a share). Then a share: a POST
// of a file to share-target is kept only when it is a navigation (the
// manifest's share_target), and the same POST made as fetch_send makes it
// (fetch with its init, mode 'cors') is left to the network and keeps
// nothing (keyword: external outside).
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const scope = 'https://example.org/app/';
const listeners = { install: [], activate: [], fetch: [] };
const fetched = [];
const cached = [];
const cache = {
  put: async request => { cached.push(new URL(typeof request === 'string' ? request : request.url).pathname); },
  addAll: async () => {},
  match: async () => undefined,
  keys: async () => [],
};
const self = {
  location: new URL(scope + 'service-worker.js'),
  registration: { scope },
  addEventListener: (type, f) => listeners[type].push(f),
  skipWaiting: () => {},
  clients: { claim: async () => {} },
};
const context = vm.createContext({
  self, URL, btoa, Promise,
  caches: { open: async () => cache, keys: async () => [], match: async () => undefined, delete: async () => true },
  fetch: async request => { fetched.push(request.url); return { ok: true, clone: () => ({}) }; },
  Response: class { static redirect() { return {}; } },
});
vm.runInContext(readFileSync('dist/pwa/service-worker.js', 'utf-8'), context);

const ask = async (method, url, request = { method, url }) => {
  let answered = false;
  const event = { request, respondWith: p => { answered = true; return Promise.resolve(p).catch(() => {}); } };
  for (const f of listeners.fetch) f(event);
  await new Promise(r => setTimeout(r, 10));
  console.log(`${method} ${url}${request.mode ? ' (' + request.mode + ')' : ''}: ${answered ? 'answered' : 'left to the network'}`);
};

await ask('GET', scope);
await ask('GET', scope + '?shared=1');
await ask('GET', scope + 'app.wasm');
await ask('GET', scope + 'icon-192.png');
await ask('GET', scope + 'homepage/');
await ask('GET', scope + 'homepage/privacy.html');
await ask('GET', scope + 'docs/a/b.html');
await ask('GET', 'https://example.org/other.html');
await ask('GET', 'https://example.org/_capacitor_file_/a.epub');
await ask('GET', 'https://elsewhere.example/app/feed.xml');
await ask('POST', scope + 'app.wasm');
console.log(`kept: ${cached.join(' ')}`);

// A multipart body with one file in the field file, as a share sends it
const shared = () => {
  const form = new FormData();
  form.append('file', new Blob([new Uint8Array([1, 2, 3])], { type: 'application/epub+zip' }), 'Doc.epub');
  return form;
};
const target = scope + 'share-target';
cached.length = 0;
// fetch_send's request: fetch(url, { method, headers, body, cache: 'no-store' })
const sent = new Request(target, { method: 'POST', headers: [], body: shared(), cache: 'no-store' });
await ask('POST', target, sent);
console.log(`kept: ${cached.join(' ') || '(nothing)'}`);
// the browser's navigation to the share target (a Request cannot be made
// with mode 'navigate', so the same body is read through one that has it)
const body = new Request(target, { method: 'POST', body: shared() });
await ask('POST', target, { method: 'POST', url: target, mode: 'navigate', formData: () => body.formData() });
console.log(`kept: ${cached.join(' ') || '(nothing)'}`);
