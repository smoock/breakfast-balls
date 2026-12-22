// Real browser inputs against the exported game; snapshots are observation only.
import assert from 'node:assert/strict';
import { pressMenu } from './menu_actions.mjs';
import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const baseURL = process.env.WEB_URL || 'http://127.0.0.1:8060';
const output = new URL('../test-results/', import.meta.url);
const artifactPath = name => fileURLToPath(new URL(name, output));
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome', headless: process.env.HEADED !== '1' });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
// Local checks still require both real popups and the exact URL, without contacting Stripe.
if (['localhost', '127.0.0.1', '[::1]'].includes(new URL(baseURL).hostname)) {
  await page.context().route('https://donate.stripe.com/**', route =>
    route.fulfill({ contentType: 'text/html', body: '<title>Local checkout fixture</title>' }));
}
const errors = [];
const checks = [];
const musicRequests = [];
page.on('request', request => {
  if (request.url().endsWith('.ogg')) musicRequests.push(new URL(request.url()).pathname);
});
page.on('pageerror', error => errors.push(error.message));
page.on('console', msg => {
  if (msg.type() === 'error') errors.push(msg.text());
});
const snapshot = () => page.evaluate(() => window.__breakfastBallsState);
async function waitFor(predicate, label, timeout = 90000) {
  await page.waitForFunction(predicate, null, { timeout });
  if (label) { checks.push(label); console.log(`PASS ${label}`); }
}
async function state(value, label = value) {
  await page.waitForFunction(value => window.__breakfastBallsState?.state === value, value, { timeout: 90000 });
  if (label) { checks.push(label); console.log(`PASS ${label}`); }
}
async function clickGame(x, y) {
  const box = await page.locator('#canvas').boundingBox();
  assert(box, 'canvas has a visible layout box');
  await page.mouse.click(box.x + x * box.width / 1280, box.y + y * box.height / 800);
}
async function captureClubhouse(filename) {
  await page.locator('#landing').waitFor({ state: 'hidden' });
  await page.mouse.move(0, 0);
  // The game publishes its state before the corresponding canvas draw.
  await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
  await page.screenshot({ path: artifactPath(filename) });
}
async function key(key) { await page.keyboard.press(key); }
async function swing(duration = 600) {
  await page.keyboard.down('Space');
  await waitFor(() => window.__breakfastBallsState?.keyboard_charge, 'Space starts charging');
  await page.waitForTimeout(duration);
  await page.keyboard.up('Space');
  await state('flight', 'release launches the ball');
  await key('f');
  await state('result', 'shot physically settles at a result');
}
async function leaveRound() {
  await key('Escape');
  await state('pause');
  await clickGame(640, 486);
  await state('menu', 'return to clubhouse');
}
async function launch() {
  await page.getByRole('button', { name: /play.*(browser|golf)|tee off|let.s play|enter.*clubhouse/i }).first().click();
  await state('menu', 'web engine loads into the clubhouse');
  // Keep gameplay input on the canvas, without clicking a game action.
  await page.locator('#canvas').focus();
}

try {
  await page.goto(baseURL);
  await page.screenshot({ path: artifactPath('web-launcher.png'), fullPage: true });
  await launch();
  await waitFor(() => window.__breakfastBallsState?.music_track === 'magnolia_morning', 'original clubhouse theme');
  assert.deepEqual(musicRequests, [], 'hole music is not downloaded at launch');
  await waitFor(() => window.__breakfastBallsState?.donate_visible, 'donation available in clubhouse');
  await captureClubhouse('web-clubhouse.png');
  const homeCheckoutPromise = page.waitForEvent('popup');
  await pressMenu(page, 'donate');
  const homeCheckout = await homeCheckoutPromise;
  await homeCheckout.waitForURL('https://donate.stripe.com/3cI00i4Tp9umac5fI32VG00');
  await homeCheckout.close();
  await page.bringToFront();
  await state('menu', 'home Donate opens checkout and preserves the clubhouse');
  const gl = await page.evaluate(() => {
    const gl = document.getElementById('canvas').getContext('webgl2');
    const ext = gl?.getExtension('WEBGL_debug_renderer_info');
    return { renderer: gl?.getParameter(ext ? ext.UNMASKED_RENDERER_WEBGL : gl.RENDERER),
      vendor: gl?.getParameter(ext ? ext.UNMASKED_VENDOR_WEBGL : gl.VENDOR) };
  });
  console.log('RENDERER', JSON.stringify(gl));

  const secretOption = page.locator('#online-golfer option[value="8"]');
  assert.equal(await secretOption.count(), 0);
  await pressMenu(page, 'golfers');
  for (const [pick, golfer] of [[5,5], [0,0], [6,6], [0,0], [5,8]]) {
    await pressMenu(page, `golfer:${pick}`);
    await page.waitForFunction(id => window.__breakfastBallsState.golfer === id, golfer);
  }
  assert.equal(await secretOption.textContent(), 'Bengal Benedict');
  assert.deepEqual((await snapshot()).golfer_ratings, [10,10,10,10,10]);
  await captureClubhouse('web-unlocked.png');

  // An immediate reload must preserve both the unlock and swing guidance.
  await pressMenu(page, 'home');
  await pressMenu(page, 'settings');
  await waitFor(() => window.__breakfastBallsState?.settings_open, 'open browser settings');
  await waitFor(() => window.__breakfastBallsState?.donate_visible === false, 'settings hides home donation');
  await pressMenu(page, 'sound');
  await waitFor(() => window.__breakfastBallsState.music_track === '', 'mute the clubhouse');
  await pressMenu(page, 'sound');
  await waitFor(() => window.__breakfastBallsState.music_track === 'magnolia_morning', 'restore the theme');
  await clickGame(755, 238);
  await waitFor(() => window.__breakfastBallsState?.input_style === 1, 'save mouse guidance');
  await clickGame(840, 670);
  await waitFor(() => !window.__breakfastBallsState.settings_open, 'close settings before reloading');
  await page.reload();
  assert.equal(await secretOption.count(), 1, 'online picker remembers Bengal before the engine starts');
  await launch();
  assert.equal(await secretOption.count(), 1, 'loading game preferences does not duplicate the option');
  await pressMenu(page, 'golfers');
  await pressMenu(page, 'golfer:8');
  await waitFor(() => window.__breakfastBallsState?.golfer === 8, 'secret golfer is selectable after reload');
  assert.equal((await snapshot()).input_style, 1, 'browser preference survives reload');
  checks.push('browser preference survives reload');

  // Repeatable short-game scenes reached through the visible clubhouse button.
  await pressMenu(page, 'home');
  await pressMenu(page, 'practice');
  await state('aim', 'practice entered through the menu');
  await waitFor(() => window.__breakfastBallsState.music_track === 'magnolia-14', 'Chinese Fir music in practice');
  assert.equal((await snapshot()).golfer, 8);
  await page.screenshot({ path: artifactPath('web-bengal-practice.png') });
  assert.equal((await snapshot()).donate_visible, false, 'donation hidden in practice');
  assert.equal((await snapshot()).practice_station, 0);
  assert.equal((await snapshot()).club, 13);
  await clickGame(1140, 275);
  await waitFor(() => window.__breakfastBallsState?.book_open && window.__breakfastBallsState?.green_detail, 'click opens the large putting plan');
  await clickGame(645, 383);
  await waitFor(() => window.__breakfastBallsState?.planned_power > 0, 'illustrated map sets a shot plan');
  await page.screenshot({ path: artifactPath('web-plan-book.png') });
  await key('Space');
  assert.equal((await snapshot()).strokes, 0, 'consulting the book keeps the ball at its lie');
  await key('Escape');
  await waitFor(() => !window.__breakfastBallsState?.book_open && window.__breakfastBallsState?.state === 'aim', 'Escape returns to the same shot');
  await clickGame(698, 731);
  await waitFor(() => Math.abs(window.__breakfastBallsState?.planned_power - 0.59) < 0.001, 'power ruler selects 59 percent');
  await key('ArrowDown');
  await waitFor(() => Math.abs(window.__breakfastBallsState?.planned_power - 0.58) < 0.001, 'one percent power adjustment');
  await page.screenshot({ path: artifactPath('web-planned-putt.png') });
  const origin = (await snapshot()).ball;
  await swing(550);
  assert.notDeepEqual((await snapshot()).ball, origin, 'ball moved physically');
  await key('r');
  await state('aim', 'R retries a practice shot');
  assert(Math.abs((await snapshot()).planned_power - 0.58) < 0.001, 'practice retry remembers the target');
  await key('c');
  await waitFor(() => window.__breakfastBallsState?.planned_power === 0, 'clear power mark');
  const retry = (await snapshot()).ball;
  assert(Math.hypot(retry.x - origin.x, retry.z - origin.z) < 0.01, 'retry returns to origin');
  for (const station of [1, 2]) {
    await key(String(station + 1));
    await page.waitForFunction(index => window.__breakfastBallsState?.practice_station === index, station);
    await swing(550);
    await page.screenshot({ path: artifactPath(`web-practice-${station}.png`) });
    await key('r'); await state('aim');
  }

  // Mouse/trackpad swing uses the same visible gold swing pad as the native game.
  const padBox = await page.locator('#canvas').boundingBox();
  const padPoint = (x, y) => ({ x: padBox.x + x * padBox.width / 1280, y: padBox.y + y * padBox.height / 800 });
  const top = padPoint(1100, 607);
  const bottom = padPoint(1100, 680);
  await page.mouse.move(top.x, top.y);
  await page.mouse.down();
  await waitFor(() => window.__breakfastBallsState?.dragging, 'mouse starts a swing on the gold pad');
  await page.mouse.move(bottom.x, bottom.y, { steps: 8 });
  await page.mouse.move(top.x, top.y, { steps: 8 });
  await page.mouse.up();
  await state('flight', 'mouse release launches a shot');
  await state('result', 'mouse shot settles');
  await key('r'); await state('aim');

  // Lost focus must cancel a charged shot; key release after returning cannot fire it.
  await page.keyboard.down('Space');
  await waitFor(() => window.__breakfastBallsState?.charge > 0.1, 'charge before focus loss');
  await page.locator('#canvas').evaluate(canvas => canvas.blur());
  await state('pause', 'focus loss pauses the game');
  assert.equal((await snapshot()).keyboard_charge, false);
  await page.keyboard.up('Space');
  await clickGame(640, 370);
  await state('aim', 'resume does not fire a stale shot');
  assert.equal((await snapshot()).strokes, 0);
  await page.setViewportSize({ width: 1024, height: 768 });
  await page.locator('#canvas').focus();
  const resized = await page.locator('#canvas').boundingBox();
  assert(resized.width <= 1024 && resized.height <= 768, 'canvas fits the viewport');
  await page.screenshot({ path: artifactPath('web-resized.png') });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await leaveRound();
  await waitFor(() => window.__breakfastBallsState.music_track === 'magnolia_morning', 'return to clubhouse music');
  assert.deepEqual(musicRequests, ['/magnolia-14.ogg'], 'station changes and retries reuse the same track');

  // Confirm each player keeps their golfer when switching tabs.
  await pressMenu(page, 'golfers');
  await pressMenu(page, 'players:2');
  await waitFor(() => window.__breakfastBallsState?.player_count === 2, 'show both player tabs');
  await pressMenu(page, 'golfer:2');
  await waitFor(() => window.__breakfastBallsState?.golfer === 2, 'choose Rory for player one');
  await pressMenu(page, 'slot:1');
  await waitFor(() => window.__breakfastBallsState?.golfer === 1, 'switch to player two');
  await pressMenu(page, 'golfer:5');
  await waitFor(() => window.__breakfastBallsState?.golfer === 5, 'choose Bready for player two');
  await pressMenu(page, 'slot:0');
  await waitFor(() => window.__breakfastBallsState?.golfer === 2, 'player one keeps Rory');
  await pressMenu(page, 'slot:1');
  await waitFor(() => window.__breakfastBallsState?.golfer === 5, 'player two keeps Bready');
  await captureClubhouse('web-golfers.png');
  await pressMenu(page, 'players:1');
  await waitFor(() => window.__breakfastBallsState?.player_count === 1 && window.__breakfastBallsState.golfer === 2,
    'return to a solo round with player one');
  await pressMenu(page, 'home');
  await pressMenu(page, 'setup');
  await pressMenu(page, 'holes:9');
  await waitFor(() => window.__breakfastBallsState?.round_length === 9, 'choose nine holes');
  await pressMenu(page, 'nine:1');
  await waitFor(() => window.__breakfastBallsState?.nine_side === 1, 'choose the back nine');
  await pressMenu(page, 'holes:3');
  await waitFor(() => window.__breakfastBallsState?.round_length === 3, 'return to three holes');

  // Original round journey, including scorecard and opening-shot Breakfast Ball.
  await pressMenu(page, 'trio:1');
  await waitFor(() => window.__breakfastBallsState?.amen_corner, 'choose Amen Corner');
  await key('Enter'); await state('name_entry', 'start normal round');
  await key('Enter'); await state('aim', 'confirm player name');
  assert.equal((await snapshot()).hole_number, 11, 'the trio begins on White Dogwood');
  await page.locator('#canvas').screenshot({ path: artifactPath('web-tee.png') });
  await key('v'); await waitFor(() => window.__breakfastBallsState.overview, 'scout the approach');
  await key('v'); await waitFor(() => !window.__breakfastBallsState.overview, 'return to address');
  await key('Tab'); await state('scorecard', 'Tab opens scorecard without moving browser focus');
  assert.equal(await page.evaluate(() => document.activeElement?.id), 'canvas');
  await key('Enter'); await state('aim', 'return from scorecard');
  await swing(650);
  assert.equal((await snapshot()).breakfast_offer, true, 'first tee shot offers Breakfast Ball');
  await key('b'); await state('aim', 'Breakfast Ball returns to tee');
  assert.equal((await snapshot()).strokes, 0);
  await swing(550);
  assert.equal((await snapshot()).breakfast_offer, false, 'Breakfast Ball cannot repeat');
  await key('Enter'); await state('aim', 'continue from shot result');
  await leaveRound();

  // Finish the entire three-pin mode through player inputs, not state injection.
  await pressMenu(page, 'setup');
  await pressMenu(page, 'players:2');
  await waitFor(() => window.__breakfastBallsState?.player_count === 2, 'select two-player hot-seat play');
  await pressMenu(page, 'mode:2');
  await waitFor(() => window.__breakfastBallsState?.mode === 2, 'select Pin Challenge');
  await key('Enter'); await state('name_entry');
  await key('Enter');
  await page.waitForTimeout(350);
  await key('Enter'); await state('aim');
  for (let hole = 0; hole < 3; hole++) {
    await waitFor(() => {
      const s = window.__breakfastBallsState;
      return s.music_track === `${s.course_id}-${String(s.hole_number).padStart(2, '0')}`;
    }, `music follows pin ${hole + 1}`);
    await swing(650);
    await key('Enter'); await state('aim', 'pass controls to player two');
    assert.equal((await snapshot()).player_index, 1);
    await swing(650);
    await key('Enter'); await state('scorecard', `pin ${hole + 1} scorecard`);
    assert.equal((await snapshot()).donate_visible, false, 'donation hidden between holes');
    await key('Enter');
    await state(hole === 2 ? 'finished' : 'aim', hole === 2 ? 'finish complete Pin Challenge' : 'next pin');
  }
  await page.screenshot({ path: artifactPath('web-challenge-finished.png') });
  await waitFor(() => window.__breakfastBallsState?.donate_visible, 'donation available on final results');
  const scoresBeforeCheckout = (await snapshot()).player_scores;
  const checkoutPromise = page.waitForEvent('popup');
  await clickGame(1082, 695);
  const checkout = await checkoutPromise;
  await checkout.waitForURL('https://donate.stripe.com/3cI00i4Tp9umac5fI32VG00');
  checks.push('Donate opens the configured Stripe URL in a separate tab (no payment submitted)');
  await checkout.close();
  await page.bringToFront();
  await state('finished', 'closing checkout preserves final results');
  assert.deepEqual((await snapshot()).player_scores, scoresBeforeCheckout);
  await clickGame(988, 615);
  await state('menu', 'skip donation and return to clubhouse');
  await waitFor(() => window.__breakfastBallsState?.donate_visible, 'donation returns to clubhouse footer');
  const last = await snapshot();
  assert.equal(errors.length, 0, `browser errors: ${errors.join('\n')}`);
  await writeFile(new URL('web-report.json', output), JSON.stringify({ url: baseURL, checks, renderer: gl, last, errors }, null, 2));
  console.log(`WEB_JOURNEY: ${checks.length} checks passed; zero browser errors.`);
} catch (error) {
  await page.screenshot({ path: artifactPath('web-failure.png') }).catch(() => {});
  console.error('STATE', JSON.stringify(await snapshot().catch(() => null)));
  console.error('BROWSER ERRORS', errors);
  throw error;
} finally {
  await browser.close();
}
