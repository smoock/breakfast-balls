// Two independent browser contexts play the same room through visible controls.
import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import courses from '../game/courses.json' with { type: 'json' };

const url = process.env.WEB_URL || 'http://127.0.0.1:8061';
// St Andrews exercises a repeated pin. Pass --course=magnolia for Augusta.
const courseId = process.argv.find(arg => arg.startsWith('--course='))?.slice('--course='.length) ?? 'st_andrews';
const challenge = courses.find(course => course.id === courseId);
assert(challenge, `Unknown course: ${courseId}`);
const artifacts = new URL('../test-results/', import.meta.url);
await mkdir(artifacts, { recursive: true });
// Opt-in for CPU-only Linux runners. Mesa's no-op driver runs the exported game
// and real browser inputs but does not draw pixels or produce useful screenshots.
const noRaster = process.env.GALLIUM_NOOP === '1';
if (noRaster) console.log('Functional run only: Mesa rasterization disabled.');
const browser = await chromium.launch({
  channel: process.env.BROWSER_CHANNEL || 'chrome', headless: process.env.HEADED !== '1',
  ...(noRaster && {
    args: ['--use-gl=angle', '--use-angle=gl-egl', '--ignore-gpu-blocklist'],
    env: { ...process.env, EGL_PLATFORM: 'surfaceless', LIBGL_ALWAYS_SOFTWARE: '1' },
  }),
});
// The guest can switch between desktop and phone controls without leaving the room.
const contexts = await Promise.all([browser.newContext(), browser.newContext({ hasTouch: true })]);
const pages = await Promise.all(contexts.map(context => context.newPage()));
const errors = [];
const checks = [];
let watchedFlight = false;
async function observe(index, page) {
  page.setDefaultTimeout(90000);
  await page.setViewportSize({ width: 1440, height: 1000 });
  page.on('pageerror', error => errors.push(`seat ${index}: ${error.message}`));
  page.on('response', async response => {
    if (response.url().endsWith('/api/room') && response.status() >= 400) {
      const body = await response.json().catch(() => ({}));
      console.log(`ROOM seat ${index + 1}: ${response.status()} ${body.error || ''} ${body.message || ''}`);
    }
  });
  page.on('console', message => {
    if (message.type() === 'error') errors.push(`seat ${index}: ${message.text()}`);
  });
}
await Promise.all(pages.map((page, index) => observe(index, page)));
const host = pages[0];
let guest = pages[1];
const state = page => page.evaluate(() => window.__breakfastBallsState);
const pass = label => { checks.push(label); console.log('PASS', label); };
async function wait(page, predicate, argument = null) {
  await page.waitForFunction(predicate, argument, { timeout: 90000 });
}
async function settledPair(expected, seat) {
  await Promise.all(pages.map(page => wait(page, ({ expected, seat }) => {
    const s = window.__breakfastBallsState;
    return s?.online_active && s.state === expected && s.player_index === seat && !s.online_pending
      && s.music_track === `${s.course_id}-${String(s.hole_number).padStart(2, '0')}`;
  }, { expected, seat })));
  // Wait for the saved revision to reach both clients, not just predicted visuals.
  const revision = (await state(pages[seat])).online_revision;
  await wait(pages[1 - seat], revision => window.__breakfastBallsState?.online_revision === revision, revision);
  const snapshots = await Promise.all(pages.map(state));
  for (const snapshot of snapshots) {
    assert.equal(snapshot.course_id, challenge.id);
    assert.deepEqual(snapshot.round_holes, challenge.challenge);
    assert.equal(snapshot.hole_index, challenge.challenge[snapshot.round_position]);
    assert.equal(snapshot.round_tees, 0);
  }
  assert.deepEqual(snapshots[0].player_strokes, snapshots[1].player_strokes);
  assert.deepEqual(snapshots[0].player_scores, snapshots[1].player_scores);
  assert.deepEqual(snapshots[0].ball, snapshots[1].ball);
}
async function swing(seat, skipResult = false) {
  const player = pages[seat];
  const watcher = pages[1 - seat];
  await wait(player, () => window.__breakfastBallsState?.online_can_act && !window.__breakfastBallsState?.online_pending);
  const before = (await state(player)).online_revision;
  await player.locator('#canvas').focus();
  await player.keyboard.down('Space');
  await wait(player, () => window.__breakfastBallsState?.charge > 0.3);
  await player.keyboard.up('Space');
  // A delayed spectator can get the result or next turn on their first poll.
  // Compare positions at the next stable checkpoint, not during auto-advance.
  await Promise.all([
    wait(watcher, previous => {
      const s = window.__breakfastBallsState;
      return s?.online_revision > previous && (s.state === 'flight' || s.online_revision > previous + 1);
    }, before).then(async () => {
      if ((await state(watcher)).state === 'flight') watchedFlight = true;
    }),
    (async () => {
      await wait(player, () => window.__breakfastBallsState?.state === 'flight');
      await wait(player, () => {
        const s = window.__breakfastBallsState;
        return s?.state === 'result' && !s.online_pending && s.online_result_delay > 0;
      });
      if (skipResult) await advance(seat);
    })(),
  ]);
  await settledPair(seat ? 'scorecard' : 'aim', 1);
  assert.equal((await state(watcher)).online_revision, before + 3);
  pass(`seat ${seat + 1} swings and both clients agree after ${skipResult ? 'Enter' : 'automatic advance'}`);
}
async function advance(seat) {
  await pages[seat].locator('#canvas').focus();
  await pages[seat].keyboard.press('Enter');
}

async function checkPhoneSpectator() {
  const desktop = guest.viewportSize();
  const before = await state(guest);
  await guest.setViewportSize({ width: 390, height: 844 });
  for (const view of [1, 2, 0]) {
    await wait(guest, () => {
      const s = window.__breakfastBallsState;
      const box = document.getElementById('canvas').getBoundingClientRect();
      return s?.mobile_layout && s.touch_targets.overview &&
        Math.abs(box.width / box.height - s.hud_size[0] / s.hud_size[1]) < 0.03;
    });
    const { hud_size: [width, height], touch_targets } = await state(guest);
    const [x, y, w, h] = touch_targets.overview;
    const box = await guest.locator('#canvas').boundingBox();
    assert(x >= 0 && y >= 0 && x + w <= width && y + h <= height, 'camera control fits the phone');
    assert(h * box.height / height >= 40, 'spectator control is large enough to tap');
    await guest.touchscreen.tap(box.x + (x + w / 2) * box.width / width, box.y + (y + h / 2) * box.height / height);
    await wait(guest, expected => window.__breakfastBallsState?.online_view === expected, view);
    assert.equal((await state(host)).online_view, 0);
  }
  pass('tapping the phone spectator control cycles three views independently of the golfer');

  const react = guest.locator('#online-react');
  const options = guest.locator('#online-reactions');
  const messages = ['Nice shot!', 'Get in!', 'Fore!', 'Breakfast Ball?'];
  // Send the previously tested desktop reaction last so an old cheer cannot satisfy the check.
  for (const index of [1, 2, 3, 0]) {
    await react.tap();
    await options.waitFor();
    assert.equal(await react.getAttribute('aria-expanded'), 'true');
    assert.equal(await guest.locator('#online-dialog').isVisible(), false);
    assert.deepEqual(await options.locator('button').allTextContents(), messages);
    if (index === 1 && !noRaster) {
      await guest.screenshot({ path: fileURLToPath(new URL('online-phone-reactions.png', artifacts)) });
    }
    await options.locator(`button[data-reaction="${index}"]`).tap();
    await options.waitFor({ state: 'hidden' });
    assert.equal(await react.getAttribute('aria-expanded'), 'false');
    await guest.locator('#canvas:focus').waitFor();
    await host.locator('#online-cheers > div').filter({ hasText: 'BRAVO' }).filter({ hasText: messages[index] }).waitFor();
  }
  await guest.setViewportSize(desktop);
  await wait(guest, () => window.__breakfastBallsState?.mobile_layout === false);
  await settledPair('aim', 0);
  assert.equal((await state(guest)).online_revision, before.online_revision);
  pass('all four phone reactions reach the golfer and return focus without changing the turn');
}

try {
  await host.goto(url);
  await host.locator('#play-online').click();
  const picker = host.locator('#online-golfer');
  assert.equal(await picker.locator('option').count(), 8);
  for (const id of [5, 0, 6, 0, 5]) await picker.selectOption(String(id));
  assert.equal(await picker.inputValue(), '8');
  assert.equal(await picker.locator('option:checked').textContent(), 'Bengal Benedict');
  const stats = host.locator('#online-golfer-stats');
  assert.equal(await stats.locator('[role="meter"][aria-valuenow="10"]').count(), 5);
  await stats.locator('img').evaluate(image => image.decode());
  await host.screenshot({ path: fileURLToPath(new URL('online-unlocked.png', artifacts)) });
  pass('the online picker unlocks Bengal Benedict with five maxed stats');
  await host.locator('#online-name').fill('ALPHA');

  const selector = host.locator('#online-course');
  const detail = host.locator('#online-course-detail');
  assert.deepEqual(await selector.locator('option').allTextContents(), courses.map(course => course.name));
  assert.equal(await selector.inputValue(), 'magnolia');
  assert.equal(await selector.locator('option:checked').textContent(), 'Augusta National');
  await host.locator('#online-holes').selectOption('18');
  assert((await detail.innerText()).includes('7,565 yd · Masters'));
  await host.locator('#online-tees').selectOption('1');
  assert((await detail.innerText()).includes('6,365 yd · Member'));
  await host.locator('#online-holes').selectOption('9');
  await host.locator('#online-nine').selectOption('1');
  for (const course of courses) {
    await selector.selectOption(course.id);
    const yards = course.holes.slice(9).reduce((sum, hole) => sum + hole[3], 0);
    assert((await detail.innerText()).includes(yards.toLocaleString('en-US') + ' yd'));
    assert.deepEqual(await host.locator('#online-tees option').allTextContents(), course.tees.map(name => name + ' tees'));
    await host.locator('#online-preview').click();
    assert.equal(await host.locator('#online-map-title').textContent(), course.name);
    await host.locator('#online-map-image').evaluate(img => img.decode());
    assert.equal(await host.locator('#online-map-image').getAttribute('src'), `course-${course.id}.png`);
    await host.locator('#online-map-close').click();
  }
  await host.locator('#online-holes').selectOption('3');
  await host.locator('#online-trio').selectOption('1');
  await selector.selectOption('sawgrass');
  assert((await detail.innerText()).includes('16–18'));
  pass('all six online scorecards, tee choices, map previews and the selected featured route use course data');
  await selector.selectOption(challenge.id);
  await host.locator('#online-mode').selectOption('2');
  assert.equal(await host.locator('#online-tees').inputValue(), '0');
  assert.equal(await host.locator('#online-trio').isVisible(), false);
  await host.locator('#online-create').click();
  await host.locator('#online-room-code').waitFor({ state: 'visible' });
  const code = (await host.locator('#online-room-code').textContent()).trim();
  console.log('Room created; joining second browser.');
  assert.match(code, /^[A-Z2-9]{6}$/);
  const invite = new URL(url);
  invite.searchParams.set('room', code);
  await guest.goto(invite.href);
  await guest.locator('#online-name').fill('GUEST');
  assert.equal(await guest.locator('#online-create').isVisible(), false);
  await guest.locator('#online-name').press('Enter');
  await guest.locator('#online-room-code').waitFor();
  assert.equal(await guest.locator('#online-room-code').textContent(), code);
  const pinYards = challenge.challenge.reduce((sum, index) => sum + challenge.holes[index][2], 0);
  for (const page of pages) {
    const summary = await page.locator('#online-round-summary').innerText();
    assert(summary.includes(challenge.name));
    assert(summary.includes(challenge.tees[0] + ' tees'));
    assert(summary.includes(pinYards + ' yd'));
    assert(summary.includes('Pins ' + challenge.challenge.map(index => index + 1).join(', ')));
  }
  await guest.locator('#online-room-preview').click();
  await guest.locator('#online-map-image').evaluate(img => img.decode());
  assert.equal(await guest.locator('#online-map-title').textContent(), challenge.name);
  await guest.locator('#online-map-close').click();
  pass(`both players see ${challenge.name} and the same pins in the lobby`);
  await host.locator('#online-start:enabled').waitFor();
  assert.match(await host.locator('#online-roster').innerText(), /GUEST/);
  pass('pressing Enter on an invite joins the intended room');
  await guest.locator('#online-lobby-leave').click();
  await guest.waitForURL(url => !url.searchParams.has('room'));
  await host.locator('#online-start:disabled').waitFor();
  assert.equal(await host.locator('#online-roster li').count(), 1);
  pass('leaving the lobby frees the seat and prevents starting alone');

  await guest.goto(invite.href);
  assert.equal(await guest.locator('#online-golfer option[value="8"]').count(), 0);
  await guest.locator('#online-name').fill('BRAVO');

  const profile = guest.locator('#online-golfer-stats');
  const firstStats = await profile.innerText();
  await guest.locator('#online-golfer').selectOption('7');
  assert.equal(await profile.getByRole('meter').count(), 5);
  assert.notEqual(await profile.innerText(), firstStats);
  pass('invite shows the selected golfer’s abilities');
  await guest.locator('#online-remember').check();
  assert.equal(await guest.locator('#online-code').inputValue(), code);
  await guest.locator('#online-join').click();
  await host.locator('#online-start').waitFor({ state: 'visible' });
  await host.waitForFunction(() => !document.getElementById('online-start').disabled);
  await host.locator('#online-start').click();
  console.log('Starting the shared round.');
  await settledPair('aim', 0);
  for (const page of pages) {
    assert.equal((await state(page)).golfer, 8);
    assert.deepEqual((await state(page)).golfer_ratings, [10, 10, 10, 10, 10]);
  }
  pass('the second browser sees Bengal on the tee without unlocking him');
  assert.equal((await state(host)).online_seat, 0);
  assert.equal((await state(guest)).online_seat, 1);
  pass('invite link joins a second independent browser and starts a shared round');

  const opening = await state(host);
  await host.locator('#canvas').focus();
  await host.keyboard.press('e');
  await wait(host, club => window.__breakfastBallsState?.club !== club, opening.club);
  await wait(guest, club => window.__breakfastBallsState?.club === club, (await state(host)).club);
  pass('spectator sees the new club before the swing');
  await guest.locator('#canvas').focus();
  for (const view of [1, 2, 0]) {
    await guest.keyboard.press('v');
    await wait(guest, expected => window.__breakfastBallsState?.online_view === expected, view);
  }
  assert.equal((await state(host)).online_view, 0);
  pass('spectator can cycle all three local camera views');
  await guest.locator('#online-reactions button[data-reaction="0"]').click();
  await host.locator('#online-cheers').getByText(/Nice shot/i).waitFor();
  assert.match(await host.locator('#online-cheers').textContent(), /BRAVO/);
  assert.equal((await state(host)).online_revision, opening.online_revision);
  pass('reaction reaches the other player without advancing the round');
  await checkPhoneSpectator();

  await guest.locator('#canvas').focus();
  await guest.keyboard.down('Space');
  await guest.waitForTimeout(600);
  await guest.keyboard.up('Space');
  await guest.keyboard.press('Enter');
  assert.equal((await state(guest)).strokes, 0);
  assert.equal((await state(guest)).keyboard_charge, false);
  pass('watching player cannot swing or advance someone else’s turn');

  await host.locator('#canvas').focus();
  await host.keyboard.down('Space');
  await wait(host, () => window.__breakfastBallsState?.charge > 0.1);
  await host.locator('#canvas').evaluate(canvas => canvas.blur());
  await wait(host, () => !window.__breakfastBallsState?.keyboard_charge);
  await host.keyboard.up('Space');
  assert.equal((await state(host)).state, 'aim');
  assert.equal((await state(host)).strokes, 0);
  pass('focus loss cancels an unfinished online swing without pausing the room');

  for (let hole = 0; hole < 3; hole++) {
    const tee = await state(host);
    assert.equal(tee.pin_target_feet, 0);
    assert.equal(tee.multiplayer_hint, '');
    await swing(0, hole === 1);
    const [watching, takingShot] = await Promise.all(pages.map(state));
    assert.match(takingShot.online_recap, /ALPHA/);
    assert.equal(watching.multiplayer_hint, takingShot.multiplayer_hint);
    assert.equal(watching.pin_target_feet, takingShot.pin_target_feet);
    const points = Number(takingShot.online_recap.match(/(\d+) POINTS/)?.[1]);
    assert(Number.isInteger(points));
    assert.equal(takingShot.pin_target_feet, Math.max(0, 99 - points));
    if (points < 99) assert(takingShot.multiplayer_hint.includes(`within ${99 - points} ft`));
    else assert.match(takingShot.multiplayer_hint, /Ace to (lead|tie)/);
    pass(`both golfers see the target to beat the opening score on pin ${hole + 1}`);
    if (hole === 0) {
      const before = await state(guest);
      await guest.reload();
      await wait(guest, () => window.__breakfastBallsState?.online_active && window.__breakfastBallsState?.state === 'aim');
      await settledPair('aim', 1);
      const after = await state(guest);
      assert.equal(after.online_seat, 1);
      assert.equal(after.online_revision, before.online_revision);
      assert.deepEqual(after.player_strokes, before.player_strokes);
      assert.equal(after.multiplayer_hint, before.multiplayer_hint);
      assert.equal(after.pin_target_feet, before.pin_target_feet);
      pass('refresh reconnects to the same seat and saved turn');

      await contexts[0].setOffline(true);
      await host.waitForFunction(() => /connect|offline|retry/i.test(document.getElementById('online-bar-status').textContent), null, { timeout: 20000 });
      await contexts[0].setOffline(false);
      await host.waitForFunction(() => !/reconnect|offline/i.test(document.getElementById('online-bar-status').textContent), null, { timeout: 30000 });
      pass('temporary network interruption reconnects without losing the round');

      await guest.locator('#online-leave').click();
      await guest.waitForURL(url => !url.searchParams.has('room'));
      await guest.close();
      await host.locator('#online-cover').click();
      await wait(host, () => {
        const s = window.__breakfastBallsState;
        return s?.online_can_act && s.online_cover === 0 && s.player_index === 1;
      });
      guest = pages[1] = await contexts[1].newPage();
      await observe(1, guest);
      await guest.goto(url);
      await guest.locator('#play-online').click();
      await guest.locator('#online-resume-room').click();
      await settledPair('aim', 1);
      assert.equal((await state(guest)).online_can_act, false);
      await guest.locator('#online-reclaim').click();
      await wait(guest, () => window.__breakfastBallsState?.online_can_act);
      await settledPair('aim', 1);
      assert.equal((await state(host)).online_can_act, false);
      assert.equal((await state(guest)).online_seat, 1);
      assert.deepEqual((await state(guest)).player_strokes, before.player_strokes);
      pass('away golfer resumes in a new tab and reclaims the covered turn');
    }
    await swing(1);
    pass(`both golfers share the scorecard for pin ${hole + 1}`);
    await advance(1);
    await settledPair(hole === 2 ? 'finished' : 'aim', hole === 2 ? 1 : 0);
  }
  pass('both computers finish the full three-hole Pin Challenge');
  assert.ok(watchedFlight, 'the other player should see ball flight during the round');
  pass('spectator saw a live ball flight during the round');
  const final = await Promise.all(pages.map(state));
  assert.equal(final[0].player_scores[0].length, 3);
  assert.deepEqual(final[0].player_scores, final[1].player_scores);
  if (!noRaster) {
    for (const [seat, page] of pages.entries()) {
      await page.screenshot({ path: fileURLToPath(new URL(`online-seat-${seat + 1}.png`, artifacts)) });
    }
  }
  assert.equal(await guest.locator('#online-rematch').isVisible(), false);
  await guest.locator('#online-room-details').click();
  await guest.locator('#online-dialog[open]').waitFor();
  await host.locator('#online-rematch').click();
  await settledPair('aim', 0);
  await guest.locator('#online-dialog').waitFor({ state: 'hidden' });
  await guest.locator('#canvas:focus').waitFor();
  pass('the rematch closes the guest’s open room details and restores game focus');
  for (const [seat, page] of pages.entries()) {
    const start = await state(page);
    assert.equal(await page.locator('#online-bar-code').textContent(), code);
    assert.equal(start.online_seat, seat);
    assert.deepEqual(start.player_tags, ['ALPHA', 'BRAVO']);
    assert.deepEqual(start.player_scores, [[], []]);
    assert.deepEqual(start.player_strokes, [0, 0]);
  }
  pass('host starts a clean rematch with the same golfers and room');
  // Offline simulation intentionally creates failed network console messages.
  const unexpectedErrors = errors.filter(error => !/ERR_INTERNET_DISCONNECTED|Failed to fetch|net::ERR_NETWORK_CHANGED/.test(error));
  assert.deepEqual(unexpectedErrors, []);
  await writeFile(new URL('online-report.json', artifacts), JSON.stringify({ url, noRaster, checks, final, errors }, null, 2));
  console.log(`ONLINE_JOURNEY: ${checks.length} checks passed.`);
} catch (error) {
  console.error('STATES', JSON.stringify(await Promise.all(pages.map(page => state(page).catch(() => null)))));
  console.error('ERRORS', errors);
  for (const [seat, page] of pages.entries()) {
    if (noRaster || page.isClosed()) continue;
    await page.screenshot({ path: fileURLToPath(new URL(`online-failure-${seat + 1}.png`, artifacts)) }).catch(() => {});
  }
  throw error;
} finally {
  await browser.close();
}
