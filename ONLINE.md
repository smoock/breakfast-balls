# Private online rounds

The browser edition supports two to four golfers on separate devices. Choose **Play online** from the launch screen or the clubhouse toolbar.

- To host, choose **Create room**, enter a 1–5-letter name, pick a golfer and set up the round. Select **Create private room** and share its link or six-character code.
- To join, follow the invitation link or choose **Join with code**. Enter your name, pick a golfer and check the room code before selecting **Join room**. Tap **Golfer stats** for the full ratings on a phone.

Once everyone has joined, the host starts the round. The active golfer controls the shot while the other players watch.

- **Watch a shot.** Tap the camera button at the bottom of the phone screen or press **V** to cycle between golfer, flyover and green views. Each spectator chooses their own view. Use **React** on a phone or the reaction buttons on desktop to cheer.
- **Chase the lead.** In Pin Challenge, a gold arc on the green and in the yardage book shows the distance needed to beat the best score on this pin. Only finishes on the green score, apart from a hole-in-one. If someone scores 89 points from 10.4 feet, finishing within 10 feet earns at least 90. If the whole green is inside the target the distance appears as text. In Stroke Play the tee shows how far behind you are through completed holes. In Skins the last golfer sees when the next shot could win or tie the hole.
- **Keep playing.** Ordinary results advance automatically after three seconds. Press Enter to move on sooner. A Breakfast Ball offer waits for your decision. When a round ends, the host can start a **Rematch** in the same room.

Hosts can choose Augusta National, St Andrews Old Course, Pebble Beach Golf Links, Torrey Pines (South), TPC Sawgrass (Stadium) or Pinehurst No. 2. **View map** shows all 18 holes on the selected course. Guests can preview the same map and see the host's tee set and route when they join. Three-hole Stroke Play and Skins offer random holes or the course's featured stretch, including Amen Corner at Augusta. Pin Challenge uses three preset championship pins. St Andrews has two par threes, so the last shot returns to the eighth green with a different cup.

Rooms are private by invitation, without player accounts or public matchmaking. Refreshing the same tab reconnects you automatically. **Remember my seat for 24 hours** also lets you choose **Play online → Resume room** in a new tab in the same browser when local storage is available. Turn it off on shared devices. Leaving pauses automatic reconnect. Choosing **Leave and forget my seat** or clearing browser storage removes the saved seat. The invite alone cannot recover it.

If a golfer goes away, another player can cover their turn. On a phone, open **Room** for the cover and reclaim controls. The original player can resume and take back their turn between shots. A started room does not accept replacement players.

Saved rooms expire 24 hours after their last accepted change. If a shot is interrupted before its result can be saved, a golfer can recover the previous lie after 60 seconds and retry it. The club record book is shared across all players and persists beyond room expiry. Eligible accepted online shots and round scores contribute once, after the golfer keeps the shot; Breakfast Ball and Pin Challenge exclusions apply. Online play does not write browser-local personal records. There is no cross-device account recovery. Local play and practice remain available without the room service.

## Implementation

The Godot 4.7.2 game, JavaScript lobby and Node.js room API share the scorecards and routes in `game/courses.json`. The lobby loads them before launching the engine. The server checks the course ID and route at every checkpoint, including reconnects and rematches. Augusta National retains the `magnolia` ID and remains the default for older rooms without a course ID. Upstash Redis stores room membership and checkpoints.

The server authenticates a seat with an unpredictable token, enforces current-player ownership, checks phase transitions and snapshot bounds, and advances room revisions atomically. Action IDs make network retries idempotent. Redis compare-and-swap prevents two server instances from accepting conflicting updates. Credentials are server-only; they never enter the game pack, static files, invite links, or repository.

The active golfer runs the physics locally. After the server accepts the start of the shot, the other browsers animate the transmitted flight state. The golfer submits the settled result, and all browsers reconcile to that exact checkpoint. This is suitable for friendly private games: turn ownership is enforced, but the server does not independently simulate physics or provide competitive anti-cheat.

The page polls for revisions, backs off after network failures, and locks gameplay while an action is uncertain. Online focus loss cancels an unfinished swing without pausing everyone else's game. Offline play retains its existing pause behavior. Replays are disabled online so the shared ball position always represents the live shot or saved result.

HTTP synchronization fits golf's turn-based interactions and avoids a persistent connection lifecycle. [Vercel's WebSocket support](https://vercel.com/docs/functions/websockets) is available, but connections still end at function duration limits and reconnects can land on another instance. Redis would remain necessary. [Upstash's REST API](https://upstash.com/docs/redis/features/restapi) supports the atomic Lua operations used for room updates.

## Run locally

```sh
python3 tools/build_web.py
npm ci
npm run serve:online
```

Open two separate browser profiles at `http://127.0.0.1:8061`. The local development server serves the exported files and room API using an in-memory store, bound to loopback. Restarting it clears local rooms. Production never falls back to memory storage.

```sh
npm run test:online
npm run test:online:browser
npm run test:online:browser -- --course=magnolia
godot --headless --path . --script res://tests/online_game_tests.gd
```

The browser test uses two isolated Chromium contexts. It checks all six scorecards and map previews, plays a full Pin Challenge, tests spectators, refreshes a guest, simulates an interruption and starts a rematch. It compares the course, route, tees, scores and positions on both browsers. The default run plays St Andrews, where hole 8 repeats. The second run plays Augusta National on holes 6, 12 and 16. Use `WEB_URL` to select the preview. Real players on different networks should still playtest timing and feel.

## Production setup

The existing Vercel project is `breakfast-balls` in `smoocks-projects`. Provision Upstash Redis through the Vercel marketplace on its **free** plan, with automatic paid upgrades disabled. The first installation requires the account owner to accept the marketplace terms. From the linked `builds/vercel` directory, a current Vercel CLI supports:

```sh
vercel integration add upstash/upstash-kv \
  --name breakfast-balls-online --plan free \
  -m primaryRegion=sfo1 -m autoUpgrade=false -m prodPack=false \
  --environment production --environment preview \
  --no-env-pull --scope smoocks-projects
```

The API accepts `KV_REST_API_URL` / `KV_REST_API_TOKEN`, or `UPSTASH_REDIS_REST_URL` / `UPSTASH_REDIS_REST_TOKEN`, from Vercel's server environment. Use a read/write token. Do not publish `.env` files or download credentials into browser assets. Missing storage configuration returns a clear service-unavailable response; local play remains usable.

Build and test, then publish with `python3 tools/deploy_web.py`. The wrapper stages static assets under `public/` and the API separately. Generated ZIPs and static-only hosting do not contain a working online backend. See [WEB.md](WEB.md) for the pinned CLI and existing deployment workflow.

The free database has finite quotas; polling consumes requests even while waiting in a room. Completed rounds stop polling automatically; close unused lobbies and unfinished rounds to reduce idle traffic. Monitor usage in the Vercel/Upstash dashboards before expanding beyond a small group. Paid upgrades are an explicit future decision. Current limits and plans are described in [Upstash pricing](https://upstash.com/pricing/redis).

Production multiplayer was verified at [breakfast-balls.vercel.app](https://breakfast-balls.vercel.app) on September 21, 2026. The public build matched the local manifest, completed a local practice shot with zero browser errors, and kept API responses uncached. Server modules and environment files returned 404 from public paths. Upstash resource `breakfast-balls-online` uses the free plan with automatic paid upgrades disabled.
