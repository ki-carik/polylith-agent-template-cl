// Minimal Chrome DevTools Protocol driver for headless UI checks (Node 22+, no
// dependencies: uses the global WebSocket). See docs/browser-testing.md.
//
//   import { connect, openPage, sleep } from './cdp.mjs';
//   const cdp = await connect(process.argv[2]);           // ws://127.0.0.1:<port><path>
//   const p = await openPage(cdp, { width: 390, height: 844 });
//   await p.goto('http://localhost:3000/');
//   console.log(await p.ev('document.title'));
//   await p.shot('/path/to/shot.png');
//   await p.close();                                      // before you open many more
//   process.exit(0);

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Fails when no browser is at `wsUrl`. When it goes away later, all that waits for it fails.
export async function connect(wsUrl) {
  const ws = new WebSocket(wsUrl);
  let id = 0;
  let gone = false;
  const pending = new Map();
  const events = [];
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) {
      const p = pending.get(d.id);
      pending.delete(d.id);
      d.error ? p.rej(new Error(JSON.stringify(d.error))) : p.res(d.result);
    } else if (d.method) events.push(d);
  };
  await new Promise((res, rej) => {
    ws.onopen = res;
    ws.onerror = ws.onclose = () => {
      gone = true;
      rej(new Error(`no browser at ${wsUrl}`));
      for (const p of pending.values()) p.rej(new Error(`${p.method}: the browser is gone`));
      pending.clear();
    };
  });
  const send = (method, params = {}, sessionId) =>
    new Promise((res, rej) => {
      if (gone) return rej(new Error(`${method}: the browser is gone`));
      const msgId = ++id;
      pending.set(msgId, { res, rej, method });
      ws.send(JSON.stringify({ id: msgId, method, params, ...(sessionId ? { sessionId } : {}) }));
    });
  return { send, events };
}

// One isolated browser context per page = one independent player/user. Call `close()` when
// you are done with it: pages that stay open go on drawing, so each new one gets slower, and
// with heavy animations new pages and screenshots can hang.
// `isolated: false` opens the page in the profile of the browser instead, where pages share
// cookies and storage. A browser installs apps only from there, not from a private window.
export async function openPage(cdp, { width = 390, height = 844, mobile = true, touch = true, initScript, isolated = true } = {}) {
  const { send, events } = cdp;
  const { browserContextId } = isolated ? await send('Target.createBrowserContext') : {};
  const { targetId } = await send('Target.createTarget', { url: 'about:blank', ...(isolated ? { browserContextId } : {}) });
  const { sessionId: s } = await send('Target.attachToTarget', { targetId, flatten: true });
  const call = (m, p) => send(m, p, s);
  await call('Page.enable');
  await call('Runtime.enable');
  await call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 2, mobile });
  if (touch) await call('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
  // Runs before any page script: wrap browser APIs here (e.g. count AudioContext nodes).
  if (initScript) await call('Page.addScriptToEvaluateOnNewDocument', { source: initScript });

  // The value of a script, a promise's too. Throws when the script does: it is not `undefined`.
  const ev = async (expr) => {
    const { result, exceptionDetails: e } =
      await call('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
    if (e) {
      const what = e.exception?.description ?? `${e.text} ${JSON.stringify(e.exception?.value) ?? ''}`;
      throw new Error(`${what}\n  in the page's script: ${expr.trim().slice(0, 200)}`);
    }
    return result.value;
  };
  // Trusted input events count as a user gesture (needed to unlock audio, etc.).
  const click = async (x, y) => {
    for (const type of ['mousePressed', 'mouseReleased'])
      await call('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
  };
  const tap = async (x, y) => {
    await call('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
    await call('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  };
  // Drawings (SVG) have no innerText, so their textContent counts, here and in layoutProblems.
  // Click the first element matching `selector` whose text matches `textRe` (scrolls it into view).
  const clickText = async (selector, textRe) => {
    const r = await ev(`(() => { const re = new RegExp(${JSON.stringify(textRe)}, 'i');
      const el = [...document.querySelectorAll(${JSON.stringify(selector)})]
        .find(e => re.test((e.innerText ?? e.textContent).replace(/\\s+/g, ' ')));
      if (!el) return null; el.scrollIntoView({ block: 'center' });
      const b = el.getBoundingClientRect(); return { x: b.x + b.width / 2, y: b.y + b.height / 2 }; })()`);
    if (!r) throw new Error(`no ${selector} matching /${textRe}/`);
    await click(r.x, r.y);
  };
  const goto = async (url, settleMs = 3000) => {
    await call('Page.navigate', { url });
    await sleep(settleMs);
  };
  const shot = async (file, clip) => {
    const { data } = await call('Page.captureScreenshot', { format: 'png', ...(clip ? { clip: { ...clip, scale: 1 } } : {}) });
    (await import('node:fs')).writeFileSync(file, Buffer.from(data, 'base64'));
  };
  // Elements under `selector` that are clipped, overflow the viewport, or are below 44x44.
  const layoutProblems = (selector) =>
    ev(`(() => [...document.querySelectorAll(${JSON.stringify(selector)})].map(e => {
      if (e.getClientRects().length === 0) return null; // hidden (display: none): not laid out
      const r = e.getBoundingClientRect();
      return { text: (e.innerText ?? e.textContent).replace(/\\s+/g, ' ').trim().slice(0, 40), w: Math.round(r.width), h: Math.round(r.height),
        clipped: e.scrollWidth > e.clientWidth + 1, offscreen: r.right > document.documentElement.clientWidth + 0.5 || r.left < -0.5,
        small: (e.matches('button, a, input, [role=button]') && (r.width < 44 || r.height < 44)) };
    }).filter(x => x && (x.clipped || x.offscreen || x.small)))()`);
  const consoleErrors = () =>
    events
      .filter((e) => e.sessionId === s || !e.sessionId)
      .filter((e) => e.method === 'Runtime.exceptionThrown' ||
        (e.method === 'Runtime.consoleAPICalled' && e.params.type === 'error'))
      .map((e) => e.params.exceptionDetails?.exception?.description || e.params.exceptionDetails?.text ||
        e.params.args?.map((a) => a.value ?? a.description).join(' '));
  // Closes the page and, when isolated, forgets its cookies and storage. `consoleErrors()` still works.
  const close = () => isolated ? send('Target.disposeBrowserContext', { browserContextId })
    : send('Target.closeTarget', { targetId });
  return { send: call, ev, click, tap, clickText, goto, shot, layoutProblems, consoleErrors, close };
}

// Wrap AudioContext before page scripts run, to measure output level (dBFS) later
// with `await p.ev('window.__level(3000)')`. Pass as openPage({ initScript: AUDIO_PROBE }).
export const AUDIO_PROBE = `(() => {
  const A = window.AudioContext; if (!A) return; const log = window.__audio = { ctxs: [] };
  function Wrapped(...a) { const c = new A(...a); log.ctxs.push(c); return c; }
  Wrapped.prototype = A.prototype; window.AudioContext = Wrapped;
  const oc = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (dest, ...rest) {
    if (dest instanceof AudioDestinationNode) { const c = dest.context;
      if (!c.__an) { c.__an = c.createAnalyser(); c.__an.fftSize = 2048; } oc.call(this, c.__an); }
    return oc.call(this, dest, ...rest); };
  window.__level = async (ms) => { const c = log.ctxs[0]; if (!c || !c.__an) return null;
    const buf = new Float32Array(2048); let peak = 0, sum = 0, n = 0; const end = performance.now() + ms;
    while (performance.now() < end) { c.__an.getFloatTimeDomainData(buf);
      for (const v of buf) { peak = Math.max(peak, Math.abs(v)); sum += v * v; n++; }
      await new Promise(r => setTimeout(r, 40)); }
    return { state: c.state, peakDb: +(20 * Math.log10(peak || 1e-9)).toFixed(1), rmsDb: +(10 * Math.log10(sum / n || 1e-18)).toFixed(1) }; };
})();`;
