# Breakfast Balls in Codex Cloud

Use **Breakfast Balls** in Codex Cloud for development on desktop and mobile. The [GitHub main branch](https://github.com/smoock/breakfast-balls/tree/main) is the starting point for new work. The active project is the root `project.godot`. Changes in another task or on a Mac become available through Git after you push them.

## Start or resume work

1. In Codex, choose **Cloud** and select **Breakfast Balls**. For a new change, start from the latest `main` on a fresh `codex/<short-description>` branch. To continue unfinished work, resume its task or check out its pushed branch.
2. Check `git status --short --branch` and `git log -1 --oneline`. Preserve any work already in the checkout. Run `npm ci` if dependencies are missing or the lockfile has changed since setup. Reinstall Chromium with `npx playwright install chromium` if Playwright changed.
3. Describe the change and request the applicable checks, a commit, and a push to the feature branch. Ask for a draft pull request if you want one. Review and merge into `main` to include the changes in the next new task.

Cloud development and web exports work without the Mac or its editor integrations. Use local hardware as needed to evaluate graphics, input feel, Blender assets, and performance. To update a clean Mac checkout on `main`, run `git pull --ff-only`.

## Create the reusable environment

In ChatGPT/Codex on web or desktop, open **Settings → Codex Cloud → Environments → Create environment**. Select `smoock/breakfast-balls`, then **Get started**. Name the environment **Breakfast Balls** and keep it private to you. Use this setup request:

> Prepare this repository for mobile Codex development. Use Node.js 22 and Python 3. Run `bash tools/setup_cloud.sh`, then `python3 tools/verify_cloud.py --build-web`. Record `bash tools/setup_cloud.sh` as the install script. Put `$HOME/.local/bin` on PATH for task shells and set BROWSER_CHANNEL=chromium. The Godot version is pinned to 4.7.2 with matching web export templates. Do not deploy production services. Report the test results and any remaining failures before publishing.

The setup script installs the official Linux x86_64 Godot editor and matching single-threaded web templates, verifies the upstream SHA-512 checksums, runs `npm ci`, installs Playwright Chromium, and checks the project. When root or passwordless sudo is available, it also installs browser system libraries; otherwise it uses the base image's libraries. A real Chromium launch verifies those libraries are sufficient. Baseline Godot fixtures use the operating system's cache directory, so setup does not need to create Mac-specific paths.

For restricted networking, enable **Package managers** and allow Playwright's download hosts `cdn.playwright.dev`, `playwright.download.prss.microsoft.com`, and `storage.googleapis.com` (the observed browser archive redirect). GitHub release downloads and npm are covered by the package-manager preset. If a download redirects to another host, add only the host identified by the failed request. Development tests use local services and do not need production payment, Redis, or Vercel credentials.

After the checks finish, review the setup report and select **Publish**. Saving a draft alone does not make it available to mobile tasks. If setup changes later, edit and republish; existing tasks retain their own state. See the [official cloud environment guide](https://learn.chatgpt.com/docs/environments/cloud-environments).

## Commands

```bash
# One-time setup or refresh after tool/dependency changes (Linux only).
bash tools/setup_cloud.sh

# Headless Godot suites plus Node server tests.
python3 tools/verify_cloud.py

# Also produce the portable website in builds/web.
python3 tools/verify_cloud.py --build-web

# Start the local browser/API preview in a separate terminal.
node tools/serve_online.mjs --port 8060

# Actual browser journeys against that preview.
export BROWSER_CHANNEL=chromium WEB_URL=http://127.0.0.1:8060
npm run test:web
npm run test:courses
npm run test:mobile
npm run test:online:browser
```

The verifier discovers the cloud Godot installation without relying on shell PATH changes. Set `GODOT` to a full executable path to use an existing local installation. Browser journeys use software rendering in typical cloud environments and can be slow; their results are functional checks, not GPU benchmarks. Generated builds, `node_modules`, `.godot`, and test output stay outside Git.

Pushing code does not publish a game release. Browser production releases remain a separate, explicitly requested workflow described in `WEB.md` and `ONLINE.md`.
