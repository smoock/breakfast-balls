# Shared club records

`/api/leaderboard` uses the existing server-side Redis connection. It stores longest drive, best front/back nine, best course total, and total holes in one separately for Championship and Club tees. This keeps the existing record-book format; it is not a ranking of accounts. Display names are 1–5 uppercase letters, are public, and are not unique identities. Ace subtotals with the same name are combined.

Game clients submit new eligible results, retain pending events in `user://shared_records_v1.json`, and retry after 30 seconds or when opening the record book. The UI reads server-confirmed records, refreshes every 30 seconds while open, and clearly labels offline cached data. Old browser-local history remains on disk and is not automatically uploaded. Personal-best notices continue to refer to the local player's history.

Online room transitions derive records on accepted `advance` actions. This waits until a player keeps the opening shot. A durable room outbox retries failed delivery on subsequent room requests, with the room's normal 24-hour expiry. Spectator simulation cannot double-submit records. Championship/Club tee separation, Breakfast Ball exclusions, and no practice or Pin Challenge records are preserved.

Redis keys `bb:records:v1`, `bb:records:receipts:v1`, and `bb:records:aces:v1` have no TTL. Lua atomically compares records, counts aces, and saves event receipts. Concurrent submissions retain the best value; tied records keep the first holder. Retries reuse event IDs, and attempts to reuse an ID for a different record fail. Names, categories, tees, finite values, plausible score ranges, batch sizes, request origins, and request rates are checked. As with existing private-room physics, client-authoritative golf results are not a competitive anti-cheat system.

Production uses `KV_REST_API_URL` / `KV_REST_API_TOKEN` (or the existing Upstash aliases) only on the server. No new provider or browser credentials are needed. `node tools/serve_online.mjs --port 8060` provides isolated in-memory rooms and records for development.

Tests:

- `node --test tests/leaderboard.test.mjs tests/online_server.test.mjs`
- `godot --headless --path . --script res://tests/golf_tests.gd`
- `godot --headless --path . --script res://tests/shared_records_tests.gd` against local port 8062 tests HTTP delivery, restart, and duplicate-ack recovery.
- `node tests/leaderboard_journey.mjs` against the local API preview only; it creates test records.
- Optional `LEADERBOARD_TEST_REDIS_URL` / `LEADERBOARD_TEST_REDIS_TOKEN` run the Lua integration test in randomized test keys and delete only those keys afterward.
