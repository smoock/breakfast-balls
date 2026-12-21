# Personal Tour

Choose **Personal Tour** in the clubhouse. On the web, choose **Play in browser** first. The tour opens at your unfinished stop or suggests the next one. You can preview any stop and its three medal targets. Earn bronze or better to unlock the next stop. After finishing the season, open **Season recap** to review all twelve bests and find your next target.

## First swing

1. Choose **Play stop 01**. At First Pour, carry the ball 100 yards with the sand wedge. The first landing sets your score. Ignore the roll.
2. Set the power mark near 95%. Hold Space or the gold Swing button. Release when power pauses and the face needle is centered. The mouse swing works here too.
3. Check the measured carry and the distance to the next medal. Choose **Watch shot** to see the flight again. **Retry** keeps your club, style, aim, spin and power mark on single shots. A worse result leaves your best and every unlock intact.

In the overview, use left and right to browse and Enter to play. After a stop, press **R** to retry, Enter to advance or retry a miss, or Escape to see the tour. During play, Escape pauses the game. On a phone, tap **More** for the tour controls.

| Stops | What counts |
| --- | --- |
| 1–3 | Carry error at Augusta, then proximity after a crosswind at Pebble Beach and a running approach at St Andrews |
| 4–6 | Distance from the cup after a rough chip, a pitch across water and a bunker shot |
| 7–9 | Proximity on a breaking putt, then strokes to hole out from a double green and a short approach |
| 10–12 | Total strokes across two holes at St Andrews, two at Sawgrass, and Augusta’s three-hole Amen Corner finale |

Ernie Eggs plays from fixed lies or championship tees with the same wind each time. A single-shot penalty earns no medal. Scored holes use the usual stroke penalties and pickup at par plus five. Retry restarts the whole stop, including completed holes in a short round. Tour attempts have no opening mulligan and never affect club records or practice streaks. Returning to the clubhouse restores your original round setup.

## Picking up a season

The game saves the next playable lie as soon as a shot settles, before you press Continue. If you quit during flight, you resume from the previous settled lie. A completed hole resumes at the next tee. Finishing the stop saves its best and clears the checkpoint in the same update. Starting a different stop replaces the one unfinished attempt.

Native saves use `user://personal_tour.json`. The web game stores a single snapshot in `localStorage` under `breakfast-balls.personal-tour` so immediate reloads can recover the last shot. Each browser profile and site origin has its own season. Clearing site data removes that season. If storage is unavailable or another session has changed the save, the game warns you that further progress may be lost.

## Integration and verification

- `game/personal_tour_stops.gd` defines stable stop IDs, holes, lies, wind, starting clubs, coaching and medal thresholds. Distances use integer tenths of yards or feet. Hole scores use whole strokes. Lower scores win.
- `game/personal_tour_save.gd` validates versioned bests and one checkpoint. The checkpoint holds the stop ID, attempt number, settled swing count, completed hole scores, current strokes and ball coordinates. Completed scores determine the next hole index. Medals and unlocks derive from bests.
- `game/personal_tour.gd` manages selection, round setup, retries, recovery and results. `game/main.gd` shares the practice reset, round setup, flight, penalties and turn flow. Both the cup and ordinary shot endings settle before any record submission. The local room entry in `game/online_session.gd` exits a tour before saving the player’s normal setup.
- `game/personal_tour_ui.gd` supplies clubhouse, overview, result and recap views. The shared HUD and mobile menus route their inputs. The read-only web snapshot includes `window.__breakfastBallsState.tour`, alongside the existing frame rate, drawing and game state fields.

Run `python3 tools/verify_cloud.py --build-web` for the save, controller and full-season physics suites plus existing checks. Then follow [the cloud workflow](CLOUD.md) with the local server on port 8060. Run `npm run test:tour` for desktop and touch, followed by `npm run test:web`, `npm run test:mobile` and `npm run test:online:browser`. Tour captures go to `test-results/personal-tour/`. The Chromium script uses a fresh profile for the opening and a saved final-hole fixture for relaunch and recap. The Godot physics suite plays through every stop in order.
