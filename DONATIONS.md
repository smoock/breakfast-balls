# Optional donations

A small, optional **Donate** button appears in the clubhouse home-screen footer and below the normal actions on completed-round results. It uses the same live Stripe checkout in both places. It stays hidden during play, practice, intermediate scorecards, name entry, and settings/help overlays, and never takes keyboard focus automatically.

Stripe hosts checkout through a reusable Payment Link. Browser builds open another tab; native builds open the default browser. Closing checkout leaves the results intact. A blocked popup/browser-open failure displays an inline message. No gameplay rewards, subscriptions, payment credentials, payment forms, or donation-status claims are added to the game.

## Live configuration

The website is deployed at [breakfast-balls.vercel.app](https://breakfast-balls.vercel.app). The Donate button opens [live Stripe checkout](https://donate.stripe.com/3cI00i4Tp9umac5fI32VG00).

- One-time contribution, $5 USD suggested, editable from $1–$100 USD. Stripe may offer localized payment currencies; the webhook records the actual checkout amount and currency.
- Endpoint: `https://breakfast-balls.vercel.app/api/stripe-webhook`

Use a separate Payment Link, signing secret, and Redis namespace for sandbox verification. Keep account and webhook identifiers in private configuration.

## Webhook and credentials

`api/stripe-webhook.js` uses Vercel's Web Standard request handler to preserve raw signed bytes. `server/donations.mjs` verifies signatures with the official Stripe SDK and a five-minute timestamp tolerance, then validates the expected Payment Link and live/test mode. It handles `checkout.session.completed`, `checkout.session.async_payment_succeeded`, and `checkout.session.async_payment_failed`. Only `payment_status=paid` records a paid contribution; unpaid completions remain pending.

Redis atomically persists each receipt and deduplicates deliveries for 35 days. Paid state cannot be overwritten by stale or failed events. Storage failures return 503 so Stripe retries. Persistent receipt keys are `bb:donation:live:session:<session_id>` and `bb:donation:test:session:<session_id>`. They contain amounts, currency, status, event and payment IDs, but no donor name, email, or card data. Stripe remains the source of truth for payments, fees, refunds, disputes, and payouts; these records track checkout receipts, not net accounting balances.

Vercel production configuration:

- `STRIPE_DONATION_PAYMENT_LINK` and `STRIPE_DONATION_WEBHOOK_SECRET`
- `STRIPE_DONATION_TEST_PAYMENT_LINK` and `STRIPE_DONATION_TEST_WEBHOOK_SECRET`
- Existing `KV_REST_API_URL` / `KV_REST_API_TOKEN` (or the equivalent Upstash names)

Signing secrets are protected Vercel secrets. No account API key is required by the deployed function; its Stripe client only verifies signatures. The game contains only the public checkout link. Temporary signing-secret upload and Redis test credential files were removed after verification. Any future local `.env.*` files are ignored by Git and excluded from builds; do not share them. Use restricted server keys if API access is added later.

## Verification

```sh
npm run test:donations
godot --headless --path . --script res://tests/donation_tests.gd
python3 tools/build_web.py
python3 tools/serve_web.py --port 8064
WEB_URL=http://127.0.0.1:8064 npm run test:web
```

The Godot checks advance injected hole outcomes through real scoring transitions for all three modes. The browser journey plays a complete two-player Pin Challenge using real input and physics, opens checkout, closes it, verifies preserved results, and returns to the clubhouse. It also checks that the donation stays hidden in practice and between holes.

Production verification on September 23: 44 Godot checks, 77 browser journey checks on the public website, 11 webhook tests (including actual Redis concurrency/order checks), and 15 existing backend tests passed. The prior real Stripe sandbox payment event was delivered twice by Stripe to the production endpoint and persisted as one paid $3 test receipt, isolated from live records. Unsigned requests returned 400, unsupported methods returned 405, and source/secret paths returned 404. No real payment was submitted. The public game manifest matched the local build.

## Deployment and operations

Build with `python3 tools/build_web.py`, then deploy with `python3 tools/deploy_web.py` using a current Vercel CLI and Node 22. The deployment wrapper includes both room and webhook functions and the locked Stripe SDK dependency. All deployment files and credentials stay outside the public static directory. Existing downloaded native releases are not automatically updated; newly exported builds use the live link.

Manage contributions and refunds in [Stripe Dashboard](https://dashboard.stripe.com/payments). To stop accepting support, deactivate the Payment Link in Stripe. This is a one-time contribution flow, with no benefits unlocked and no claim of charitable or tax-deductible status. The hosted confirmation is provided by Stripe; the app does not send custom receipts or change scores after payment.

References: [Stripe Payment Links](https://docs.stripe.com/payment-links), [post-payment handling](https://docs.stripe.com/payment-links/post-payment), [Vercel Web Standard handlers](https://vercel.com/docs/functions/runtimes/node-js).
