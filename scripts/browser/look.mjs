// Looks at pages in a real browser, at every size, in every language, with and without reduced
// motion; takes pictures and says what is wrong. See docs/browser-testing.md.
//
//   node scripts/browser/look.mjs [options] ADDRESS...
//
//   ADDRESS            a path such as /dev/child?light=late, or a whole address. Add
//                      ::SELECTOR to click something first, such as a button that opens a sheet:
//                      '/dev/child::button[aria-controls=me-sheet]'. Several may follow.
//   --base=URL         where the paths are (http://localhost:8080)
//   --out=FOLDER       where the pictures and report.txt go (target/look)
//   --widths=LIST      320,360,390,430,1280
//   --langs=LIST       en; several, such as en,id, look at every page in each
//   --cookie=NAME      the cookie that holds the language (locale)
//   --cookies=FILE     look as somebody who is signed in: a file with one NAME=VALUE in each line, sent
//                      only to the site of --base. A page that then leads to another, such as the
//                      one for signing in, is a problem (open)
//   --jobs=N           browsers that look at once (2); each takes about one processor core
//
// It reports: a page wider than the screen (overflow), text cut off or off the screen
// or running out of its button (clipped), text that something lies over, all of it or a stretch
// as wide as two letters are high (unseen), controls under 44 by 44 (target), fields with letters
// under 16 px (input), errors in the console, requests to another site, contrast under 4.5 to 1,
// or 3 for large text (contrast), and a page, a click or a check that did not work (open).
//
// Contrast is measured from the pixels behind the letters, so also on pictures and paper, and in
// each part of a line for itself. The page is seen on a screen as tall as itself; an open sheet on
// one of 800 px.
// Not judged: words drawn inside a picture file, text that CSS makes (::before), disabled
// controls, text with an opacity of 0, a box that is no button and too small for its words, and
// what only hover or focus shows. Text that a scrolling box hides is counted in a note. A link
// inside a sentence may be small.
//
// Exit 0: nothing wrong. 1: something is. 2: it could not look. Needs Node 22+ and Chromium
// (CHROMIUM names another program).

import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { inflateSync } from 'node:zlib';
import { connect, openPage, sleep } from './cdp.mjs';

const HEIGHT = 800;
const TALLEST = 6000;           // a longer page is looked at in pieces of this height

function usage() {
  const header = readFileSync(new URL(import.meta.url), 'utf8').split('\n');
  console.error(header.slice(0, header.indexOf('')).map((line) => line.replace(/^\/\/ ?/, '')).join('\n'));
  process.exit(2);
}

const options = { base: 'http://localhost:8080', out: 'target/look', widths: '320,360,390,430,1280', langs: 'en', cookie: 'locale', cookies: '', jobs: '2' };
const addresses = [];
for (const argument of process.argv.slice(2)) {
  const option = /^--(\w+)=(.*)$/.exec(argument);
  if (option && option[1] in options) options[option[1]] = option[2];
  else if (argument.startsWith('-')) usage();
  else addresses.push(argument);
}
const widths = options.widths.split(',').map(Number);
const langs = options.langs.split(',');
const jobs = Number(options.jobs);
if (addresses.length === 0 || widths.some((w) => !(w > 0)) || !(jobs >= 1)) usage();

// The cookies of the file, as [name, value]. A message never shows what a line holds: it is as good
// as a password.
function readCookies(file) {
  let text;
  try { text = readFileSync(file, 'utf8'); } catch (error) { giveUp(`the cookies in ${file} cannot be read: ${error.code}`); }
  const cookies = [];
  text.split(/\r?\n/).forEach((line, index) => {
    if (line.trim() === '' || line.startsWith('#')) return;
    const at = line.indexOf('=');
    if (at < 1) giveUp(`${file}, line ${index + 1}: a cookie is written NAME=VALUE`);
    const name = line.slice(0, at).trim();
    // --langs says which language; one that was copied along would hide it.
    if (name !== options.cookie) cookies.push([name, line.slice(at + 1).trim()]);
  });
  if (cookies.length === 0) giveUp(`${file} has no cookie in it`);
  return cookies;
}
const cookies = options.cookies ? readCookies(options.cookies) : [];

// ---------------------------------------------------------------------------
// The browsers, which go when this program goes, however it goes.

const browsers = [];             // {process, profile}
let leaving = false;

function cleanUp() {
  leaving = true;
  for (const { process: browser } of browsers) {
    try { process.kill(-browser.pid, 'SIGKILL'); } catch {}
  }
  // Their processes need a moment to be gone, and write until then.
  for (const { profile } of browsers.splice(0))
    rmSync(profile, { recursive: true, force: true, maxRetries: 20, retryDelay: 50 });
}

process.on('exit', cleanUp);
for (const [signal, code] of [['SIGINT', 130], ['SIGTERM', 143], ['SIGHUP', 129]])
  process.on(signal, () => process.exit(code));
// A closed terminal or pipe.
for (const stream of [process.stdout, process.stderr]) stream.on('error', () => process.exit(2));

function giveUp(message) {
  console.error(`look: ${message}`);
  process.exit(2);
}
process.on('uncaughtException', (error) => giveUp(error.message));
process.on('unhandledRejection', (error) => giveUp(error?.message ?? error));

async function startBrowser() {
  const profile = mkdtempSync(join(tmpdir(), 'look-browser-'));
  const browser = spawn(process.env.CHROMIUM || 'chromium',
    ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run',
      '--hide-scrollbars', '--disable-gpu', '--disable-crash-reporter', '--force-color-profile=srgb', 'about:blank'],
    { detached: true, stdio: 'ignore' });
  browsers.push({ process: browser, profile });
  let failed;
  browser.on('error', (error) => (failed = error.message));
  let started = false;
  browser.on('exit', (code, signal) => {
    failed ??= `it ended with ${code ?? signal}`;
    // Its answers would be waited for in vain.
    if (started && !leaving) giveUp(`the browser is gone: ${failed}`);
  });
  const file = join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 300 && !failed; i++) {
    if (existsSync(file)) {
      const [port, path] = readFileSync(file, 'utf8').split('\n');
      if (path) {
        started = true;
        return within(20000, 'connecting to the browser', connect(`ws://127.0.0.1:${port}${path}`));
      }
    }
    await sleep(100);
  }
  giveUp(`Chromium did not start: ${failed ?? 'no DevToolsActivePort'}`);
}

const within = (ms, what, promise) => {
  let timer;
  return Promise.race([promise, new Promise((_, reject) => (timer = setTimeout(() => reject(new Error(`${what} took over ${ms / 1000} s`)), ms)))])
    .finally(() => clearTimeout(timer));
};

// ---------------------------------------------------------------------------
// What runs in the page.

// Everything that can be measured without pixels, for the part of the page on the screen now.
function measure(width) {
  const shown = (el) => el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
  // EL and the boxes that hold it, with their styles. What is laid out from the page or from a box
  // further out (position: absolute) is not held by those between.
  const holders = function* (el) {
    for (let a = el, free = false; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (free && s.position === 'static' && s.transform === 'none') continue;
      yield [a, s];
      if (s.position === 'fixed') return;
      free = s.position === 'absolute';
    }
  };
  const forReadersOnly = (el) => {
    for (const [a, s] of holders(el)) {
      if (a === document.body) break;
      if (s.clipPath === 'inset(50%)') return true;
      const r = a.getBoundingClientRect();
      if ((r.width <= 1 || r.height <= 1) && s.overflowX !== 'visible') return true;
    }
    return false;
  };
  const modal = [...document.querySelectorAll('dialog:modal')].pop();
  const reachable = (el) => !modal || modal.contains(el);
  const words = (text) => text.replace(/\s+/g, ' ').trim().slice(0, 40);
  const name = (el) => {
    const first = typeof el.className === 'string' ? el.className.trim().split(/\s+/)[0] : '';
    const text = words(el.innerText || el.getAttribute('aria-label') || el.getAttribute('name') || el.getAttribute('placeholder') || '');
    return `${el.localName}${el.id ? `#${el.id}` : first ? `.${first}` : ''}${text ? ` "${text}"` : ''}`;
  };
  const context = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
  const rgba = (colour) => {
    context.clearRect(0, 0, 1, 1);
    context.fillStyle = colour;
    context.fillRect(0, 0, 1, 1);
    return [...context.getImageData(0, 0, 1, 1).data];
  };

  // Where an element's box lies among the boxes that hold it: the part that can be seen, and
  // whether it is cut off (a box that hides what leaves it) or only scrolled away.
  const place = (el, rect) => {
    let { left, right, top, bottom } = rect;
    let cut = false, away = false, scrollsAcross = false, scrollsDown = false;
    const outside = (from, to, lower, upper) => Math.max(0, lower - from) + Math.max(0, to - upper);
    for (const [a, s] of holders(el)) {
      if (a === document.documentElement) break;
      const box = a.getBoundingClientRect();
      const across = s.overflowX, down = s.overflowY;
      if (across !== 'visible' && a !== document.body) {
        const out = outside(rect.left, rect.right, box.left, box.right);
        if (across === 'hidden' || across === 'clip') cut ||= !scrollsAcross && out > 1;
        else { scrollsAcross = true; away ||= out > 1; }
        left = Math.max(left, box.left);
        right = Math.min(right, box.right);
      }
      if (down !== 'visible' && a !== document.body) {
        const out = outside(rect.top, rect.bottom, box.top, box.bottom);
        if (down === 'hidden' || down === 'clip') cut ||= !scrollsDown && out > rect.height / 4;
        else { scrollsDown = true; away ||= out > 1; }
        top = Math.max(top, box.top);
        bottom = Math.min(bottom, box.bottom);
      }
    }
    const wholly = rect.right <= 0 || rect.bottom + scrollY <= 0; // put away on purpose, as a skip link
    const off = !scrollsAcross && !wholly && (rect.right > width + 0.5 || rect.left < -0.5);
    return { cut: !wholly && (cut || off), away, wholly, left, right, top, bottom };
  };

  const texts = [], clipped = [], targets = [], inputs = [];
  let scrolled = 0;

  // The words of a field are somewhere in its box; those of an element fill their lines.
  const addText = (el, rects, colour, label, inField = false) => {
    const boxes = [];
    let cut = false, away = false;
    for (const rect of rects) {
      if (rect.width < 1 || rect.height < 1) continue;
      const at = place(el, rect);
      if (at.wholly) continue;
      cut ||= at.cut;
      away ||= at.away;
      const box = [Math.max(0, at.left), Math.max(0, at.top), Math.min(width, at.right), Math.min(innerHeight, at.bottom)];
      if (box[2] - box[0] >= 1 && box[3] - box[1] >= 1) boxes.push(box.map(Math.round));
    }
    if (cut) clipped.push(label);
    // Cut text is reported as that; what a scrolling box hides cannot be judged.
    if (cut || el.closest(':disabled, [aria-disabled=true]')) return;
    if (away && boxes.length === 0) { scrolled++; return; }
    let opacity = 1;
    for (let a = el; a; a = a.parentElement) opacity *= parseFloat(getComputedStyle(a).opacity);
    const s = getComputedStyle(el);
    const size = parseFloat(s.fontSize);
    const rgb = rgba(colour);
    if (boxes.length) {
      texts.push({ label, boxes, colour: rgb.slice(0, 3), alpha: (rgb[3] / 255) * opacity, opacity, size, inField,
        large: size >= 24 || (size >= 18.66 && parseInt(s.fontWeight, 10) >= 700) });
    }
  };

  // The button or link that RECTS, the words of EL, run out of.
  const outOf = (el, rects) => {
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (a.matches('a[href], button, summary, [role=button], [role=tab]')) {
        const box = a.getBoundingClientRect();
        return s.display !== 'inline' && rects.some((r) => r.left < box.left - 1 || r.right > box.right + 1) ? a : null;
      }
      if (s.position === 'absolute' || s.position === 'fixed') return null; // put there on purpose
    }
    return null;
  };

  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  const range = document.createRange();
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const el = node.parentElement;
    if (!node.data.trim() || el.closest('script, style, noscript, template, option, textarea')) continue;
    if (!shown(el) || !reachable(el) || forReadersOnly(el)) continue;
    range.selectNodeContents(node);
    const s = getComputedStyle(el);
    const inSvg = el instanceof SVGElement;
    const rects = [...range.getClientRects()];
    addText(el, rects, inSvg ? s.fill : s.color, `"${words(node.data)}"`);
    const button = outOf(el, rects);
    if (button) clipped.push(`"${words(node.data)}" runs out of its ${button.localName}`);
  }

  for (const el of document.querySelectorAll('input, textarea, select')) {
    if (['hidden', 'checkbox', 'radio', 'button', 'submit', 'reset', 'range', 'color', 'file', 'image'].includes(el.type)) continue;
    if (!shown(el) || !reachable(el) || forReadersOnly(el)) continue;
    const s = getComputedStyle(el);
    if (parseFloat(s.fontSize) < 15.99) inputs.push(`${name(el)} has letters of ${parseFloat(s.fontSize)} px`);
    const text = el.localName === 'select' ? el.selectedOptions[0]?.text : el.value || el.placeholder;
    if (!text?.trim()) continue;
    const r = el.getBoundingClientRect();
    const edge = (side) => parseFloat(s[`padding${side}`]) + parseFloat(s[`border${side}Width`]);
    const inner = new DOMRect(r.left + edge('Left'), r.top + edge('Top'),
      r.width - edge('Left') - edge('Right'), r.height - edge('Top') - edge('Bottom'));
    const placeholder = el.localName !== 'select' && !el.value;
    addText(el, [inner], placeholder ? getComputedStyle(el, '::placeholder').color : s.color,
      `"${words(text)}" in ${el.localName}`, true);
  }

  const controls = 'a[href], button, input:not([type=hidden]), select, textarea, summary, [role=button], [role=link], [role=tab], [role=checkbox], [role=switch]';
  const small = (r) => r.width < 43.5 || r.height < 43.5;
  for (const el of document.querySelectorAll(controls)) {
    if (!reachable(el)) continue;
    const labels = [...(el.labels ?? [])].filter(shown);
    // A hidden checkbox whose label is the thing to tap counts as its label.
    const own = shown(el) && !forReadersOnly(el);
    if (!own && labels.length === 0) continue;
    const boxes = [...(own ? [el] : []), ...labels].map((e) => [e, e.getBoundingClientRect()]);
    const at = place(el.parentElement, boxes[0][1]);
    if (at.wholly) continue;
    if (at.cut) clipped.push(name(el));
    const inSentence = el.localName === 'a' && getComputedStyle(el).display === 'inline' &&
      [...el.parentElement.childNodes].some((n) => n !== el && n.nodeType === 3 && n.data.trim());
    if (!inSentence && boxes.every(([, r]) => small(r))) {
      const r = boxes[0][1];
      targets.push(`${name(el)} is ${Math.round(r.width)} by ${Math.round(r.height)}`);
    }
  }

  return { wide: document.documentElement.scrollWidth, texts, clipped, targets, inputs, scrolled };
}

// The page as it rests: what moves once is at its end, what always moves at its start.
function rest() {
  for (const animation of document.getAnimations()) {
    try { animation.finish(); } catch { animation.pause(); animation.currentTime = 0; }
  }
}

// Letters in the colour FILL, so that pictures with them and without show where they are.
function paintLetters(fill) {
  const sheet = (window.__lookSheet ??= new CSSStyleSheet());
  sheet.replaceSync(fill === null ? '' :
    `*, *::before, *::after, *::placeholder { -webkit-text-fill-color: ${fill} !important;
       text-shadow: none !important; text-decoration-color: transparent !important;
       caret-color: transparent !important; transition: none !important; }
     svg text, svg tspan { fill: ${fill} !important; }`);
  if (!document.adoptedStyleSheets.includes(sheet))
    document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
  // No wait is needed: a picture is of the next frame.
}

async function loaded() {
  await document.fonts.ready;
  // A picture that waits for the reader to come near would be waited for in vain.
  for (const image of document.images) image.loading = 'eager';
  const wait = [...document.images].filter((i) => !i.complete)
    .map((i) => new Promise((done) => (i.onload = i.onerror = done)));
  await Promise.race([Promise.all(wait), new Promise((done) => setTimeout(done, 3000))]);
}

// ---------------------------------------------------------------------------
// Pixels.

// The pixels of an 8-bit PNG as Chromium writes it: {width, channels, data}.
function decode(png) {
  let at = 8, width, height, channels;
  const parts = [];
  while (at < png.length) {
    const length = png.readUInt32BE(at);
    const type = png.toString('latin1', at + 4, at + 8);
    const chunk = png.subarray(at + 8, at + 8 + length);
    if (type === 'IHDR') {
      [width, height] = [chunk.readUInt32BE(0), chunk.readUInt32BE(4)];
      if (chunk[8] !== 8 || ![2, 6].includes(chunk[9]) || chunk[12] !== 0) throw new Error('a PNG of a kind I cannot read');
      channels = chunk[9] === 6 ? 4 : 3;
    } else if (type === 'IDAT') parts.push(chunk);
    at += length + 12;
  }
  const raw = inflateSync(Buffer.concat(parts));
  const stride = width * channels;
  const data = new Uint8Array(stride * height);
  // A loop for each filter: one that asks for each byte is many times slower.
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const to = y * stride, up = to - stride;
    data.set(raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1)), to);
    if (filter === 1) {
      for (let x = to + channels; x < to + stride; x++) data[x] += data[x - channels];
    } else if (filter === 2 && y > 0) {
      for (let x = 0; x < stride; x++) data[to + x] += data[up + x];
    } else if (filter === 3) {
      for (let x = 0; x < stride; x++)
        data[to + x] += ((x >= channels ? data[to + x - channels] : 0) + (y > 0 ? data[up + x] : 0)) >> 1;
    } else if (filter === 4) {
      for (let x = 0; x < stride; x++) {
        const a = x >= channels ? data[to + x - channels] : 0;
        const b = y > 0 ? data[up + x] : 0;
        const c = x >= channels && y > 0 ? data[up + x - channels] : 0;
        const pa = Math.abs(b - c), pb = Math.abs(a - c), pc = Math.abs(a + b - c - c);
        data[to + x] += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
    }
  }
  return { width, height, channels, data };
}

const linear = Array.from({ length: 256 }, (_, v) => (v <= 10 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
const luminance = (r, g, b) => 0.2126 * linear[r] + 0.7152 * linear[g] + 0.0722 * linear[b];

// Letters are painted in this colour to find them, and in the second where the first lies too
// near what is behind them.
const INKS = [[255, 0, 255], [0, 255, 0]];
const far = (data, i, ink) => Math.max(Math.abs(data[i] - ink[0]), Math.abs(data[i + 1] - ink[1]), Math.abs(data[i + 2] - ink[2]));
const nearFirstInk = (bare, i) => far(bare.data, i, INKS[0]) < 128;

function pixels(text, { width, height, channels }, each) {
  text.boxes.forEach(([left, top, right, bottom], line) => {
    for (let y = top; y < Math.min(bottom, height); y++)
      for (let x = left; x < Math.min(right, width); x++) each((y * width + x) * channels, line, x - left);
  });
}

// The contrast of TEXT: where painting the letters changes a pixel by half or more there is a
// letter, and the picture without letters says what lies behind it there. Each stretch of a line,
// three letters' height wide, counts for itself, so that one bad place is not lost in a long text.
// The worst twentieth of a stretch is left out, so that one stray pixel says nothing. HIDDEN is
// true when no letter can be seen, or none in a stretch that no blank between words explains.
function contrast(text, bare, first, second) {
  const all = [], stretches = new Map();
  const inked = text.boxes.map(([left, , right]) => new Uint8Array(Math.max(0, right - left)));
  pixels(text, bare, (i, line, x) => {
    const which = nearFirstInk(bare, i) ? 1 : 0;
    const painted = which ? second : first;
    const whole = far(bare.data, i, INKS[which]) * text.opacity;
    const change = Math.max(Math.abs(painted.data[i] - bare.data[i]), Math.abs(painted.data[i + 1] - bare.data[i + 1]),
      Math.abs(painted.data[i + 2] - bare.data[i + 2]));
    if (change * 2 < whole) return;
    inked[line][x] = 1;
    const behind = [bare.data[i], bare.data[i + 1], bare.data[i + 2]];
    const front = behind.map((b, c) => Math.round(text.colour[c] * text.alpha + b * (1 - text.alpha)));
    const one = luminance(...front), two = luminance(...behind);
    const ratio = (Math.max(one, two) + 0.05) / (Math.min(one, two) + 0.05);
    all.push(ratio);
    const stretch = line * 10000 + Math.floor(x / (3 * text.size));
    if (!stretches.has(stretch)) stretches.set(stretch, []);
    stretches.get(stretch).push(ratio);
  });
  const worst = (ratios) => ratios.sort((a, b) => a - b)[Math.floor(ratios.length / 20)];
  const ratios = [...stretches.values()].filter((ratios) => ratios.length >= 20).map(worst);
  const gap = Math.max(0, ...inked.map(widestGap));
  return { ratio: Math.min(worst(all), ...ratios), hidden: all.length === 0 || (!text.inField && gap > 2 * text.size) };
}

function widestGap(columns) {
  let widest = 0, from = 0;
  for (let x = 0; x <= columns.length; x++) if (x === columns.length || columns[x]) { widest = Math.max(widest, x - from); from = x + 1; }
  return widest;
}

function sameWhereTheTextIs(texts, one, two) {
  if (two.width !== one.width || two.height !== one.height) return false;
  return texts.every((text) => {
    let same = true;
    pixels(text, one, (i) => { if (one.data[i] !== two.data[i] || one.data[i + 1] !== two.data[i + 1] || one.data[i + 2] !== two.data[i + 2]) same = false; });
    return same;
  });
}

// The pictures that judging the letters needs: without them, and with them painted.
async function inkPictures(page, texts) {
  const shot = async (fill) => {
    await call(page, paintLetters, fill);
    return decode(await within(30000, 'a picture', screenshot(page)));
  };
  const bare = await shot('transparent');
  const first = await shot('rgb(255, 0, 255)');
  let needed = false;
  for (const text of texts) if (!needed) pixels(text, bare, (i) => (needed ||= nearFirstInk(bare, i)));
  const second = needed ? await shot('rgb(0, 255, 0)') : first;
  await call(page, paintLetters, null);
  return [bare, first, second];
}

// ---------------------------------------------------------------------------
// Looking.

const problems = new Map();      // "kind: address: what" -> Set of the variants it happens in
const notes = new Set();
let pictures = 0;

function report(kind, address, what, variant) {
  const key = `${kind}\u0000${address}\u0000${what}`;
  if (!problems.has(key)) problems.set(key, []);
  if (variant) problems.get(key).push(variant);
}

const plain = (address) => address.replace(/^https?:\/\//, '').replace(/[^A-Za-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 150) || 'start';
// The name of an address in its pictures' files; another address never has the same.
const slugs = new Map();
function slug(address) {
  if (!slugs.has(address)) {
    const taken = [...slugs.values()], name = plain(address);
    let free = name;
    for (let n = 2; taken.includes(free); n++) free = `${name}-${n}`;
    slugs.set(address, free);
  }
  return slugs.get(address);
}

async function screenshot(page) {
  const { data } = await page.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true });
  return Buffer.from(data, 'base64');
}

// What EXPRESSION gives in the page. (The driver's own `ev` gives undefined when it fails there.)
class FailedInPage extends Error {}
async function evaluate(page, expression) {
  const { result, exceptionDetails: failed } =
    await page.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (failed) throw new FailedInPage((failed.exception?.description ?? failed.text).split('\n')[0]);
  return result.value;
}

const call = (page, fn, ...args) => evaluate(page, `(${fn})(${args.map((a) => JSON.stringify(a)).join(',')})`);

// Watch what the page says and asks for, from the events since the last look.
function listen(cdp, address, variant, origin) {
  for (const { method, params } of cdp.events.splice(0)) {
    if (method === 'Runtime.exceptionThrown')
      report('console', address, (params.exceptionDetails.exception?.description ?? params.exceptionDetails.text).split('\n')[0], variant);
    else if (method === 'Runtime.consoleAPICalled' && (params.type === 'error' || params.type === 'assert'))
      report('console', address, params.args.map((a) => a.value ?? a.description).join(' ').slice(0, 200), variant);
    else if (method === 'Log.entryAdded' && params.entry.level === 'error' && params.entry.source !== 'javascript')
      report('console', address, `${params.entry.text} ${params.entry.url ?? ''}`.trim(), variant);
    else if (method === 'Network.requestWillBeSent' || method === 'Network.webSocketCreated') {
      const url = new URL(params.request?.url ?? params.url);
      if (/^(https?|wss?):$/.test(url.protocol) && url.host !== new URL(origin).host)
        report('other site', address, url.href, variant);
    }
  }
}

// What is wrong with the letters of TEXTS, as [kind, what], by the three pictures SHOTS.
function judge(texts, shots, { piece, top, height, full }) {
  const found = [];
  for (const text of texts) {
    // In the overlap of two pieces a text is judged in the first.
    if (piece && text.boxes.every((box) => box[3] <= 100)) continue;
    if (top + height < full && text.boxes.every((box) => box[1] >= height - 100)) continue;
    const { ratio, hidden } = contrast(text, ...shots);
    const least = text.large ? 3 : 4.5;
    if (hidden && text.alpha > 0.05)
      found.push(['unseen', `${text.label} has something lying over it, or no letters on the screen`]);
    if (ratio < least - 0.005) found.push(['contrast', `${text.label} has ${ratio.toFixed(1)} to 1, under ${least}`]);
  }
  return found;
}

async function look(cdp, argument, lang) {
  const [path, ...clicks] = argument.split('::');
  const url = new URL(path, options.base).href;
  const page = await openPage(cdp, { width: widths[0], height: HEIGHT });
  try {
    cdp.events.length = 0;
    for (const domain of ['Network', 'Log']) await page.send(`${domain}.enable`);
    await page.send('Network.setCookie', { name: options.cookie, value: lang, url });
    const signedIn = cookies.length > 0 && new URL(url).origin === new URL(options.base).origin;
    for (const [name, value] of signedIn ? cookies : []) {
      const { success } = await page.send('Network.setCookie', { name, value, url, path: '/', httpOnly: true });
      if (!success) giveUp(`the browser refused the cookie ${name}`);
    }
    const metrics = (width, height) =>
      page.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: width < 600 });
    await metrics(widths[0], HEIGHT);

    const { errorText } = await within(30000, 'opening the page', page.send('Page.navigate', { url }));
    if (errorText) giveUp(`${url} cannot be opened: ${errorText}`);
    for (let i = 0; !cdp.events.some((e) => e.method === 'Page.loadEventFired'); i++) {
      if (i === 400) giveUp(`${url} did not finish loading in 20 s`);
      await sleep(50);
    }
    const answer = cdp.events.find((e) => e.method === 'Network.responseReceived' && e.params.type === 'Document');
    if (answer && answer.params.response.status >= 400)
      report('open', argument, `the answer is ${answer.params.response.status}`, `${lang}`);
    await within(30000, 'loading', call(page, loaded));
    await sleep(300);
    const place = await evaluate(page, 'location.origin + location.pathname');
    if (signedIn && place !== new URL(url).origin + new URL(url).pathname)
      report('open', argument, `it led to ${new URL(place).pathname} instead: has the session ended, or may this person not see it?`, lang);
    for (const selector of clicks) {
      const found = await evaluate(page, `(() => { const all = [...document.querySelectorAll(${JSON.stringify(selector)})];
        const el = all.find((e) => e.checkVisibility()); el?.click(); return !!el; })()`);
      if (!found) report('open', argument, `nothing to click matches ${selector}`, lang);
      await sleep(300);
    }

    for (const width of widths) {
      // What the pieces of the page showed with motion, and what was found in their text.
      const seen = [];
      for (const motion of ['', 'reduce']) {
        const variant = { lang, width, motion };
        await page.send('Emulation.setEmulatedMedia',
          { features: [{ name: 'prefers-reduced-motion', value: motion || 'no-preference' }] });
        await metrics(width, HEIGHT);
        await sleep(50);
        // An open sheet is seen as on a phone: on a tall screen all of it would fit.
        const fullHeight = `document.querySelector('dialog:modal') ? ${HEIGHT} : document.documentElement.scrollHeight`;
        let full = await evaluate(page, fullHeight);
        const height = Math.min(Math.max(HEIGHT, full), TALLEST);
        await metrics(width, height);
        await within(30000, 'loading', call(page, loaded));
        // A part as tall as the screen (100vh) has grown with it.
        full = await evaluate(page, fullHeight);

        // A page taller than TALLEST is looked at in pieces that overlap.
        for (let top = 0, piece = 0; piece === 0 || top + 200 < full; top += height - 200, piece++) {
          await evaluate(page, `window.scrollTo(0, ${top})`);
          await call(page, rest);
          await within(30000, 'measuring', call(page, paintLetters, null));
          const found = await call(page, measure, width);
          const number = piece ? `.${piece + 1}` : '';
          const picture = await within(30000, 'a picture', screenshot(page));
          writeFileSync(join(options.out, `${slug(argument)}.${lang}.${width}${motion && '.reduce'}${number}.png`), picture);
          pictures++;

          // With reduced motion a page mostly shows its text as before: then the verdicts are the same.
          const texts = JSON.stringify(found.texts);
          const decoded = decode(picture);
          let verdicts = seen[piece]?.texts === texts && sameWhereTheTextIs(found.texts, seen[piece].pixels, decoded)
            ? seen[piece].verdicts : null;
          if (!verdicts) {
            verdicts = judge(found.texts, await inkPictures(page, found.texts), { piece, top, height, full });
            seen[piece] = { texts, pixels: decoded, verdicts };
          }

          if (found.wide > width) report('overflow', argument, `the page is ${found.wide} px wide`, variant);
          for (const what of found.clipped) report('clipped', argument, what, variant);
          for (const what of found.targets) report('target', argument, what, variant);
          for (const what of found.inputs) report('input', argument, what, variant);
          for (const [kind, what] of verdicts) report(kind, argument, what, variant);
          if (found.scrolled) notes.add(`${argument} at ${width}: ${found.scrolled} texts in a scrolling box were not judged`);
          listen(cdp, argument, variant, url);
        }
      }
    }
  } catch (error) {
    if (!(error instanceof FailedInPage)) throw error;
    report('open', argument, `it cannot be looked at: ${error.message}`, lang);
  } finally {
    await page.close();
  }
}

// The variants of a problem in few words: what they all share, and nothing when it is all.
function where(variants) {
  if (variants.length === 0 || typeof variants[0] === 'string') return [...new Set(variants)].sort().join(' ');
  const order = { width: widths, lang: langs, motion: ['', 'reduce'] };
  const set = (key) => [...new Set(variants.map((v) => v[key]))].sort((a, b) => order[key].indexOf(a) - order[key].indexOf(b));
  const motions = set('motion');
  const parts = [set('width').join(' '), set('lang').join(' '),
    motions.length === 2 ? '' : motions[0] ? 'reduced motion' : 'with motion'];
  return parts.filter(Boolean).join('; ');
}

mkdirSync(options.out, { recursive: true });
// Only the pictures of an earlier look, so that none of them is taken for one of this.
for (const file of readdirSync(options.out))
  if (/\.(en|id)\.\d+(\.reduce)?(\.\d+)?\.png$/.test(file) || file === 'report.txt') rmSync(join(options.out, file));

const work = addresses.flatMap((argument) => langs.map((lang) => [argument, lang]));
await Promise.all(Array.from({ length: Math.min(jobs, work.length) }, async () => {
  const cdp = await startBrowser();
  for (let next = work.shift(); next; next = work.shift()) await look(cdp, ...next);
}));

const lines = [...problems].map(([key, variants]) => {
  const [kind, address, what] = key.split('\u0000');
  const places = where(variants);
  return `${kind}: ${address}${places && ` [${places}]`}: ${what}`;
}).sort();
const summary = `look: ${lines.length ? `${lines.length} problems` : 'no problems'}, ${pictures} pictures in ${options.out}`;
const text = [...lines, ...[...notes].sort().map((note) => `note: ${note}`), summary, ''].join('\n');
writeFileSync(join(options.out, 'report.txt'), text);
process.stdout.write(text, () => process.exit(lines.length ? 1 : 0));
