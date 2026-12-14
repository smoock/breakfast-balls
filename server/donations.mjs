import Stripe from 'stripe';
import { Readable } from 'node:stream';
import { productionStore } from './redis-store.mjs';

// Webhook verification needs a signing secret, not an account API key.
export const stripeVerifier = new Stripe(undefined, {
  authenticator: async () => { throw new Error('This client only verifies webhook signatures.'); },
});
const MAX_BYTES = 256 * 1024;
const EVENTS = new Set(['checkout.session.completed', 'checkout.session.async_payment_succeeded',
  'checkout.session.async_payment_failed']);

// One atomic transaction: save the receipt before acknowledging the event.
// Paid is terminal; stale/unpaid deliveries cannot undo a paid contribution.
const RECORD = `
if redis.call('EXISTS', KEYS[2]) == 1 then return 'duplicate' end
local incoming = cjson.decode(ARGV[1])
local raw = redis.call('GET', KEYS[1])
local replace = true
if raw then
  local current = cjson.decode(raw)
  if current.status == 'paid' then replace = false
  elseif incoming.status ~= 'paid' and (current.created > incoming.created or
    (current.created == incoming.created and current.status == 'failed')) then replace = false end
end
if replace then redis.call('SET', KEYS[1], ARGV[1]) end
redis.call('SET', KEYS[2], '1', 'EX', 3024000)
return replace and 'recorded' or 'ignored_stale'
`;

export class DonationStore {
  constructor(redis) { this.redis = redis; }
  async record(record) {
    const prefix = `bb:donation:${record.livemode ? 'live' : 'test'}`;
    return this.redis.command(['EVAL', RECORD, 2, `${prefix}:session:${record.session_id}`,
      `${prefix}:event:${record.event_id}`, JSON.stringify(record)]);
  }
}

async function rawBody(req) {
  if (Number(req.headers['content-length']) > MAX_BYTES) throw new Error('oversize');
  if (Buffer.isBuffer(req.body) || typeof req.body === 'string') {
    const body = Buffer.from(req.body);
    if (body.length > MAX_BYTES) throw new Error('oversize');
    return body;
  }
  // Re-serializing a parsed body would invalidate Stripe's signature.
  if (req.body !== undefined) throw new Error('parsed_body');
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BYTES) throw new Error('oversize');
    chunks.push(Buffer.from(chunk));
  }
  return Buffer.concat(chunks);
}

export function donationHTTP({ env = process.env, storeFactory = () => new DonationStore(productionStore(env)) } = {}) {
  return async (req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Content-Type', 'application/json');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    const send = (status, body) => { res.statusCode = status; res.end(JSON.stringify(body)); };
    if (req.method !== 'POST') { res.setHeader('Allow', 'POST'); return send(405, { error: 'method_not_allowed' }); }
    // Accept the explicit sandbox configuration for real end-to-end tests; never
    // infer mode from a request parameter or trust an unverified event.
    const configs = [
      { secret: env.STRIPE_DONATION_WEBHOOK_SECRET, link: env.STRIPE_DONATION_PAYMENT_LINK, live: true },
      { secret: env.STRIPE_DONATION_TEST_WEBHOOK_SECRET, link: env.STRIPE_DONATION_TEST_PAYMENT_LINK, live: false },
    ].filter(c => c.secret && c.link);
    if (!configs.length) return send(503, { error: 'donations_unconfigured' });
    let body;
    try { body = await rawBody(req); }
    catch (e) { return send(e.message === 'oversize' ? 413 : 400, { error: 'invalid_body' }); }
    let event, config;
    for (const candidate of configs) {
      try {
        event = stripeVerifier.webhooks.constructEvent(body, req.headers['stripe-signature'], candidate.secret);
        config = candidate;
        break;
      } catch { /* Try only the other explicitly configured signing secret. */ }
    }
    if (!event) return send(400, { error: 'invalid_signature' });
    if (!EVENTS.has(event.type)) return send(200, { received: true, ignored: true });
    const session = event.data?.object;
    if (event.livemode !== config.live || session?.livemode !== config.live ||
        session?.payment_link !== config.link || session?.mode !== 'payment') {
      return send(200, { received: true, ignored: true });
    }
    if (typeof session.id !== 'string' || !session.id.startsWith('cs_') ||
        typeof event.id !== 'string' || !event.id.startsWith('evt_') || !Number.isInteger(event.created) ||
        !Number.isSafeInteger(session.amount_total) || session.amount_total <= 0 ||
        !/^[a-z]{3}$/.test(session.currency || '')) return send(400, { error: 'invalid_donation' });
    // The configured Stripe price enforces its USD bounds. Record the actual
    // Checkout currency/amount, including any Stripe-localized currency.
    const status = session.payment_status === 'paid' ? 'paid' :
      event.type === 'checkout.session.async_payment_failed' ? 'failed' : 'pending';
    const record = { session_id: session.id, event_id: event.id, created: event.created,
      status, amount: session.amount_total, currency: session.currency, livemode: config.live,
      payment_intent: typeof session.payment_intent === 'string' ? session.payment_intent : null };
    try {
      await storeFactory().record(record);
      return send(200, { received: true });
    } catch {
      // Do not acknowledge a failed durable write: Stripe will retry delivery.
      return send(503, { error: 'storage_unavailable' });
    }
  };
}

// Use Vercel's Web Standard handler to preserve the exact signed bytes. Its
// legacy Node request.body helper parses JSON before signature verification.
export function donationFetch(options = {}) {
  const handle = donationHTTP(options);
  return async request => {
    const req = request.body ? Readable.fromWeb(request.body) : Readable.from([]);
    req.method = request.method;
    req.headers = Object.fromEntries(request.headers);
    const headers = new Headers();
    let body;
    const res = { statusCode: 200, setHeader: (name, value) => headers.set(name, value), end: value => { body = value; } };
    await handle(req, res);
    return new Response(body, { status: res.statusCode, headers });
  };
}
