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
