import test from 'node:test';
import assert from 'node:assert/strict';
import { Readable } from 'node:stream';
import { randomUUID } from 'node:crypto';
import { donationHTTP, donationFetch, stripeVerifier, DonationStore } from '../server/donations.mjs';
import { productionStore } from '../server/redis-store.mjs';

const secret = 'whsec_unit_test_only';
const env = { STRIPE_DONATION_WEBHOOK_SECRET: secret, STRIPE_DONATION_PAYMENT_LINK: 'plink_live',
  STRIPE_DONATION_TEST_WEBHOOK_SECRET: 'whsec_sandbox_unit_test', STRIPE_DONATION_TEST_PAYMENT_LINK: 'plink_test' };
function event(overrides = {}, session = {}) {
  return { id: 'evt_example', type: 'checkout.session.completed', created: 1800000000, livemode: true,
    data: { object: { id: 'cs_live_example', livemode: true, mode: 'payment', payment_link: 'plink_live',
      payment_status: 'paid', amount_total: 500, currency: 'usd', payment_intent: 'pi_example',
      customer_details: { email: 'private@example.com' }, ...session } }, ...overrides };
}
async function request(payload = event(), options = {}) {
  const records = [];
  const text = typeof payload === 'string' ? payload : JSON.stringify(payload);
  const signature = stripeVerifier.webhooks.generateTestHeaderString({ payload: text,
    secret: options.secret || secret, ...(options.timestamp ? { timestamp: options.timestamp } : {}) });
  const req = Readable.from([Buffer.from(text)]);
  req.method = options.method || 'POST';
  req.headers = { 'stripe-signature': options.signature ?? signature, ...options.headers };
  if (options.parsed) req.body = payload;
  const headers = {};
  let response;
  const res = { setHeader: (key, value) => { headers[key] = value; }, end: body => { response = JSON.parse(body); } };
  await donationHTTP({ env: options.env || env, storeFactory: () => ({ record: async record => {
    if (options.storageFails) throw new Error('Unavailable');
    records.push(record);
  } }) })(req, res);
  return { status: res.statusCode, response, records, headers };
}
test('a verified paid donation persists a minimal record without donor PII', async () => {
  const r = await request();
  assert.equal(r.status, 200); assert.equal(r.records[0].status, 'paid');
  assert.equal(r.records[0].amount, 500); assert.equal(r.headers['Cache-Control'], 'no-store');
  assert(!JSON.stringify(r.records).includes('private@example.com'));
});
test('Vercel Web Standard adapter preserves whitespace and signed raw request bytes', async () => {
  const records = [];
  const handler = donationFetch({ env, storeFactory: () => ({ record: async record => records.push(record) }) });
  const body = JSON.stringify(event(), null, 2) + '\n';
  const signature = stripeVerifier.webhooks.generateTestHeaderString({ payload: body, secret });
  const req = new Request('https://example.com/api/stripe-webhook', { method: 'POST', body,
    headers: { 'Content-Type': 'application/json', 'Stripe-Signature': signature } });
  const res = await handler(req);
  assert.equal(res.status, 200); assert.equal(records[0].status, 'paid');
  const changed = await handler(new Request(req.url, { method: 'POST', body: body.trim(),
    headers: { 'Stripe-Signature': signature } }));
  assert.equal(changed.status, 400); assert.equal(records.length, 1);
});
test('invalid signatures, stale signatures and parsed bodies never reach storage', async () => {
  for (const options of [{ signature: 't=1,v1=bad' }, { secret: 'wrong' }, { timestamp: 1 }, { parsed: true }]) {
    const r = await request(event(), options);
    assert.equal(r.status, 400); assert.equal(r.records.length, 0);
  }
});
test('unpaid completion remains pending; asynchronous success and failure are distinct', async () => {
  const pending = await request(event({}, { payment_status: 'unpaid' }));
  const paid = await request(event({ type: 'checkout.session.async_payment_succeeded' }));
  const failed = await request(event({ type: 'checkout.session.async_payment_failed' }, { payment_status: 'unpaid' }));
  assert.equal(pending.records[0].status, 'pending');
  assert.equal(paid.records[0].status, 'paid');
  assert.equal(failed.records[0].status, 'failed');
});
test('wrong link, subscription, unsupported event and mode mismatch are ignored', async () => {
  for (const payload of [event({}, { payment_link: 'plink_other' }), event({}, { mode: 'subscription' }),
    event({ type: 'customer.created' }), event({ livemode: false }, { livemode: false })]) {
    const r = await request(payload);
    assert.equal(r.status, 200); assert.equal(r.response.ignored, true); assert.equal(r.records.length, 0);
  }
});
test('sandbox requires its own signature and configured link', async () => {
  const payload = event({ livemode: false }, { livemode: false, payment_link: 'plink_test', id: 'cs_test_example' });
  const r = await request(payload, { secret: env.STRIPE_DONATION_TEST_WEBHOOK_SECRET });
  assert.equal(r.status, 200); assert.equal(r.records[0].livemode, false);
});
test('durable storage failure requests a Stripe retry instead of losing the payment', async () => {
  const r = await request(event(), { storageFails: true });
  assert.equal(r.status, 503); assert.equal(r.response.error, 'storage_unavailable');
});
test('wrong method, missing config and excessive bodies fail closed', async () => {
  assert.equal((await request(event(), { method: 'GET' })).status, 405);
  assert.equal((await request(event(), { env: {} })).status, 503);
  assert.equal((await request('x'.repeat(262145))).status, 413);
});
test('invalid amount, currency or event identifiers do not create receipts', async () => {
  for (const payload of [event({}, { amount_total: -1 }), event({}, { amount_total: 0 }),
    event({}, { currency: 'invalid' }), event({ id: 'invalid' })]) {
    const r = await request(payload); assert.equal(r.status, 400); assert.equal(r.records.length, 0);
  }
});
test('Stripe-localized currency keeps the actual charged amount', async () => {
  const r = await request(event({}, { amount_total: 750, currency: 'jpy' }));
  assert.equal(r.status, 200); assert.equal(r.records[0].currency, 'jpy'); assert.equal(r.records[0].amount, 750);
});

test('real Redis atomically deduplicates concurrent deliveries and preserves paid across out-of-order events',
  { skip: process.env.DONATIONS_REDIS_TEST !== '1' }, async () => {
    const redis = productionStore();
    const store = new DonationStore(redis);
    const id = randomUUID();
    const base = { session_id: `cs_test_qa_${id}`, event_id: `evt_qa_${id}_pending`,
      livemode: false, status: 'pending', created: 100, amount: 500, currency: 'usd', payment_intent: null };
    const key = `bb:donation:test:session:${base.session_id}`;
    const paid = { ...base, event_id: `evt_qa_${id}_paid`, status: 'paid', created: 110 };
    const failed = { ...base, event_id: `evt_qa_${id}_failed`, status: 'failed', created: 105 };
    const stale = { ...base, event_id: `evt_qa_${id}_stale`, created: 99 };
    try {
      const results = await Promise.all(Array.from({ length: 5 }, () => store.record(base)));
      assert.equal(results.filter(r => r === 'recorded').length, 1);
      assert.equal(results.filter(r => r === 'duplicate').length, 4);
      assert.equal(await store.record(stale), 'ignored_stale');
      assert.equal(await store.record(failed), 'recorded');
      assert.equal(await store.record(paid), 'recorded');
      assert.equal(await store.record({ ...failed, created: 120, event_id: `evt_qa_${id}_late` }), 'ignored_stale');
      assert.deepEqual(JSON.parse(await redis.command(['GET', key])), paid);
    } finally {
      await redis.command(['DEL', key, ...['pending', 'paid', 'failed', 'stale', 'late'].map(s => `bb:donation:test:event:evt_qa_${id}_${s}`)]);
    }
  });
