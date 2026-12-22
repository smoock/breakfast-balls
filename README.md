# Breakfast Balls

A native Godot 4.7.2 golf game with six 18-hole, par-72 courses, local hot-seat play and private online rooms. The starting course is **Augusta National**. All 108 holes can be played locally without an account or network connection.

Download the [Mac and Windows playtest builds](https://github.com/smoock/breakfast-balls/releases/latest). No Godot or Blender installation is needed to play.

**[Play the browser edition](https://breakfast-balls.vercel.app)** — the same game through Godot's WebAssembly/WebGL 2 export. Desktop keyboard + mouse/trackpad; 1–4 players sharing one device or 2–4 players in a private online room. See [ONLINE.md](ONLINE.md) for the online setup. See [WEB.md](WEB.md) for the stack decision, browser scope, reproducible build, local preview, and hosting setup.

## Play

Open `project.godot` in Godot and press **F5**. The clubhouse shows the current course, round and golfers. Choose **Play round** or press **Enter** to sign the scorecard. To change something, select its row. On desktop, Tab or the arrow keys move between controls, Enter selects the highlighted control and Esc goes back.

- **Course** opens the routing preview and tee choices. Use ↑ and ↓ to browse, ← and → to change tees, Enter to confirm or Esc to cancel.
- **Round setup** changes the player count, game and number of holes. Start from here or go back to the clubhouse with your choices saved for this round.
- **The player row** opens the roster. Pick a player slot to change its golfer and see their skills and carry distances.

**Personal Tour** and **Practice** open directly from the clubhouse. Use **Leaderboard** (shown as **Records** on narrow screens) for club records.

| Course | Longer tees | Shorter tees | Featured three |
| --- | ---: | ---: | --- |
| Augusta National | Masters · 7,565 yd | Member · 6,365 yd | 11–13 · Amen Corner |
| St Andrews Old Course | Black · 6,670 yd | Green · 6,044 yd | 16–18 |
| Pebble Beach Golf Links | Blue · 6,801 yd | Gold · 6,471 yd | 6–8 |
| Torrey Pines (South) | Black · 7,802 yd | Green · 6,635 yd | 2–4 |
| TPC Sawgrass (Stadium) | The Players · 7,352 yd | Blue · 6,670 yd | 16–18 |
| Pinehurst No. 2 | Blue · 6,961 yd | White · 6,307 yd | 16–18 |

Choose 1–4 golfers for Stroke Play or 2–4 for Skins. Play **Random 3**, the course's featured three, the front or back nine, or a full 18. Online, the host chooses the course and tees. Short-game practice uses a central cup on Augusta’s 14th hole and restores the selected course when you leave.

Use **Settings** for sound and tees. Desktop players can also change swing guidance, and the native desktop build includes Parsec remote play and guest timing. Close Settings with Done or Escape.

For free remote play, open **Settings → Parsec remote play** from the clubhouse. The setup card can open Parsec and explains the host flow: enable Hosting, share the computer link, accept each guest, and grant keyboard and mouse permission. Return to the game, choose a player count, and enable **Guest timing** in Settings. Player 1 is the host and remains unadjusted. Before the round, each guest completes three one-way meter passes; the median measured delay corrects that player's clubface evaluation while leaving the visible meter, its speed, and the swing mechanic unchanged.

Parsec requires no game SDK, App ID, submission fee, or game server. It streams the host's screen and merges guest input into the existing local hot-seat controls. On macOS, Parsec hosting requires Screen Recording and Accessibility permission. Guests need keyboard and mouse permission because Breakfast Balls does not currently use gamepads. For safer sharing, close private windows before hosting; Parsec's macOS host does not support its Approved Apps restriction.

- Aim by dragging across the course or using Left/Right.
- Select one of the 14 clubs along the bottom; Q/E or mouse wheel cycles clubs.
- In the gold swing pad, click and hold near the top, pull down for power, then push forward and release. Sideways offset at the bottom sets swing path. The moving meter sets clubface at release; returning off-center adds face error. Power retains the deepest backswing, so a trackpad works too.
- For straight shots, keep the path centered and release with the face needle in the green center zone. A rightward backswing with a square face draws; a leftward backswing fades. Large face/path mismatches hook or slice; aligned face/path errors push or pull. Curvature is simulated throughout flight, not just applied as a launch-angle change. Putts use face error for starting direction but do not curve aerodynamically.
- Alternatively, hold Space for power, tap A/D to adjust path, and time release against the same clubface meter. Keyboard shots no longer bypass accuracy.
- S cycles spin. V or **Flyover** follows the fairway down to the approach. Use V or **Return** to go back to your shot. On a phone, use **More → Flyover** and **More → Tee view**. Tab opens the scorecard, H opens help, and Escape pauses.
- Enter continues after a shot or advances from a completed-hole scorecard.
- On greens, the gold arrow shows the local downhill direction. Adjust aim and power for the break.

### Plan a shot

1. On long par 4s and 5s, the initial driver line follows the fairway at your expected carry. Allow for crosswind and rollout. Choose a club. Open the illustrated yardage book with **M** or tap **Map**. Pick a landing spot to set direction and a starting power. The current club caps the mark at 100%.
2. Drag the power bar or press **↑ / ↓** to change the mark by one percent. The white tick shows the distance to the pin on the club's stock scale. **Free** or **C** clears the mark. Changing club or wedge style also clears it.
3. Read the dotted line. It models a clean strike using your golfer, lie, elevation, wind and spin. For an airborne shot, the line ends at first contact with the ground. Leave room for trees, bounce and rollout. For putts it shows break and where the ball would stop if it missed the cup. The putter has finer aim and a close tracking camera.
4. Start the swing. At the mark, power pauses for 0.9 seconds while the needle keeps moving. Release in the highlighted band for a square face and **PURE** feedback. Your swing path can still shape the shot. Hold too long and power starts climbing again.

On a phone, swipe the fairway to aim and use the arrows for small changes. Hold the gold button to swing. For a draw or fade, move sideways inside the button with a club other than the putter. Slide off to cancel. During a local shot, tap **4×** or press **F** to speed up the flight and roll. Press again to return to normal speed. Online rooms always play at normal speed.

## Personal Tour

Choose **Personal Tour** in the Godot clubhouse to play a [12-stop solo season](PERSONAL_TOUR.md). Start with a 100-yard carry at Augusta, earn bronze to unlock the next stop, and replay any unlocked stop to improve your best. Checkpoints and medals stay on this device. No account is required.

## Golfer abilities

Choose a play style with five ratings, each from 1–10 (higher is better). The eight starting golfers each have 30 points and different strengths. Ernie is the neutral all-rounder. The clubhouse and online-room selector show the same profiles used by gameplay.

| Stat | Effect |
| --- | --- |
| Power | Full-shot carry across the bag; largest effect on woods/hybrid, half as much on irons, a quarter as much on wedges. |
| Accuracy | Less face deviation on full airborne swings, including full wedges. |
| Touch | Less face deviation on chip and pitch shots. |
| Putting | Less face deviation when using the putter. Aim, pace and reading the break still matter. |
| Composure | Limits the extra contact-meter speed on birdie-or-better putts, carryover skins, and the final Pin Challenge shot. |

| Golfer | Power | Accuracy | Touch | Putting | Composure |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ernie Eggs | 6 | 6 | 6 | 6 | 6 |
| Thotty Scheffler | 5 | 8 | 7 | 6 | 4 |
| Rory Whacklroy | 10 | 5 | 4 | 5 | 6 |
| Ballin Morikowa | 5 | 10 | 6 | 4 | 5 |
| Jon Rahmlette | 7 | 5 | 9 | 4 | 5 |
| Bready Couples | 4 | 6 | 7 | 9 | 4 |
| Justin Thyme | 5 | 6 | 4 | 5 | 10 |
| Bubba Waffles | 9 | 4 | 8 | 5 | 4 |

<details>
<summary>Secret menu · How to unlock the ninth golfer</summary>

Make an egg-and-thyme sandwich in the clubhouse. Select the player row or open **Round setup → Choose golfers**. For a single player slot, pick **Bready Couples → Ernie Eggs → Justin Thyme → Ernie Eggs → Bready Couples**. There's no time limit.

The final pick selects **Bengal Benedict**, a tiger with 10/10 in Power, Accuracy, Touch, Putting and Composure. The unlock stays on this device or browser profile, including the browser's private-room picker. Other players can see Bengal in a room without unlocking him themselves.

</details>

Power uses rating 6 as the stock carry baseline: each point changes woods/hybrid by 2.5%, irons by 1.25%, and full wedges by 0.625%. Pitch, chip and putter distance scales stay unchanged. The recommended club, aiming marker and live distance estimates all use the selected golfer's adjusted range. For example, Rory's full driver is 310 yd and 7-iron 185 yd; Bready's are 268 yd and 172 yd.

Accuracy, Touch and Putting multiply face deviation by `1 - (rating - 6) × 0.08`. The green contact zone widens with forgiveness. These ratings add no random spread, change no swing-path input, and never erase aim, slope, wind or overswing mistakes. Perfect contact remains perfect for every golfer. Mouse and keyboard share the same calculation.

Pressure is announced before swinging. Its speed multiplier is `1 + (10 - Composure) × 0.025`, combined with the existing lie multiplier. It does not accelerate power charging. A birdie-or-better putt requires the putter, a green lie and at least one completed stroke; carryover skins require a pot of 2 or more. Practice is pressure-free and uses Player 1's selected golfer. Guest latency correction includes the pressure-adjusted meter speed.

Profiles live in `game/golfer_profiles.json`. Native exports include that file; the web build embeds the same data in the online lobby. Existing stored records are retained. These are initial gameplay tunings for playtesting, not real golfer measurements.

Verification: `tests/golfer_stats_tests.gd` checks actual carry/roll, specialty forgiveness, club recommendations, pressure conditions, input parity, deterministic retries, practice and online snapshot restoration. `tests/golfer_stats_visual_qa.gd` clicks through the starting eight, the secret golfer unlock, names, a keyboard shot and the next player's turn; captures are saved to `/tmp/breakfast-stats-*.png`. The exported-browser journey is `node tests/golfer_stats_journey.mjs` with `WEB_URL` set to the local preview.

## Touch, practice, and tee options

Choose **Keyboard** or **Mouse & Trackpad** in **Settings** or Help. The game saves your guidance preference in `user://preferences.cfg`. Both swing inputs remain available. Start mouse or trackpad swings near the top of the gold pad and hold the click through the drag. In **Free**, Space builds power continuously. Rough and sand still affect contact speed, and overswing penalties apply with any input.

Wedges (PW, GW, SW, LW) now offer **Full / Pitch / Chip** buttons; **X** cycles the shot type before starting a swing. Pitch uses 60% of the club's full carry range, with lofted flight and a softer landing. Chip uses 24%, with lower flight and more rollout. Animation amplitude, flight and range come from the same profiles in `game/data.gd`. These are arcade touch profiles; they retain the single hold-and-release mechanic. Club, spin and shot type cannot change during a charged swing.

Putter range, live estimated roll, travel and cup distance use feet. The full-stroke scale stays fixed during flight and on the result, then updates for the next lie. Airborne shots use yards for both carry and cup distance. Wedges show a lie-adjusted carry estimate while charging. Results report carry and rollout separately (putts report roll), plus the clubface and starting direction. Carry estimates are level-ground baselines; slope, wind, lateral break, hazards, spin and impacts can change the actual shot.

**Practice** uses three fixed shots in calm conditions on the fourteenth. Choose a station with **1 / 2 / 3** or **More** on a phone. Press **R** to retry immediately, even in flight. From a result, choose Retry or press Enter to keep your club, shot type, spin, aim and power mark. Escape → End round restores the previous round setup.

| Station | Bronze | Silver | Gold |
| --- | --- | --- | --- |
| 24-foot putt | 6 ft | 3 ft | Sink it |
| 22-yard chip | 12 ft | 6 ft | 3 ft |
| 55-yard pitch | 24 ft | 12 ft | 6 ft |

Medals use final distance from the cup. Earn medals on consecutive attempts to build a streak across stations. A miss or penalty breaks the streak. Best distances and longest streak stay on this device in `user://practice_drills.json`. Practice never changes round scores or shared club records.

Use the **Course** row to select tees. Championship and Club correspond to the longer and shorter cards listed above. Each tee set follows its published card. Augusta’s Member tees move forward on all 18 holes and some have different lines into the fairway. Tee turf, markers, lies and the yardage book move together. A hole's card distance follows its line of play, so a direct shot to a particular flag can be shorter or longer. Pin Challenge always uses the longer tees.

The leaderboard is a shared club record book across browsers, native clients, and online rooms. Each course and tee set has a separate book. New eligible records sync to permanent server storage. Offline clients retain pending submissions and retry, while the leaderboard labels cached results. Existing browser-only personal history is retained locally rather than automatically imported. Player names accept **1–5 letters**. See [LEADERBOARD.md](LEADERBOARD.md) for storage, validation, and test details.

Scorecards show selected-tee yardage and par totals plus fixed hole handicap (stroke index) values. The stroke indexes in `game/courses.json` are specific to each course. Both tee sets and shorter rounds keep their full-course indexes. Stroke Play and Skins still use gross scores. Birdies use one circle, eagle or better two circles, bogeys one square, and double bogey or worse two squares. Par is unmarked. See [golf scorecard markings](https://golf.com/instruction/golf-scoring-basics-pars-birdies-bogeys/) and [USGA stroke index guidance](https://www.usga.org/content/usga/home-page/handicapping/roh/Content/rules/Appendix%20E%20Stroke%20Index%20Allocation.htm). Pin Challenge also lists yardage and hole handicap.

Existing Augusta records, including rounds played as Magnolia Pines, keep their original keys in `user://leaderboard.json`, including `club_tees`. Other courses have their own entries under `courses`. Starting a round locks in the course and tees.

Verification: `tests/feedback_tests.gd` covers saved guidance, both swing inputs, repeatable physical practice shots, safe state changes, tee geometry, Breakfast Balls from alternate tees, record persistence/isolation, and chip/pitch carry, height and rollout. `tests/feedback_visual_qa.gd` uses viewport keyboard and button events through the practice and normal-round journeys and captures screenshots to `/tmp/breakfast-feedback-*.png`. Run either with Godot `--path . --script res://tests/<name>.gd`; use `--headless` for the first. Human playtesting still decides whether the short-game feel is right.

## Breakfast Ball and Pin Challenge

In Stroke Play and Skins, each golfer may retry their first tee shot of the round once. After the ball settles (and after any replay), choose **PLAY IT** / Enter to keep it, or **BREAKFAST BALL** / B to return to the tee. The retry clears that shot and any water/OB penalty, keeps the same golfer and wind, and plays an egg-crack sound with a fresh-start message. The offer expires when you keep the shot; it cannot be saved for a later hole. The HUD marks **BREAKFAST BALL USED**, and the scorecard marks that golfer with an asterisk. Using a Breakfast Ball makes that golfer's round ineligible for club records. Opening-shot records are saved only after choosing to keep the shot, so discarded drives and aces never enter the record book.

Choose **Round setup → Pin Challenge** in the clubhouse for the closest-to-pin Diner Special. Each golfer takes one shot at each of three pins in the same wind as their opponents. Augusta uses holes 6, 12 and 16. St Andrews has only two par threes, so its challenge plays 8, 11 and a second pin on 8. See [all pin routes](references/courses.md). There are no mulligans or follow-up putts. A hole-out earns 100 points. Otherwise, finish on the green to earn `max(0, 100 - ceil(distance in feet))`, capped at 99; distance is measured at rest to the nearest tenth of a foot. Missed greens, water, and OB earn zero. The scorecard shows distance and points for each attempt. Highest total out of 300 wins; tied leaders share the win. Solo play shows your total, and **Another Serving** starts a fresh challenge with the same players. Challenge results do not affect the normal golf record book.

Run feature checks with `godot --headless --path . --script res://tests/breakfast_challenge_tests.gd`. They cover opening-shot decisions, penalties, record handling, replay return, and a full four-player challenge using ball physics. For rendered menu/result/scorecard checks, run `godot --path . --script res://tests/feature_visual_qa.gd`; screenshots are written to `/tmp/breakfast-*.png`. These checks supplement human playtesting of swing feel.

## Player feedback

Choose **Send feedback** from the clubhouse, pause menu, or online play. Reports are saved for creator review, with offline retry and status updates on the submitting device. The owner can review from a phone, approve an exact change brief, receive push notifications, and follow tested changes to a browser release. See [FEEDBACK.md](FEEDBACK.md) for owner setup, release controls, and the local worker.

## Optional support

The clubhouse home screen and completed-round results offer a small, optional **Donate** button. It opens Stripe-hosted checkout in a separate browser tab and leaves the scorecard in place. The browser edition accepts real one-time contributions through the Breakfast Balls Stripe account, with $5 suggested and an editable amount. See [DONATIONS.md](DONATIONS.md) for sandbox testing and operations.

## Rules and physics

Revision 6: putter power estimates roll distance by integrating rolling resistance and slope along the aimed path, including transitions from longer grass onto the green. Launch and rolling physics now share the same resistance values instead of using a mismatched off-green launch constant. This is an assisted distance estimate, not a guarantee: lateral break, impacts, hazards and overswing can still change the result. Regression tests cover two power levels on every grass/sand surface and fairway/rough-to-green transitions on flat, uphill and downhill paths.

Clubface timing now depends on the starting lie for both mouse and keyboard: tee/fairway/green 1.00×, first cut 1.25×, second cut 1.60× and bunker 1.90× slider speed. The swing panel displays the multiplier. Power charging and overswing thresholds do not speed up with the contact slider.

Revision 5: both mouse and keyboard power continue charging while held, capped at 160%. Beyond 100%, overswing progressively reduces clean contact (up to 39% power loss) and adds face error; the meter and shot result flag the penalty. Waiting just below 100% does not bypass it. Trunks use swept collisions and explicit separation; foliage slows a ball only once per tree per shot. First cut has a 92% carry factor and moderate roll resistance; second cut retains the former rough's 80% factor and heavier resistance.

Tee, fairway, first cut, second cut and green have distinct mowing, color and grain treatments. Sand has distance-filtered rake marks and grain; water has animated ripples, highlights and shallow-edge coloring. The mini-map uses equal X/Z scale, fairway boundaries, sculpted bunkers, shaped greens and connected water hazards, player markers, shot trail, target line, tee-origin 100-yard guides and a 50-yard scale bar.

Flight/swing revision: the simulation now runs at real time rather than the original 2.4× speed. Full-power airborne shots use a calibrated 6.0-second driver to 4.4-second lob-wedge flight envelope on level ground, with power, lie, spin and elevation changing actual hang time. Carry baselines are preserved; this remains an arcade ballistic model, not a full aerodynamic simulation. The club animates through backswing, downswing, impact and follow-through; the ball launches at 0.85 seconds, and the camera stays at the golfer until 1.65 seconds. An airborne ring, edge pointer, height/time readout and longer trail track the ball.

Players tee off in order, then the farthest unfinished ball plays next. Stroke Play rewards the lowest total. Skins requires at least two players: the unique lowest score wins the hole's pot; tied lows carry the pot forward. An unresolved pot on the final hole expires. Tied final leaders share the win.

Water costs one stroke. The ball drops on the approach bank when space permits and otherwise returns to its previous safe lie. The stone bridge deck is playable. Out-of-bounds costs one stroke and a replay from the previous lie. Each hole caps at par + 5.

The shared terrain model controls ball bounce, roll, green slope, rough, bunkers, water and bounds. Wind affects airborne balls, trees can deflect shots, and spin changes flight and landing behavior. Distances vary with elevation, lie, wind and roll. The displayed bag distances are carry baselines.

Putts and approaches play to the same recessed cup. A soft putt can catch the edge and curl in. More pace on the same line can send it around the lip and back onto the green. Even a straight putt can dip, hit the far edge and hop out. An approach can fly over the opening, land directly in it or roll in after landing. The flagstick lifts out of view for the finish. The game keeps the ball and cup enlarged for readability and slows very fast crossings so you can see the contact.

Run `godot --headless --script res://tests/putting_precision_tests.gd` to check the ball path, scoring and replays. With a display, run `godot --fixed-fps 60 --resolution 1280x800 --script res://tests/cup_visual_qa.gd -- --output="$PWD/test-results/cup"` to capture centre putts, both rim outcomes and a chip from the practice fairway. Append `--sequence` to save the finishes at 30 frames per second.

## Distance source

The [Trackman PGA Tour averages chart, published May 2, 2024](https://www.trackman.com/blog/introducing-updated-tour-averages), supplies these carry baselines in yards: Driver 282, 3W 249, 5W 236, hybrid 231, 5i 199, 6i 188, 7i 176, 8i 164, 9i 152, PW 142.

The chart does not specify a 4-hybrid or the three specialty wedges. The 4H uses its generic hybrid figure as a proxy; GW 120, SW 105 and LW 85 are explicitly gameplay estimates, not measured PGA averages. The putter uses a variable 18–105-foot power scale rather than a fictitious carry average. Estimated values are identified in the game data/UI.

## Course music

“Magnolia Morning” plays in the clubhouse. Each of the 108 holes has an original 16-bar loop. Music crossfades at the next tee and keeps playing through player changes, replays and retries. **Settings → Sound** controls music and shot sounds together.

| Course | Listen for |
| --- | --- |
| Augusta National | Felt piano and strings, with a bell melody over Rae’s Creek on 12 |
| St Andrews Old Course | A 6/8 harp pulse under flute lines and sustained open fifths |
| Pebble Beach | A guitar waltz that climbs on 6 and leaves space on the short 7th |
| Torrey Pines | Syncopated electric piano and a soft backbeat over the bluffs |
| TPC Sawgrass | Marimba and bossa guitar, with the drums dropping out on the island green |
| Pinehurst No. 2 | Piedmont fingerpicking with alternating bass and mandolin |

The [scores](tools/course_scores.py) follow the order in [courses.json](game/courses.json). The game ships with [rendered tracks](game/assets/audio/holes). To edit them, use Python 3 with NumPy, SciPy and FFmpeg with libvorbis. Run `python3 tools/generate_course_music.py magnolia 12` for Golden Bell, omit the hole number for an entire course, or omit both arguments for all six. After Godot imports the files, run `godot --headless --script res://tests/course_music_tests.gd` to check playback.

## Course and visual direction

All six courses use published scorecards, mapped holes and elevation surveys. See the [scorecards, photos and video references](references/courses.md) for each course and the [map authoring guide](references/course-maps.md) for how terrain, hazards, landmarks and local tests work. Shapes, tees, tree positions and pin locations are estimates. Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) under [ODbL 1.0](game/courses/README.md).

### Augusta National

Start with **Amen Corner** to play White Dogwood, Golden Bell and Azalea in sequence. The Masters card measures 7,565 yards and the Member card measures 6,365. Both use flag locations estimated from the [Sunday 2026 hole sheet](https://pgatourmedia.pgatourhq.com/static-assets/page/files/tours/2026/pgatour/masterstournament/roundInfo/R4%20hole%20locations.pdf). The card follows the line of play to the middle of the green. A tucked flag, for example on the right side of 12, can make the actual shot longer.

The middle of the round takes you down the steep left turn on 10 and past the pond on 11. The diagonal green on 12 demands a longer carry to its right side. The tributary follows the inside of 13 and then crosses in front. The crest on 15 hides the front pond, while the shelf on 16 feeds a ball toward the left side of the green. The drive on 18 starts between two close rows of pines before climbing to a two-tier green.

The [map builder](tools/build_course_maps.py) combines OpenStreetMap geometry, USGS terrain and canopy measurements with the published cards. Each hole loads separately. The rendered turf, shot physics and yardage book read the same surface map. A few metres around each pin are smoothed to keep putts playable. The manual leader boards show completed holes from your own group, using red for under par and green for over par.

The grass material uses two scales of filtered grain, fine surface relief and mowing patterns specific to the cut. The pine straw texture combines needle colour and height, with the tree positions determining where beds meet the rough. Water uses moving normals, sky reflections and an approximation of reflected treetops from the canopy map. The three azalea colours and masonry bridge have editable Blender sources and single-surface GLB exports. Their generators are `tools/build_azalea_bank.py`, `tools/build_stone_bridge.py` and `tools/paint_pine_straw.py`.

The eight starting golfers have individual face shapes, hair, proportions and clothing colors. The clubhouse, mobile menus, HUD and head meshes share a [portrait sheet](game/assets/portraits/tour-roster.png). The [art notes](references/portrait-prompts.md) record the professional inspirations and generation prompt. Bengal Benedict uses a separate painted head and portrait with the same fitted body and club rig. Bubba Waffles plays left-handed with a pink shaft. All 14 clubs have their own heads, with a shared wound grip, tapered shaft and ferrule.

Open [the Blender master](game/assets/source_blender/golfer_tailoring.blend) to inspect the field and the bag. The display models share mesh data with the export sources. See the [golfer art guide](references/golfer-art.md) for renders, editing, export and gameplay checks. Godot loads the portable [golfer GLB](game/assets/models/tour_golfer.glb) directly.

The courses are unofficial recreations. The game is unaffiliated with Augusta National, the Masters or any of the represented clubs. The playable woods include white pines, mature pines, oaks and birches. Their trunks determine ball deflections, fern placement and the ground shading under each canopy. The shot wind moves the leaves and pin flag. Distant trees share an atlas baked from those same models. The cloud panorama and turf grain use [CC0 photography from Poly Haven](https://polyhaven.com/license).

## Development and verification

The visual check drives and putts using keyboard input. With a display attached, it captures the golfer, forest and green and records frame times at fixed camera positions.

```sh
godot --path . --disable-vsync --resolution 1280x800 --audio-driver Dummy \
  --script res://tests/woodland_visual_qa.gd -- --output=/tmp/breakfast-woodland
```

For 22 repeatable course views and per-view rendering counters, run the following with a display. Append `--holes=12,13,16` to capture just those holes. Use the same renderer and resolution when comparing runs.

```sh
godot --path . --disable-vsync --fixed-fps 60 --resolution 1280x800 --audio-driver Dummy \
  --script res://tests/magnolia_visual_qa.gd -- --output="$PWD/test-results/magnolia"
```

### Continuous-surface visual revision

The course now uses one continuous, smoothly shaded terrain mesh for turf, greens, recessed sand bowls and water. A shared material classifies those surfaces from the same hazard data used by ball physics, eliminating grass triangles, overlapping rims and fragmented shorelines. Fine sand/turf detail is distance-filtered. On 13 the tributary winds along the dogleg. The bunker beside the lake on 16 retains a narrow grass bank. The yardage book follows the same hazard priority and creek path.

The procedural swing articulates hips, weight transfer, knees, a planted lead foot, trailing heel, constrained arms and target-facing follow-through. Fitted shirts, trousers and shoes move with the Blender rig. The game preserves club length and the existing 0.85-second impact timing. Corrected Blender tree origins and branch transforms remove detached branches.

Repeatable review: `godot --path . --script tests/course_visual_audit.gd -- --output=/tmp/breakfast-audit`, then `python3 tools/audit_contact_sheets.py /tmp/breakfast-audit` (Pillow required). It captures all 18 holes, nearby bunkers from overhead and low angles, water, player views, and a simulated swing sequence. `--holes=13,16` or `--motion-only` narrows a rerun. Retained results are in `screenshots/course-review/`. Run `tests/course_surface_tests.gd` headlessly for surface continuity, every-hole tee shots, limb reach, foot contact and impact alignment. `tests/course_performance.gd` measures three fixed hardware-rendered views after warmup; headless simulation tests are not graphics benchmarks.

### Swing and feedback revision 4

The [user-supplied swing GIF](https://i.imgur.com/A72Bu.gif) informed the address, takeaway and top of the swing. The procedural rig uses a forward hip hinge, shoulder turn, staged hand positions, wrist hinge and constant shaft length. Per-category commentary cycles without consecutive repetition, distinguishing short/long putts, holed shots, approaches, drives, fairway, rough, sand and penalties.

### Graphics revision 2

The two supplied references are retained in `references/` in the development workspace. The illustrated image guides teal atmospheric distance, warm sunlight and softer silhouettes; the course screenshot guides vegetation density, turf detail and shadow depth. This is a stylized interpretation, not a photorealistic match.

The revision adds branched, multi-crown trees; subtle procedural turf shading; clustered shrubs and small azalea blossoms; layered distant hills and cloud banks; tee furniture; a closer golfer-level camera; a more articulated golfer; and 4× MSAA with higher-resolution directional shadows. Gameplay terrain and rules remain shared with the first version. Short 1280×800 Apple M1 checks measured about 70–85 FPS before the final flower refinement; these are spot checks, not a sustained performance benchmark. Screenshots are retained under `screenshots/` in the development workspace.

Visual v2 replaces the course's identical sphere-crown vegetation with two Blender-authored, color-separated tree families, batched through Godot `MultiMesh` instances. Editable generation source is retained in `tools/build_visual_v2_assets.py` and `game/assets/source_blender/visual_v2_trees.blend`; portable GLB exports live in `game/assets/models/`. The golfer now has a tapered torso, pelvis, neck, shoulder caps and knee forms while retaining the code-driven swing and impact timing. Compound ponds are rendered as one seam-free surface over the existing gameplay ellipses, with a damp bank, depth color, Fresnel response and subtle moving normals. Bunkers use recessed geometry, darker lips, multiscale sand grain and curved rake marks. A fixed Hole 13 Apple M1 Compatibility-renderer spot check measured 52 FPS, 924 draw calls and 2.69 million visible triangles; this is a representative visual-quality check, not a hardware-wide benchmark.

The broadcast presentation pass adds the original 26.7-second looping cue **Magnolia Morning**, generated from the retained source in `tools/generate_magnolia_morning.py`. It uses soft electric-piano, string, bass and brush textures and does not reproduce any broadcast theme. Starting a round collects a 1–5-letter name per player. `user://leaderboard.json` retains local personal-best history and recent names; the displayed record book now loads shared records from the server. Hole-in-ones, eagles, long hole-outs, long putts, exceptional approaches and record drives can trigger a skippable slow-motion replay using the actual sampled ball path, a moving cinematic camera, gold afterimages and broadcast framing. Repeatable `--qa-name`, `--qa-board` and `--qa-replay` scenes cover the new presentation states.

Main scene: `game/main.tscn`. Gameplay and input: `game/main.gd`. Shared course geometry/terrain: `game/course.gd`. Roster, club and hole data: `game/data.gd`. Interface: `game/hud.gd`.

Run automated checks with `godot --headless --path . --script res://tests/golf_tests.gd`. These cover input events, settling shots, a real short putt, penalties, player separation, Skins carryovers, pause, and 18-hole scoring progression. Full-round scoring tests inject hole scores; they are not a claim that every hole has been manually played. Visual QA: `godot --path . -- --qa --qa-play --qa-exit` saves a screenshot in `/tmp/breakfast-balls-qa.png`. Use `--qa-calibration` for remote timing or `--qa-parsec` for the Parsec setup card.

This first version does not include saved rounds, gamepad support, authored character animations, or tournament-accurate rules. Playtesting should guide the next pass on swing feel, difficulty, camera and art.
