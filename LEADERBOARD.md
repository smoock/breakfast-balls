# Shared club records

`/api/leaderboard` uses the existing server-side Redis connection. Each course has separate Championship and Club books for longest drive, best front and back nines, best course total, and holes in one. Select a course before opening the leaderboard. Display names are 1–5 uppercase letters and are public. Ace subtotals combine the same name only within one course and tee set.

Game clients submit new eligible results, retain pending events in `user://shared_records_v1.json`, and retry after 30 seconds or when opening the record book. The UI reads server-confirmed records, refreshes every 30 seconds while open, and clearly labels offline cached data. Old browser-local history remains on disk and is not automatically uploaded. Personal-best notices continue to refer to the local player's history.

The `course_id` field uses the stable IDs from `game/courses.json`. Augusta National retains `magnolia`, so existing Magnolia Pines records, saved books and pending results remain available there. Reads and submissions without a course ID also use Augusta National. Its Masters tees use the Championship book and its Member tees use the Club book. The game sends other courses' writes with `submit_course` so an older server will reject them and leave them queued. Each batch covers a single course, even when the player changed courses while offline.

Online room transitions derive records on accepted `advance` actions. This waits until a player keeps the opening shot. A durable room outbox retries failed delivery on subsequent room requests, with the room's normal 24-hour expiry. Spectator simulation cannot double-submit records. Championship/Club tee separation, Breakfast Ball exclusions, and no practice or Pin Challenge records are preserved.

Augusta National keeps the original Redis keys `bb:records:v1` and `bb:records:aces:v1`. Other courses append their ID, for example `bb:records:v1:pebble_beach`. All courses share `bb:records:receipts:v1`. These keys have no TTL. Lua atomically compares records, counts aces, and saves receipts. Concurrent submissions retain the best value and ties keep the first holder. Retries reuse event IDs, and attempts to reuse an ID for a different record or course fail. The server checks courses, names, categories, tees, finite values, plausible score ranges, batch sizes, request origins, and request rates. Clients still simulate their own shots.

Production uses `KV_REST_API_URL` / `KV_REST_API_TOKEN` (or the existing Upstash aliases) only on the server. No new provider or browser credentials are needed. `node tools/serve_online.mjs --port 8060` provides isolated in-memory rooms and records for development.

Tests:

- `node --test tests/leaderboard.test.mjs tests/online_server.test.mjs`
- `godot --headless --path . --script res://tests/golf_tests.gd`
- `godot --headless --path . --script res://tests/shared_records_tests.gd` against local port 8062 tests HTTP delivery, restart, and duplicate-ack recovery.
- `node tests/leaderboard_journey.mjs` against the local API preview only; it creates test records.
- Optional `LEADERBOARD_TEST_REDIS_URL` / `LEADERBOARD_TEST_REDIS_TOKEN` run the Lua integration test in randomized test keys and delete only those keys afterward.
