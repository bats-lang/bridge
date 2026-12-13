// Runs dist/debug/app.wasm through the bridge.js that gen wrote with
// produce_bridge_app_store_file, in jsdom, playing the native app: Capacitor
// with a stand-in Filesystem (bridge#327). The app makes a fixed sequence of
// calls (list, read, write twice with the same key and once with a key that
// names a parent directory, read, list, delete twice, ...) and logs each
// answer as its constructor with the text or bytes it holds. The cases: a
// Filesystem that works (the second write replaces the first, the file names
// are the escaped keys), no plugin, a write the plugin rejects, a rename it
// rejects, calls that throw, listings that reject, a file that holds nothing, and,
// by rewriting where the generated JS writes its code, the codes JS never gives.
import { JSDOM } from 'jsdom';
import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const src = readFileSync('dist/bridge.js', 'utf-8');
const BOOT = "\nconst root = document.getElementById('bats-root');";
if (src.lastIndexOf(BOOT) < 0) throw new Error('bridge.js: boot code not found');
console.log(`bridge.js within the bound of produce_bridge_app_store_file: ${Buffer.byteLength(src) <= 155979}`);

// The bridge.js with the first `from` after `anchor` replaced by `to`
const rewrite = (anchor, from, to) => {
  const start = src.indexOf(anchor);
  const at = start < 0 ? -1 : src.indexOf(from, start);
  if (at < 0) throw new Error(`bridge.js: ${from} not found after ${anchor}`);
  return src.slice(0, at) + to + src.slice(at + from.length);
};
const clean = (e) => { delete e.stack; return e; };

// A Filesystem that keeps its files in a map, as the plugin answers
function filesystem(log, { writeFile, rename, readdir, readFile, deleteFile } = {}) {
  const files = new Map();
  const dirs = new Set();
  const note = (call, o) => log.push(`${call} ${o.path !== undefined ? JSON.stringify(o.path) : o.from + ' -> ' + o.to}`);
  const fs = {
    writeFile: (o) => {
      note('writeFile', o);
      if (writeFile) return writeFile(o);
      // a write takes a while, so a call made after it that is not kept waiting would not see it
      return new Promise((r) => setTimeout(r, 20)).then(() => {
        files.set(o.path, o.data); dirs.add(o.path.split('/')[0]);
        return { uri: 'file:///' + o.path };
      });
    },
    rename: (o) => {
      note('rename', o);
      if (rename) return rename(o);
      if (!files.has(o.from)) return Promise.reject(new Error('Source does not exist'));
      files.set(o.to, files.get(o.from)); files.delete(o.from);
      return Promise.resolve();
    },
    readdir: (o) => {
      note('readdir', o);
      if (readdir) return readdir(o);
      if (o.path === '') return Promise.resolve({ files: [...dirs].map((name) => ({ name, type: 'directory' })) });
      if (!dirs.has(o.path)) return Promise.reject(new Error('Directory does not exist'));
      return Promise.resolve({ files: [...files.keys()].filter((k) => k.startsWith(o.path + '/')).map((k) => ({ name: k.slice(o.path.length + 1), type: 'file' })) });
    },
    readFile: (o) => {
      note('readFile', o);
      if (readFile) return readFile(o, files);
      return files.has(o.path) ? Promise.resolve({ data: files.get(o.path) }) : Promise.reject(new Error('File does not exist'));
    },
    deleteFile: (o) => {
      note('deleteFile', o);
      if (deleteFile) return deleteFile(o);
      files.delete(o.path);
      return Promise.resolve();
    },
  };
  return fs;
}

let n = 0;
async function play(title, { text = src, plugin = true, ...fsOptions } = {}) {
  console.log(`== ${title}`);
  const dom = new JSDOM(
    '<!DOCTYPE html><html><body><div id="bats-root"></div></body></html>',
    { url: 'http://localhost/', pretendToBeVisual: true });
  global.document = dom.window.document;
  global.window = dom.window;
  const calls = [];
  globalThis.Capacitor = {
    isNativePlatform: () => true,
    Plugins: plugin ? { Filesystem: filesystem(calls, fsOptions) } : {},
  };
  const lines = [];
  const consoleLog = console.log;
  console.log = (...parts) => lines.push(parts.join(' ').replace(/^\[bats:\w+\] /, ''));
  const tmp = join(tmpdir(), `bridge-store-file-${process.pid}-${n++}.mjs`);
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
  console.log(`calls: ${calls.join('; ') || 'none'}`);
}

await play('the plugin works: a write replaces the file, a key is escaped, a name is listed');
await play('there is no Filesystem plugin', { plugin: false });
await play('the plugin rejects the write', { writeFile: () => Promise.reject(clean(new Error('disk full'))) });
await play('the plugin rejects the rename', { rename: () => Promise.reject(clean(new Error('exists'))) });
await play('the write throws as it is called', { writeFile: () => { throw clean(new Error('threw')); } });
await play('the plugin rejects with nothing', { writeFile: () => Promise.reject() });
await play('the listing of the directory rejects', { readdir: () => Promise.reject(clean(new Error('denied'))) });
await play('the listing throws as it is called', { readdir: () => { throw clean(new Error('threw')); } });
await play('the read rejects', { readFile: () => Promise.reject(clean(new Error('unreadable'))) });
await play('a file that holds nothing', { readFile: () => Promise.resolve({ data: '' }) });
await play('the delete rejects', { deleteFile: () => Promise.reject(clean(new Error('busy'))) });
await play('a code JS never gives for a write', { text: rewrite('function batsJsStoreFileWrite(', 'x => storeSaid(id, x, -2));', 'x => storeSaid(id, x, 9));'), writeFile: () => Promise.reject(clean(new Error('x'))) });
await play('a handle JS did not hand out for a read', { text: rewrite('function batsJsStoreFileRead(', 'return u.length ? pendBlob(u) : -2;', 'return 4242;') });
await play('a code JS never gives for a listing', { text: rewrite('function batsJsStoreFileList(', "return names.length ? pendBlob(utf8.encode(names.join('\\n'))) : -2;", 'return 9;') });
await play('a code JS never gives for a delete', { text: rewrite('function batsJsStoreFileDelete(', "directory: 'DATA' }).then(() => 1)));", "directory: 'DATA' }).then(() => 9)));") });
console.log('done');
