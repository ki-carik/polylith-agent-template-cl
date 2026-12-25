// Tests of cdp.mjs with a stand-in for the browser: `node --test scripts/browser/cdp-test.mjs`.
import test from 'node:test';
import assert from 'node:assert/strict';
import { connect, openPage } from './cdp.mjs';

// `answer(message, socket)` returns the result, or { error }, or undefined for no answer at all.
const browser = (answer) => {
  globalThis.WebSocket = class {
    constructor(url) {
      this.url = url;
      queueMicrotask(() => (url.includes('gone') ? this.fail() : this.onopen?.({})));
    }
    fail() { this.onerror?.({ message: 'refused' }); this.onclose?.({ code: 1006 }); }
    send(text) {
      const message = JSON.parse(text);
      const result = answer(message, this);
      if (result === undefined) return;
      queueMicrotask(() => this.onmessage({ data: JSON.stringify(
        result.error ? { id: message.id, error: result.error } : { id: message.id, result }) }));
    }
  };
};
const soon = (promise) => Promise.race([promise,
  new Promise((_, reject) => setTimeout(() => reject(new Error('still waiting')), 500))]);
const page = (evaluated) => async () => {
  browser((m) => m.method === 'Runtime.evaluate' ? evaluated
    : { browserContextId: 'c', targetId: 't', sessionId: 's' });
  return openPage(await connect('ws://here'));
};

test('ev gives the value of a script', async () => {
  const p = await page({ result: { type: 'number', value: 3 } })();
  assert.equal(await p.ev('1 + 2'), 3);
});

test('ev throws when the script does', async () => {
  const p = await page({ result: { type: 'object' }, exceptionDetails: {
    text: 'Uncaught', exception: { description: 'TypeError: x is not a function\n    at <anonymous>:1:1' } } })();
  await assert.rejects(soon(p.ev('x()')), /TypeError: x is not a function[^]*x\(\)/);
});

test('ev throws when the script throws something that is no error', async () => {
  const p = await page({ result: { type: 'number', value: 1 }, exceptionDetails: {
    text: 'Uncaught', exception: { type: 'number', value: 1 } } })();
  await assert.rejects(soon(p.ev('(() => { throw 1 })()')), /Uncaught 1/);
});

// A page of these elements on a screen 360 wide, whose scripts run here. A phone's browser widens
// innerWidth to what is on the page. Drawings (SVG) have no innerText.
const drawn = (elements, innerWidth = 360) => async () => {
  const run = new Function('document', 'innerWidth', 'expr', 'return eval(expr)');
  browser((m) => m.method === 'Runtime.evaluate'
    ? { result: { value: run({ querySelectorAll: () => elements, documentElement: { clientWidth: 360 } }, innerWidth, m.params.expression) } }
    : { browserContextId: 'c', targetId: 't', sessionId: 's' });
  return openPage(await connect('ws://here'));
};
const element = (width, text) => ({ ...text, scrollWidth: width, clientWidth: width, matches: () => false, scrollIntoView() {},
  getClientRects: () => [1], getBoundingClientRect: () => ({ x: 0, y: 0, left: 0, right: width, width, height: 20 }) });

test('layoutProblems looks at drawings too', async () => {
  const p = await drawn([element(500, { textContent: ' A  chart ' }), element(500, { textContent: '' }),
    element(500, { innerText: 'Seen', textContent: 'Seen and hidden' }), element(20, { textContent: 'fits' })])();
  assert.deepEqual((await p.layoutProblems('header *')).map((x) => x.text), ['A chart', '', 'Seen']);
});

test('layoutProblems reports what is wider than the screen, also when the page grew with it', async () => {
  const p = await drawn([element(500, { innerText: 'Wide' }), element(360, { innerText: 'Fits' })], 500)();
  assert.deepEqual((await p.layoutProblems('p')).map((x) => [x.text, x.offscreen]), [['Wide', true]]);
});

test('clickText finds the text of a drawing, and what comes after one', async () => {
  const p = await drawn([element(20, { textContent: '' }), element(30, { textContent: 'Go' }), element(40, { innerText: 'Stop' })])();
  await p.clickText('*', '^go$');
  await p.clickText('*', '^stop$');
  await assert.rejects(p.clickText('*', 'nowhere'), /no \* matching/);
});

test('connect fails when no browser is there', async () => {
  browser(() => ({}));
  await assert.rejects(soon(connect('ws://gone')), /ws:\/\/gone/);
});

test('what was asked fails when the browser goes away, and what is asked later', async () => {
  let socket;
  browser((m, s) => { socket = s; });
  const cdp = await connect('ws://here');
  const asked = cdp.send('Page.enable');
  socket.fail();
  await assert.rejects(soon(asked), /Page\.enable[^]*gone/);
  await assert.rejects(soon(cdp.send('Page.navigate')), /Page\.navigate[^]*gone/);
});
