// Proves that look.mjs sees what it says it sees: a page with each fault put in on purpose, and
// one without any. Needs Node and Chromium, no app and no network.
//
//   node --test scripts/browser/look-test.mjs

import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const LOOK = fileURLToPath(new URL('./look.mjs', import.meta.url));
const FOLDER = mkdtempSync(join(tmpdir(), 'look-browser-test-'));

const page = (body, head = '') => `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>t</title>
<style>body{margin:0;background:#fff;color:#111;font:16px sans-serif}
button{min-width:44px;min-height:44px;font-size:16px}${head}</style></head><body>${body}</body></html>`;

let elsewhere = '';
const seenElsewhere = [];      // the cookies that the other site got
const PAGES = {
  '/tongue': (lang, cookies) => page(/tongue=id/.test(cookies) ? '<div style="width:600px">Wide</div>' : '<p>Fine</p>'),
  // Nothing wrong: large grey text (3.5 to 1), a link inside a sentence, a small checkbox in a large
  // label, words only for screen readers, a closed dialog, a disabled pale button, and a row that
  // scrolls sideways by itself.
  '/clean': () => page(`<h1 style="color:#888;font-size:30px">Large and grey</h1>
    <p>Read <a href="/clean">this</a> first.</p>
    <label style="display:flex;align-items:center;min-height:44px;min-width:44px"><input type="checkbox">Yes</label>
    <span style="position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)">for screen readers only</span>
    <dialog><button style="min-width:0;min-height:0;width:9px">no</button></dialog>
    <button disabled style="color:#ccc">Later</button>
    <div style="overflow-x:auto;width:200px;white-space:nowrap">one two three four five six seven eight nine ten</div>
    <input aria-label="n" style="font-size:16px;min-height:44px" placeholder="Name">
    <div style="overflow:hidden;width:60px;height:9px"><div style="position:absolute;width:200px">Not cut: its place is the page</div></div>
    <p style="padding-top:30px">Well done \u{1F389}</p>`),
  '/overflow': () => page('<div style="width:600px;height:20px;background:#eee"></div>'),
  '/narrow-only': () => page('<div style="width:340px;height:20px;background:#eee"></div>'),
  '/calm-only': () => page('<div class="w">x</div>', '@media (prefers-reduced-motion: reduce){.w{width:2000px}}'),
  '/indonesian': (lang) => page(lang === 'id'
    ? '<div style="width:60px;overflow:hidden;white-space:nowrap">Pengaturan keluarga</div>'
    : '<div>Family</div>'),
  '/cut': () => page('<div style="width:60px;overflow:hidden;white-space:nowrap">A label that is cut</div>'),
  '/off-screen': () => page('<div style="overflow:hidden"><div style="margin-left:250px;white-space:nowrap">Words that leave the screen</div></div>'),
  '/small': () => page('<button style="min-width:0;min-height:0;width:30px;height:30px">x</button>'),
  '/input': () => page('<input aria-label="n" style="font-size:12px;min-height:44px">'),
  '/console': () => page('<p>x</p><script>console.error("put in on purpose"); throw new Error("thrown on purpose")</script>'),
  '/other-site': () => page(`<img alt="" src="${elsewhere}/pixel.png">`),
  '/pale': () => page('<p style="color:#999">Pale words</p>'),
  // White by its CSS colour, dark by the picture that lies there.
  '/on-picture': () => page(`<div style="position:relative;height:100px">
    <img alt="" style="position:absolute;inset:0;width:100%;height:100%" src="data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 1 1' preserveAspectRatio='none'><rect width='1' height='1' fill='%23222'/></svg>">
    <p style="position:relative;margin:0;padding:20px;color:#333">Dark words on a dark picture</p></div>`),
  '/covered': () => page(`<div style="position:relative"><p style="margin:0">Under the paper</p>
    <div style="position:absolute;inset:0;background:#fd6"></div></div>`),
  '/pale-placeholder': () => page('<input aria-label="n" style="font-size:16px;min-height:44px" placeholder="Name">',
    'input::placeholder{color:#ccc}'),
  '/sheet': () => page(`<button onclick="document.querySelector('dialog').showModal()" id="open">Open</button>
    <dialog style="background:#fff"><p style="color:#bbb">Pale in the sheet</p></dialog>`),
  // A sheet that hides what does not fit the screen.
  '/tall-sheet': () => page(`<button onclick="document.querySelector('dialog').showModal()" id="open">Open</button><div style="height:3000px"></div>
    <dialog style="max-height:90vh;overflow:hidden"><div style="height:900px"></div><p>Last row of the sheet</p></dialog>`),
  '/long': () => page('<div style="height:9000px"></div><p style="color:#999">Pale, far down</p>'),
  // Longer than it was before the screen was made as tall as the page.
  '/full-height': () => page('<div style="height:300px"></div><div style="min-height:100vh"></div><p style="color:#999">Pale below the screen</p>'),
  '/spill': () => page('<button style="width:60px;padding:0;white-space:nowrap">Simpan perubahan</button>'),
  '/half-covered': () => page(`<div style="position:relative;width:300px"><p style="margin:0">Half of this lies under paper</p>
    <div style="position:absolute;top:0;left:110px;width:190px;height:40px;background:#fd6"></div></div>`),
  '/faded': () => page('<div style="opacity:.4"><p>Faded words</p></div>'),
  '/dark-spot': () => page(`<p style="position:relative;margin:0;width:300px">One letter of this line stands on a dark spot
    <i style="position:absolute;left:100px;top:0;width:12px;height:18px;background:#111;z-index:-1"></i></p>`),
  // The page spoils what the check calls.
  '/spoiled': () => page('<p>Words</p><script>document.getAnimations = null</script>'),
  '/one-name': () => page('<p>One</p>'),
  '/one/name': () => page('<p>Two</p>'),
  // Only for who is signed in; anybody else is sent to /door by the server, or by a script.
  '/members': (lang, cookies) => (/(^|; )sid=s3cret=\/x(;|$)/.test(cookies) ? page('<p>Welcome back</p>') : { to: '/door?from=members' }),
  '/members-by-script': (lang, cookies) => page(/sid=/.test(cookies) ? '<p>Welcome back</p>' : '<script>location.replace("/door")</script>'),
  '/door': () => page('<p>Sign in</p>'),
  '/shows-cookies': (lang, cookies) => page(/sid=/.test(cookies) ? '<div style="width:600px">Wide</div><script>if (document.cookie.includes("sid")) console.error("a script can read it")</script>' : '<p>Fine</p>'),
  '/slow': () => null,          // never answers
};

let server, other, base;
const listen = (handler) => new Promise((resolve) => {
  const s = createServer(handler);
  s.listen(0, '127.0.0.1', () => resolve(s));
});

before(async () => {
  other = await listen((req, res) => {
    seenElsewhere.push(req.headers.cookie ?? '');
    res.writeHead(200, { 'content-type': 'text/html' });
    res.end(req.url.startsWith('/shows-cookies') ? page('<p>Fine</p>') : '');
  });
  elsewhere = `http://127.0.0.1:${other.address().port}`;
  server = await listen((req, res) => {
    const path = req.url.split('?')[0];
    if (path === '/favicon.ico') { res.writeHead(204); return res.end(); }
    if (!(path in PAGES)) { res.writeHead(404, { 'content-type': 'text/html' }); return res.end(page('<p>Not found</p>')); }
    const lang = /locale=id/.test(req.headers.cookie || '') ? 'id' : 'en';
    const html = PAGES[path](lang, req.headers.cookie || '');
    if (html === null) return;
    if (html.to) { res.writeHead(303, { location: html.to }); return res.end(); }
    res.writeHead(200, { 'content-type': 'text/html' });
    res.end(html);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => {
  for (const s of [server, other]) { s?.closeAllConnections(); s?.close(); }
  rmSync(FOLDER, { recursive: true, force: true });
});

// The processes of a browser whose profile look.mjs made in FOLDER.
const left = () => readdirSync('/proc').filter((pid) => /^\d+$/.test(pid)).filter((pid) => {
  try { return readFileSync(`/proc/${pid}/cmdline`, 'utf8').includes(join(FOLDER, 'look-browser-')); } catch { return false; }
});
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function start(args) {
  const child = spawn(process.execPath, [LOOK, `--base=${base}`, `--out=${join(FOLDER, 'out')}`, ...args],
    { env: { ...process.env, TMPDIR: FOLDER } });
  let out = '';
  child.stdout.on('data', (d) => (out += d));
  child.stderr.on('data', (d) => (out += d));
  const done = new Promise((resolve) => child.on('close', (code, signal) => resolve({ code: code ?? signal, out })));
  return { child, done };
}
const look = (...args) => start(['--widths=320,390', '--langs=en,id', ...args]).done;

// The lines of OUT that report KIND.
const reports = (out, kind) => out.split('\n').filter((line) => line.startsWith(`${kind}:`));

async function finds(address, kind, pattern) {
  const { code, out } = await look(address);
  assert.equal(code, 1, out);
  const lines = reports(out, kind);
  assert.ok(lines.some((line) => pattern.test(line)), `no "${kind}" line like ${pattern} in:\n${out}`);
  return { out, lines };
}

test('a page with nothing wrong passes, with its pictures, and leaves no browser', async () => {
  const { code, out } = await look('/clean');
  assert.equal(code, 0, out);
  assert.match(out, /look: no problems/);
  for (const name of ['clean.en.320.png', 'clean.id.390.reduce.png'])
    assert.ok(existsSync(join(FOLDER, 'out', name)), `no picture ${name}`);
  // A killed process is still listed for a moment on a busy computer.
  for (let i = 0; i < 30 && left().length > 0; i++) await sleep(100);
  assert.deepEqual(left(), []);
});

test('the cookie that chooses the language has the name that is given', async () => {
  const { code, out } = await look('--cookie=tongue', '/tongue');
  assert.equal(code, 1, out);
  assert.match(reports(out, 'overflow').join(), /\bid\b/);
  assert.doesNotMatch(reports(out, 'overflow').join(), /\ben\b/);
});

const cookieFile = (name, text) => {
  const file = join(FOLDER, name);
  writeFileSync(file, text);
  return `--cookies=${file}`;
};

test('a page for who is signed in', async () => {
  const signedIn = cookieFile('signed-in', '# of Ani\n\nsid=s3cret=/x\r\nother=1\n');
  const { code, out } = await look(signedIn, '/members', '/members-by-script');
  assert.equal(code, 0, out);
  const wide = await look(signedIn, '/shows-cookies');
  assert.equal(reports(wide.out, 'overflow').length, 1, wide.out);
  assert.deepEqual(reports(wide.out, 'console'), []);
});

test('a language in the file of cookies does not take the place of --langs', async () => {
  const { out } = await look(cookieFile('with-language', 'sid=s3cret=/x\nlocale=en\n'), '/indonesian');
  assert.match(reports(out, 'clipped').join(), /Pengaturan/, out);
});

test('a page that sends us away is not taken for the page', async () => {
  for (const address of ['/members', '/members-by-script']) {
    const { code, out } = await look(cookieFile('too-old', 'gone=1\n'), address);
    assert.equal(code, 1, out);
    assert.match(reports(out, 'open').join(), /led to \/door instead/, out);
    assert.doesNotMatch(out, /from=members/);
  }
});

test('without cookies a page may lead to another', async () => {
  const { code, out } = await look('/members');
  assert.equal(code, 0, out);
});

test('the cookies go to no other site', async () => {
  const { code, out } = await look(cookieFile('signed-in', 'sid=s3cret=/x\n'), `${elsewhere}/shows-cookies`);
  assert.equal(code, 0, out);
  assert.ok(seenElsewhere.length > 0 && seenElsewhere.every((cookies) => !/sid/.test(cookies)), seenElsewhere.join('|'));
});

test('a file of cookies that is missing or wrong: exit 2, and it shows none', async () => {
  const missing = await look(`--cookies=${join(FOLDER, 'no-such')}`, '/door');
  assert.equal(missing.code, 2, missing.out);
  assert.match(missing.out, /^look: .*no-such/m);
  const wrong = await look(cookieFile('wrong', 'sid=1\ns3cret without a name\n'), '/door');
  assert.equal(wrong.code, 2, wrong.out);
  assert.match(wrong.out, /^look: .*line 2/m);
  assert.doesNotMatch(wrong.out, /s3cret/);
});

test('a page wider than the screen', () => finds('/overflow', 'overflow', /600 px/));
test('only at the width where it happens', async () => {
  const { lines } = await finds('/narrow-only', 'overflow', /320/);
  assert.doesNotMatch(lines.join(), /390/);
});
test('only with reduced motion', async () => {
  const { lines } = await finds('/calm-only', 'overflow', /reduced motion/);
  assert.doesNotMatch(lines.join(), /with motion/);
});
test('only in Indonesian', async () => {
  const { lines } = await finds('/indonesian', 'clipped', /Pengaturan/);
  assert.match(lines.join(), /; id\]/);
});
test('a label that is cut off', () => finds('/cut', 'clipped', /A label that is cut/));
test('words that leave the screen', () => finds('/off-screen', 'clipped', /Words that leave/));
test('a control under 44 by 44', () => finds('/small', 'target', /30 by 30/));
test('an input under 16 px', () => finds('/input', 'input', /12 px/));
test('errors in the console', async () => {
  const { out } = await finds('/console', 'console', /put in on purpose/);
  assert.match(out, /thrown on purpose/);
});
test('a request to another site', () => finds('/other-site', 'other site', /pixel\.png/));
test('pale text', () => finds('/pale', 'contrast', /Pale words.*2\.8/));
test('text on a picture is measured against the picture', () => finds('/on-picture', 'contrast', /Dark words/));
test('text that something lies over', () => finds('/covered', 'unseen', /Under the paper/));
test('a pale placeholder', () => finds('/pale-placeholder', 'contrast', /Name/));
test('what a click opens', async () => {
  assert.equal((await look('/sheet')).code, 0);
  await finds('/sheet::#open', 'contrast', /Pale in the sheet/);
});
test('a sheet that does not fit the screen', () => finds('/tall-sheet::#open', 'clipped', /Last row of the sheet/));
test('a click on nothing', () => finds('/clean::#no-such', 'open', /#no-such/));
test('far down a long page', () => finds('/long', 'contrast', /Pale, far down/));
test('at the end of a page that grows with the screen', () => finds('/full-height', 'contrast', /Pale below the screen/));
test('words that run out of their button', () => finds('/spill', 'clipped', /Simpan perubahan/));
test('text that something lies over in part', () => finds('/half-covered', 'unseen', /Half of this/));
test('text made pale by its opacity', () => finds('/faded', 'contrast', /Faded words.*2\.\d/));
test('one letter on a dark spot', () => finds('/dark-spot', 'contrast', /One letter/));
test('a page where the check itself fails is reported, and the next is looked at', async () => {
  const { code, out } = await look('/spoiled', '/pale');
  assert.equal(code, 1, out);
  assert.match(out, /^open: \/spoiled .*getAnimations/m);
  assert.match(out, /^contrast: \/pale /m);
});
test('two addresses never share a picture', async () => {
  const { out } = await look('/one-name', '/one/name');
  assert.match(out, /no problems, 16 pictures/);
  assert.equal(readdirSync(join(FOLDER, 'out')).filter((name) => name.endsWith('.png')).length, 16);
});
test('a page that is not there', () => finds('/nowhere', 'open', /404/));

test('no server: exit 2, and no browser is left', async () => {
  const { code, out } = await start(['--base=http://127.0.0.1:1', '/']).done;
  assert.equal(code, 2, out);
  await sleep(500);
  assert.deepEqual(left().map((pid) => readFileSync(`/proc/${pid}/cmdline`, 'utf8')), []);
});

test('a browser that dies: exit 2', { timeout: 20000 }, async () => {
  const { child, done } = start(['/slow']);
  try {
    for (let i = 0; i < 100 && left().length === 0; i++) await sleep(100);
    await sleep(1000);
    for (const pid of left()) try { process.kill(Number(pid), 'SIGKILL'); } catch {}
    const { code, out } = await done;
    assert.equal(code, 2, out);
    assert.match(out, /^look: .*browser/m);
  } finally { child.kill('SIGKILL'); }
});

test('no address: exit 2', async () => assert.equal((await start([]).done).code, 2));

for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  test(`${signal} takes the browser down too`, async () => {
    const { child, done } = start(['/slow']);
    for (let i = 0; i < 100 && left().length === 0; i++) await sleep(100);
    assert.notDeepEqual(left(), [], 'the browser did not start');
    await sleep(500);
    child.kill(signal);
    await done;
    await sleep(500);
    assert.deepEqual(left(), []);
    assert.deepEqual(readdirSync(FOLDER).filter((name) => name.startsWith('look-browser-')), [], 'the profile is left');
  });
}
