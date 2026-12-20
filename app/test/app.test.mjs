import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer, quote } from '../server.mjs';

test('prices are calculated on the server in integer paise', () => { const q = quote([{ id: 'notebook', quantity: 2, price: 1 }]); assert.equal(q.subtotal, 99800); assert.equal(q.shipping, 9900); assert.equal(q.total, 109700); });
test('free shipping at the stated threshold', () => { const q = quote([{ id: 'keyboard', quantity: 1 }]); assert.equal(q.shipping, 0); assert.equal(q.total, 329900); });
test('rejects invalid baskets and manipulated quantities', () => { for (const items of [null, [], [{ id: 'missing', quantity: 1 }], [{ id: 'bottle', quantity: 0 }], [{ id: 'bottle', quantity: 1.5 }], [{ id: 'bottle', quantity: 11 }], [{ id: 'bottle', quantity: '1' }], [{ id: 'bottle', quantity: 1 }, { id: 'bottle', quantity: 1 }]]) assert.throws(() => quote(items)); });
test('HTTP API, content security headers, input errors, and static routing', async t => {
  const server = createServer({ version: 'test-release', ready: 'true' }); await new Promise(resolve => server.listen(0, '127.0.0.1', resolve)); t.after(() => new Promise(resolve => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  const info = await (await fetch(`${base}/api/info`)).json(); assert.equal(info.version, 'test-release');
  assert.equal((await fetch(`${base}/ready`)).status, 200);
  const page = await fetch(base); assert.equal(page.status, 200); assert.match(page.headers.get('content-security-policy'), /frame-ancestors 'none'/); assert.match(await page.text(), /CloudCart|cloudcart/);
  assert.equal((await fetch(`${base}/server.mjs`)).status, 404);
  const post = body => fetch(`${base}/api/quote`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body });
  assert.equal((await post('{broken')).status, 400);
  assert.equal((await post('null')).status, 400);
  assert.equal((await post('x'.repeat(17000))).status, 413);
  const result = await post(JSON.stringify({ items: [{ id: 'lamp', quantity: 1 }] })); assert.equal(result.status, 200); assert.equal((await result.json()).total, 159800);
});
test('readiness failure is independent of liveness', async t => { const s = createServer({ ready: 'false' }); await new Promise(r => s.listen(0, '127.0.0.1', r)); t.after(() => new Promise(r => s.close(r))); const base = `http://127.0.0.1:${s.address().port}`; assert.equal((await fetch(`${base}/ready`)).status, 503); assert.equal((await fetch(`${base}/health`)).status, 200); });
