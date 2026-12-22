# Breakfast Balls in the browser

The web build includes Augusta National, St Andrews Old Course, Pebble Beach Golf Links, Torrey Pines (South), TPC Sawgrass (Stadium) and Pinehurst No. 2. Select the **Course** row in the clubhouse or choose a course when hosting online. **View map** in the online lobby previews each course before you play. The browser supports practice, Stroke Play, Skins, Pin Challenge, 1–4 golfers sharing one device and private rooms for 2–4 golfers. See the [course cards and field references](references/courses.md) and [online room guide](ONLINE.md).

The course selector requires a matching game, lobby and server build. Course maps and elevations ship with the game, including on mobile. The Controls menu includes map attribution and a downloadable copy of the geometry in `course-data.zip`. Building locally does not publish this update.

**Play now: [breakfast-balls.vercel.app](https://breakfast-balls.vercel.app).** The November 30, 2026 release added the woodland graphics, illustrated yardage book, and revised golfer swing. All 18 public assets matched tested build `69550089c52b`. On the live site, Chromium opened both book views and completed a practice pitch with zero browser errors. The public leaderboard read also passed.

The golfer-abilities update was published on November 3, 2026. The public HTTPS build matches the approved local manifest. Live checks verified all eight online-selector profiles, narrow-screen layout, a real practice shot, and a Pin Challenge shot handing off from Rory to Bready with their distinct ratings and carry distances; both browser journeys completed with zero browser errors. Earlier online-round verification covered two independent browser sessions, refresh and network recovery.

## Stack and decision

| Layer | Choice | Reason |
| --- | --- | --- |
| Game | Godot 4.7.2, GDScript | Reuses the existing course, physics, menus, and gameplay tests. |
| Art | Blender sources and exported GLB models | Keeps the current editable asset pipeline. |
| Browser runtime | Single-threaded WebAssembly, WebGL 2 Compatibility renderer | Matches the renderer already used by the native game. |
| Web page | Small HTML/CSS/JavaScript shell | Provides loading, controls, fullscreen, and startup errors without a separate application framework. |
| Hosting / room API | Vercel static files and Node.js Functions | Keeps the existing game URL and coordinates authenticated room actions. |
| Room storage | Upstash Redis over HTTPS | Atomic revisions, saved round checkpoints, and reconnects across server instances. |

Godot's [web export documentation](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html) identifies single-threaded export as the default and preferred option. It avoids the cross-origin isolation headers needed for threaded builds. Web exports require WebAssembly and WebGL 2; they use the Compatibility renderer. Use the matching editor and export templates from the [official Godot 4.7.2 release](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable).

Three.js with TypeScript and Vite would be a good foundation for a new browser game; its [official installation guide](https://threejs.org/manual/pages/installation.html) supports that workflow. For this project it would require reimplementing the existing game and revalidating its feel. Keeping Godot gives both editions one gameplay implementation.

## Build and preview

Prerequisites: Python 3, Godot 4.7.2, and matching standard export templates. Install templates through Godot's **Editor → Manage Export Templates**. Blender and Node.js are not required to build the browser edition from the retained GLB assets. Node.js 22 is used for the local API preview.

Run from the repository root:

```sh
python3 tools/build_web.py
node tools/serve_online.mjs --port 8060
```

Open [the local preview](http://127.0.0.1:8060/). The preview server serves the generated website and local room/leaderboard APIs with isolated in-memory storage. Production uses Redis; local preview records disappear when the server stops. Stop it with Ctrl+C. It is a development server, not a production host.

If Godot is installed elsewhere, select its executable explicitly:

```sh
python3 tools/build_web.py --godot "/Applications/Godot.app/Contents/MacOS/Godot"
```

The `GODOT` environment variable is also supported. `--output` selects a different dedicated output directory.

The default outputs are:

- `builds/web/index.html` and its adjacent runtime, game pack, images and audio. Upload the whole directory together.
- `builds/web/build-info.json`: engine version, byte sizes, estimated gzip sizes, and SHA-256 hashes for generated files. The gzip figures are estimates, not measured network transfers.
- `builds/breakfast-balls-web.zip`: a portable archive of the static website, with `index.html` at its root.

The complete website is about 86.4 MiB uncompressed or 55.9 MiB using the build script's gzip estimate. This includes 19.3 MiB of [course music](README.md#course-music) outside the game pack. Serve the 108 Ogg files alongside `index.html`. The browser requests one track at a time, such as `magnolia-12.ogg` at Golden Bell. The clubhouse theme stays in the game pack and plays if the download fails. The read-only browser snapshot reports the playing track in `music_track`, or an empty string while muted.

The temporary staging project keeps the [shared portrait sheet](game/assets/portraits/tour-roster.png) at full resolution with mipmaps and uses 0.93 lossy quality. The native project retains the lossless import. The lobby uses the same eight portrait crops as the clubhouse and the separate Bengal portrait. The game pack excludes the eight retired portraits, Blender sources, development tools, tests, backups and review screenshots. Browser-specific graphics settings reduce MSAA and shadow-map size. Service-worker/PWA caching is disabled for this first edition, so ordinary reloads retrieve the current build.

Build from the current Git checkout containing the root `project.godot`. The older desktop editor copy is independent. Start cloud development from GitHub `main` as described in [CLOUD.md](CLOUD.md).

## Browser scope

The phone layout in this checkout supports portrait and landscape play. Drag the fairway or tap the arrows to aim. Tap the current club for the bag and estimated distances. Tap **Map** and pick a spot, or drag the power bar. Hold the gold swing button, then lift as the needle crosses the center. Sliding off the button cancels the shot. See [Plan a shot](README.md#plan-a-shot) for timing, shot shaping and practice. For a desktop playtest, open the local preview with `?preview=phone`.

On detected software WebGL renderers (SwiftShader, llvmpipe or Software Rasterizer), the game draws the 3D scene at up to 700 pixels on the long edge and reuses the frame when the view is still. The HUD and meter keep updating at the normal canvas resolution. The renderer uses the same course and tree assets with shorter shadow distance. The read-only browser snapshot reports `performance.software_course`. Cached HUD frames have fewer draw calls than moving shots, so compare the same state, hole, camera and renderer. Hardware rendering keeps the regular 3D viewport.

Run `BROWSER_CHANNEL=chromium npm run test:mobile` against the local web build for a touch-driven round and practice putt. The browser test covers touch input and rotation. Check frame pacing, thumb reach and release timing on physical phones before a mobile release.

Choose **Play online** to create a private room, share its invite link or six-character code, and start when two to four players have joined. Each player controls their own golfer from their device. Local hot-seat play remains available. Online rooms need the configured room API and Redis database; a static-only copy supports local play. See [ONLINE.md](ONLINE.md) for setup, reconnect behavior, and verification. The shared club record book is available across browsers and online rooms. There are no player accounts or public matchmaking.

The displayed club record book is shared across all players through `/api/leaderboard`, with permanent Redis storage and separate books for every course and tee set. Eligible local/hot-seat and accepted online results contribute. Names accept 1–5 letters. Local swing guidance and personal-best history stay in browser storage; previous browser-only records are retained locally and are not automatically imported into the shared book. Offline submissions are saved for retry; the UI labels cached shared results when the service is unavailable. Local rounds are not saved; online rooms retain their shared checkpoint for 24 hours. Course, tee and sound choices are not saved as browser preferences. Browser storage restrictions can prevent persistence. Audio and fullscreen depend on player interaction. See [Godot's browser limitations](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html#limitations).

## Publish and update

Vercel hosts the generated game and private-room API in its own project. The account's GitHub Pages address inherits the existing `smoock.com` custom domain, which does not serve this game. A separate Vercel project provides a working game address without changing that domain. The `gh-pages` branch, if present, is a generated mirror rather than the production host.

A production release can come from an unmerged branch. Before switching environments or promoting a build, compare the live [build manifest](https://breakfast-balls.vercel.app/build-info.json) with the last published build and check that the candidate includes its changes. A local manifest match alone only verifies which files were uploaded. Keep the release on GitHub’s `main` so the next checkout includes it.

After building and checking the game, use the deployment wrapper from the repository root:

```sh
python3 tools/deploy_web.py
```

The wrapper is the publication entry point: it validates every generated file's hash and prepares `builds/vercel`, keeping Vercel's project metadata outside `builds/web`. Generated assets go in `builds/vercel/public`; `api/room.js` and its server modules are deployed separately from public files. It targets project `breakfast-balls` in scope `smoocks-projects` by default; `--project` and `--scope` override those values. `--prepare-only` validates and stages without publishing. Development environment files created by the CLI are excluded and removed before publication.

Use a current Vercel CLI (at least 47.2.2) and an authenticated account with access to the project. Deployment was verified with CLI 59.25.0 and Node 22.22.1. If the globally installed CLI is older, use a current executable with `--vercel /path/to/vercel`, or run the pinned CLI without changing the global installation:

```sh
npx --yes --package=vercel@59.25.0 -c 'python3 tools/deploy_web.py'
```

For a direct CLI deployment, first run `python3 tools/deploy_web.py --prepare-only`, then deploy the prepared directory:

```sh
vercel deploy builds/vercel --prod
```

Use the generated `vercel.json`: **Other** framework, no application build step, `public` output directory, and the Node.js room function. Redis credentials belong only in Vercel's server environment; never add them to HTML or JavaScript. Serve `.wasm` as `application/wasm`. The [official Vercel CLI documentation](https://vercel.com/docs/cli/deploy) describes directory deployment and the `--prod` option. Check the actual game after publication.

For repeatable builds, `.github/workflows/web.yml` provides **Build web artifact**. Run it through **Actions → Build web artifact → Run workflow**. The workflow must first be on the repository's default branch for that entry point to appear. It downloads the pinned official Godot editor and template archive, verifies both against the official SHA-512 manifest, installs the web templates, runs the same Python builder, and uploads `breakfast-balls-web.zip` as an Actions artifact. The archive includes the static website and build manifest. Online play also requires the API source and Redis configuration from this repository; the archive by itself is a local-play website.

The workflow is manual-only and does not publish a site or change hosting settings. It needs no Vercel credentials or Pages permissions. Commits do not automatically change the live game.

## Release verification

Run `BROWSER_CHANNEL=chromium WEB_URL=https://breakfast-balls.vercel.app node tests/web_live_smoke.mjs` from the checkout containing the published `builds/web`. It checks the manifest, splash, nine lobby portraits, secret unlock and a practice shot in a fresh browser profile.

With the browser build served on port 8060, install the locked test dependencies and run the browser journey from a second terminal:

```sh
npm ci
npm run test:web
npm run test:courses
npm run test:mobile
npm run test:online:browser
node tests/web_shell.mjs
```

For the full course check, run `npm run test:courses -- --all`. It selects each course on desktop and phone, rotates the phone with the map open, checks the selected tee and featured holes, opens the yardage book and hits a shot. The exported Augusta National round can also be played by two browser clients with `npm run test:online:browser -- --course=magnolia`.

Use Node.js 22. The test runner uses headless Chrome by default. In Codex Cloud set `BROWSER_CHANNEL=chromium` to use the installed Playwright browser. On loopback URLs the test intercepts the Stripe response locally and checks the exact popup URL without contacting Stripe. `HEADED=1 npm run test:web` shows the browser. `WEB_URL` selects another served build, and `BROWSER_CHANNEL` selects another installed compatible browser channel. Screenshots and the JSON report are written under `test-results/`.

Run the shared-gameplay and web-policy checks with the same Godot executable used for export:

```sh
godot --headless --path . --script res://tests/web_compat_tests.gd
godot --headless --path . --script res://tests/feedback_tests.gd
```

Use the executable's full path in place of `godot` if it is not on `PATH`. The final local verification recorded **76 web compatibility and font checks** and **76 feedback checks**, all with zero failures. The exported-browser journey recorded **72 checks and zero browser errors**, including mouse swings and a complete two-player Pin Challenge. Another **9 launcher checks** passed for keyboard focus, fullscreen, resize, download failure, and unsupported browsers. Its WebGL renderer reported **ANGLE Metal Renderer: Apple M1**, indicating the browser used the hardware graphics path. These are observed functional test results on that machine, not frame-rate benchmarks or a claim about other browsers and devices. Later releases should record their own results.

Check a real player journey in the exported browser game: launch, enter practice, putt/chip/pitch, start a round, charge and release a shot, keep or retry the opening shot, open the scorecard, and return to the clubhouse. Also check window resizing, fullscreen, sound, focus loss during a charged swing, and preference persistence after reloading. Inspect the browser console for engine or WebGL errors. Compare performance on the same hole, view, browser, and hardware; report software-rendered checks separately.

The repository's existing headless gameplay checks still validate shared rules and physics. They do not validate the browser launcher, graphics, audio policy, keyboard focus, or storage behavior. Human playtesting remains the deciding check for swing feel.

## Third-party notices

`web/THIRD_PARTY_NOTICES.txt` retains Godot 4.7.2's complete upstream engine license and copyright notices with source links. The font files retain their own notices under `game/assets/fonts`. Distribute the generated website's `third-party-notices.txt` alongside the game, including both the engine notices and font licenses. Godot's [license guidance](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html) recommends including its upstream copyright file to cover bundled engine dependencies.
