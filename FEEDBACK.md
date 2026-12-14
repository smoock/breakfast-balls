# Player feedback and the review clubhouse

Players can choose **Send feedback** from the clubhouse, pause menu, or online play. Reports contain a category, title, description, and a small allowlisted game snapshot. Player names, room credentials, and general device logs are excluded. The game saves pending submissions locally and retries delivery; an unpredictable receipt lets the same device read the status of its own reports. The newest three statuses refresh when the form opens.

The owner inbox is **https://breakfast-balls.vercel.app/admin/feedback**. It is responsive for Android Chrome and can be added to the Home Screen. The static sign-in screen is public; all feedback reads, decisions, and notification subscription changes require an owner session. No player account is necessary.

## Owner setup on Android

1. Open `.feedback-local/owner-setup.html` on your Mac. Keep this private; it contains the initial setup and recovery codes.
2. On your phone, open the inbox, expand **First-time setup or account recovery**, and enter the setup code. Create a passkey using your phone's normal device verification.
3. Tap **Enable notifications** and allow Chrome notifications. Use **Send test** to check delivery.
4. Save the recovery code in your password manager. You may add a second passkey from the account section. Recovery replaces existing passkeys and invalidates old sessions. The recovery code is single-use; rotating it requires updating the server hash.

On iPhone, add the inbox to the Home Screen and open it from that icon before enabling notifications. Actual notification delivery depends on OS permissions, connectivity, and Focus settings. Phone enrollment and browser permission must be performed by the owner; automated browser tests use an isolated virtual authenticator and do not enroll a production owner.

## Review and release behavior

The inbox preserves the original report. **Accept as is** approves that description and the displayed acceptance checks. **Accept with changes** approves the edited brief and checks. Every approval records an immutable version and hash. Declining can close an item before work starts. Concurrent or stale decisions fail and require refresh.

Choose **Publish automatically** or **Let me playtest before publishing**. Playtest approval is bound to the exact tested commit. New scope requires a new approval. States are:

`needs_review → approved → implementing → testing → deploying → shipped`

Playtest mode inserts `ready_to_release` before deployment. Failures, expired worker leases, protected changes, and unresolved questions move to `needs_attention`. Declines are terminal. The player sees only their status and release version, never the private brief, worker logs, or receipt credentials.

Web Push fires when an item enters review, needs owner attention, is ready for playtesting, or ships. Redis stores authenticated device subscriptions and a durable notification outbox. The submission request attempts delivery from Vercel even when the Mac is asleep. The local worker retries pending notifications when available. Transient send failures never discard feedback. Expired subscriptions are removed; duplicate deliveries share a notification tag. No email/SMS vendor or notification account is required.

## Local worker and source ownership

The project in this workspace is the source used for web builds. The separate Godot editor project mentioned in AGENTS.md is not automatically rewritten by the worker. Open this workspace's `project.godot` to inspect automated changes.

`tools/feedback_setup.mjs --baseline` snapshots the current source into an independent local Git repository under `.feedback-local/repository`, on `codex/feedback-live`. It preserves the user's existing branch, index, and uncommitted edits. The worker clones each approved request into an agent checkout, then reconstructs a candidate in a second checkout using only permitted changed files. Agent-created Git hooks, root files, and configuration are not copied.

The coding process uses `codex exec --ignore-user-config` with a named native permission profile extending `:workspace`. This single sandbox blocks the entire private worker directory, Vercel credentials, SSH/AWS keys, keychain files, and writes to the canonical source. Active coding checkouts live under `.feedback-workspaces` (owner-only permissions), outside the denied directory so Node can resolve entry-file ancestors. They are archived into the private run folder when finished. An outer `sandbox-exec` wrapper must not surround Codex itself: macOS rejects the nested sandbox before commands execute. Before spending a model run, the controller executes a real Node test file through the sandbox to verify test-file loading, checkout writes, private-file and directory-listing denial, and canonical-source write denial. Trusted test processes retain their separate macOS sandbox. The agent receives a stripped environment without worker, deployment, Redis, or payment secrets. Saved CLI authentication is used for Codex itself. The agent cannot alter the controller's test list or release commands.

Initial automatic release scope is game code/assets, the existing game web shell/online UI, and new regression checks. Backend/authentication changes, dependencies, release tooling, existing regression-test changes, native extensions, and changes exceeding 40 files return for owner attention. This is an explicit release boundary, not a promise that every accepted request can ship unattended.

A single global lease serializes jobs. The worker renews it while running; a crash leaves a visible item requiring review rather than blindly replaying a possibly completed deployment. Each implementation has a 45-minute coding limit; test and publication commands also have timeouts. Logs and a release journal remain in `.feedback-local/jobs/<id>-v<approval>/`.

The trusted controller runs Godot regressions, backend checks, new regression checks, a web export, the real browser journey, and multiplayer journey using isolated local memory storage. It stages a production-configured deployment without moving the live domain, runs a non-mutating practice smoke test, and optionally waits for playtest approval. Only then does it promote that candidate and check the live game. The previous deployment is retained for rollback. Database migrations are outside automatic release scope.

The test sandbox permits metadata traversal through the checkout's ancestor directories so Node can resolve test entry files, while still denying private directory listings and credential contents. Regression coverage starts real Node test subprocesses through this boundary, including symlink denial. Asset imports use one thread to avoid the observed Godot importer crash; this editor setting does not change runtime physics or rendering. Worker failures identify the stage that failed, and the run log records each stage boundary.

Before publishing or synchronizing files, it checks that both the original source baseline and tested candidate are unchanged. Verified source changes are copied back to this workspace, and the separate release repository advances. Production receipt reconciliation handles a lost acknowledgement after a successful release without publishing twice. New downloaded native builds are not automatically distributed; automatic release targets the browser edition.

If you edit the project manually while the worker is active, it will stop a conflicting release. Stop the worker, verify your new baseline, then run setup with `--baseline` and restart it. Do not refresh the baseline while a job is active.

## Commands

Use Node 22 or later, the project's Godot 4.7.2 executable and templates, Chrome, a signed-in Codex CLI, and the pinned Vercel CLI from WEB.md.

```sh
npm ci
node tools/feedback_setup.mjs --vercel /absolute/path/to/current/vercel
node tools/feedback_setup.mjs --publish-env
node tools/feedback_setup.mjs --configure-staging
node tools/feedback_setup.mjs --baseline
node tools/feedback_worker.mjs --once
python3 tools/feedback_worker_service.py install
python3 tools/feedback_worker_service.py status
python3 tools/feedback_worker_service.py stop
```

After repairing an infrastructure failure, stop the service and run `node tools/feedback_worker.mjs --queue-retry <feedback-id>`, then install the service again. Retry preserves the exact existing owner approval and records an activity event. Each retry uses a new checkout and retains earlier logs. Only an approved item in `needs_attention` with no release candidate can be retried this way; uncertain deployments require reconciliation, not replay.

The login service runs while this Mac is logged in, awake, and online. It does not expose a port on the Mac. Feedback and approvals continue online while it is unavailable. The inbox displays the last worker heartbeat.

macOS may ask whether **node** can access **Documents**, where this project is stored. Unlock the Mac and allow that prompt to enable the login service. A launchd process can show “running” while this permission is pending; the inbox heartbeat and `.feedback-local/worker.log` confirm actual startup. This OS permission applies to the Node runtime; the coding agent's additional sandbox remains in effect. If you prefer manual operation, stop the login service and run `node tools/feedback_worker.mjs` from your authorized terminal instead.

Staged deployments retain Vercel account protection. The trusted release checker uses a private automation bypass header, restricted to the candidate's origin; the coding agent never receives this credential. Opening a playtest preview on your phone requires your Vercel account sign-in. The normal review inbox uses its own passkey sign-in.

Private configuration, setup codes, and logs live under `.feedback-local` with restrictive permissions. This directory is ignored by Git and excluded from export/deployment. Deployment settings are server-only: `FEEDBACK_ORIGIN`, `FEEDBACK_SETUP_HASH`, `FEEDBACK_RECOVERY_HASH`, `FEEDBACK_WORKER_TOKEN`, `FEEDBACK_VAPID_PUBLIC_KEY`, and `FEEDBACK_VAPID_PRIVATE_KEY`. Setup sends values to Vercel through stdin and never prints them. The existing Redis server environment is reused.

## Verification

```sh
node --test tests/player_feedback.test.mjs tests/feedback_worker.test.mjs
TEST_MAC_SANDBOX=1 node --test tests/feedback_worker.test.mjs
TEST_CODEX_SANDBOX=1 node --test tests/feedback_worker.test.mjs
godot --headless --path . --script res://tests/player_feedback_tests.gd
node tests/feedback_inbox_journey.mjs
```

The browser journey starts its own isolated local backend, submits through the real exported game, registers and logs in with a virtual WebAuthn authenticator, modifies a brief, approves a tested release, checks a phone viewport, and dispatches a synthetic push event through the actual service worker. It does not prove delivery through Google's or Apple's push network to a physical phone. Use **Send test** on your phone after enrollment for that final check.
