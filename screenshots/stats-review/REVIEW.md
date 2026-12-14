# Golfer abilities review — November 1, 2026

The original player-selection reference is kept locally at `references/player-stats-mario-kart.png`.
The five segmented bars use the game's cream, gold and green palette. The roster
remains visible while a selected golfer's archetype, strengths, ratings and stock
driver/7-iron carry appear underneath it. The online room selector uses the same
profile data and includes labeled meters for assistive technology.

Initial balance: all eight profiles have five ratings totaling 30. This constrains
the starting allocation; human playtesting still determines competitive balance.
The README documents every rating and exact effects. No random miss mechanic was
introduced. Power, face forgiveness and pressure timing are deterministic.

Verification completed:

- Golfer stats: 125 checks, zero failures. Includes simulated carry for all eight,
  physical putting differences, pitch/chip/full-swing forgiveness, perfect contact,
  overswing, recommendations, turn identity, practice, pressure contexts, latency
  compensation, mouse/keyboard parity and online snapshot restoration.
- Existing golf, feedback, Breakfast Ball/Pin Challenge, online game and web
  compatibility suites: 566 checks, zero failures.
- Native UI journey: all eight roster choices, four-player selection, name entry,
  a keyboard shot, turn advancement, a pressure putt and specialist practice;
  zero failures. Captures rendered on Apple M1 through OpenGL/Metal Compatibility.
- Exported browser journey: all eight online profiles match the source, a
  390-pixel-wide selector has no horizontal overflow, two-player selection launches
  a real rated shot, and the next turn uses Bready's range instead of Rory's.
  Zero browser script/console errors. This was a headless correctness check,
  not a hardware performance benchmark.
- Clean web export succeeded. The sandbox reports macOS certificate/editor-settings
  access warnings during import; no script errors occurred and the exported game
  loaded and completed the browser journey.
- `git diff --check`, JavaScript syntax and Python compilation checks passed.

Measured flat-ground driver carry: Ernie 282.0 yd, Thotty 274.9, Rory 310.2,
Ballin 274.9, Jon 289.1, Bready 267.9, Justin 274.9, Bubba 303.2.

Screenshots: `native-menu.png`, `native-pressure.png`, `native-touch.png`,
`native-tee.png`, `browser-menu.png`, `browser-next-player.png`,
`online-selector.png`, and `online-selector-narrow.png`.

Implementation and preview are in the current Breakfast Balls workspace. The
older separate `Godot/breakfast-balls` editor copy was not overwritten. The local
preview build is `builds/stats-web`.

## Public release — November 3, 2026

Published the approved build to https://breakfast-balls.vercel.app.
The API, dependency lock and hosting configuration matched the previous staging.
The previous static build is retained at `builds/web-before-stats-2026-11-03`.

Public verification passed:

- `node tests/web_live_smoke.mjs`: live manifest equals the approved local manifest,
  HTTPS launch and a real practice shot complete, zero browser errors.
- `WEB_URL=https://breakfast-balls.vercel.app node tests/golfer_stats_journey.mjs --live`:
  all eight profiles match, narrow layout fits, player selection and a real shot
  advance from Rory (310.2 yd driver) to Bready (267.9 yd driver), zero browser errors.
  Live mode uses Pin Challenge to avoid submitting synthetic public club records.
- Live screenshots are in `test-results/stats-live/` and `test-results/web-live-home.png`.

Published game pack SHA-256:
`6c423ec4b9518a557f1fe72c30050c32bf6aa047f26cca12cf88422534629008`.
