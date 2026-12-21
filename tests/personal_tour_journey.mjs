// Real Chromium controls on the exported Godot canvas. No in-game QA commands.
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium, devices } from 'playwright';

const url = process.env.WEB_URL || 'http://127.0.0.1:8060';
const output = new URL('../test-results/personal-tour/', import.meta.url);
const storageKey = 'breakfast-balls.personal-tour';
const portrait = { width: 390, height: 844 };
// Separate saved-game fixture to exercise a mid-hole relaunch without replaying
// an entire season in each browser. Both final putts are actual player inputs.
const finale = {
  version: 1, serial: 12,
  bests: {
    first_pour: 10, sea_breeze: 100, running_start: 170, side_order: 40,
    creek_crossing: 45, sand_save: 60, read_the_break: 0, double_green: 2,
    up_and_down: 3, links_pair: 8, island_time: 10,
  },
  checkpoint: {
    id: 'sunday_special', attempt: 12, step: 10,
    // On the 13th green, 53 cm south of the cup. Two minimum taps reach the lip.
    state: { scores: [4, 3], strokes: 3, pos: [7.29, 0.4397, -418.4777] },
  },
};

async function journey(browser, mobile) {
  const layout = mobile ? 'mobile' : 'desktop';
  const context = await browser.newContext(mobile
    ? { ...devices['Pixel 7'], viewport: portrait, deviceScaleFactor: 2 }
    : { viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();
  const cdp = mobile && await context.newCDPSession(page);
  const canvas = page.locator('#canvas');
  const errors = [];
  const submissions = [];
  page.setDefaultTimeout(90000);
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
  page.on('request', request => {
    if (new URL(request.url()).pathname === '/api/leaderboard' && request.method() === 'POST') {
      if (request.postDataJSON()?.op !== 'read') submissions.push(request.postData());
    }
  });
  const snapshot = () => page.evaluate(() => window.__breakfastBallsState);
  const stored = () => page.evaluate(key => JSON.parse(localStorage.getItem(key)), storageKey);
  const pass = message => console.log('PASS', layout, message);
  async function expect(fields) {
    try {
      await page.waitForFunction(expected => {
        const current = window.__breakfastBallsState;
        return Object.entries(expected).every(([key, value]) => current?.[key] === value);
      }, fields);
    } catch (cause) {
      throw new Error('Waiting for ' + JSON.stringify(fields), { cause });
    }
    return snapshot();
  }

  async function capture(name) {
    // Godot publishes its state before painting the corresponding canvas.
    if (!mobile) await page.mouse.move(0, 0);
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    await page.screenshot({ path: fileURLToPath(new URL(`${layout}-${name}.png`, output)) });
  }

  async function target(action, power) {
    // Only the existing desktop power ruler uses fixed 1280 × 800 coordinates.
    if (action !== 'power' || mobile) {
      await page.waitForFunction(key => window.__breakfastBallsState.touch_targets[key]?.[3] > 0, action);
    }
    const { hud_size: [width, height], touch_targets } = await snapshot();
    const [x, y, w, h] = action === 'power' && !mobile ? [527, 703, 293, 44] : touch_targets[action];
    const box = await canvas.boundingBox();
    assert(x >= -1 && y >= -1 && x + w <= width + 1 && y + h <= height + 1, action + ' fits the HUD');
    if (mobile) assert(Math.min(w, h) >= 40, action + ' is finger-sized');
    const offset = power === undefined ? w / 2 : 12 + power * (w - 24);
    const point = { x: box.x + (x + offset) * box.width / width, y: box.y + (y + h / 2) * box.height / height };
    assert(await page.evaluate(({ x, y }) => document.elementFromPoint(x, y)?.id === 'canvas', point),
      action + ' is reachable');
    return point;
  }

  async function press(action, power) {
    const { x, y } = await target(action, power);
    if (mobile) await page.touchscreen.tap(x, y);
    else await page.mouse.click(x, y);
  }

  async function launch() {
    const button = page.getByRole('button', { name: /Play in browser/i });
    if (mobile) await button.tap();
    else await button.click();
    await expect({ state: 'menu', mobile_layout: mobile });
    console.log(layout, 'at launch', JSON.stringify(await stored()));
    await page.locator('#landing').waitFor({ state: 'hidden' });
    await canvas.focus();
  }

  async function stroke(power, result) {
    const before = await snapshot();
    console.log(layout, 'before shot', JSON.stringify(await stored()));
    console.log(layout, before.tour.id, 'plan', Math.round(power * 100) + '%', 'stroke', before.strokes + 1);
    await press('power', power);
    await page.waitForFunction(p => Math.abs(window.__breakfastBallsState.planned_power - p) < 0.001, power);
    if (power === 0.04) {
      // A quick tap plays the minimum putt. Waiting for the hold indicator can
      // overshoot the mark when a software frame takes longer than the hold.
      if (mobile) await press('swing');
      else await page.keyboard.press('Space');
    } else {
      if (mobile) {
        await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [await target('swing')] });
      } else await page.keyboard.down('Space');
      await page.waitForFunction(() => window.__breakfastBallsState.power_ready);
      if (mobile) await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      else await page.keyboard.up('Space');
      await expect({ state: 'flight', strokes: before.strokes + 1 });
      if (mobile) await press('speed');
      else await page.keyboard.press('f');
    }
    await page.waitForFunction(() => ['result', 'tour_result'].includes(window.__breakfastBallsState.state));
    const after = await snapshot();
    console.log(layout, 'after shot', JSON.stringify(await stored()));
    assert.equal(after.state, result);
    assert.equal(after.strokes, before.strokes + 1);
    assert(after.shot_time > 0 && !after.breakfast_offer && !after.practice_active && !after.online_active);
    assert.notDeepEqual(after.ball, before.ball, 'the ball travelled');
    assert.equal(after.practice_streak, before.practice_streak);
    assert.equal(after.records_pending, 0);
    assert(after.tour.saved);
    return after;
  }

  async function opening() {
    await launch();
    await capture('clubhouse');
    if (!mobile) {
      // Build a non-default two-player Skins round on different tees.
      const box = await canvas.boundingBox();
      const click = (x, y) => page.mouse.click(box.x + x * box.width / 1280, box.y + y * box.height / 800);
      await click(1069, 89);
      await expect({ course_preview: 0 });
      await click(320, 255);
      await expect({ course_preview: 1 });
      await click(990, 611);
      await click(850, 699);
      await expect({ course_index: 1, tees: 1 });
      await click(240, 385);
      await click(955, 305);
      await expect({ golfer: 2, mode: 1, player_count: 2 });
    }
    const home = await snapshot();
    await press('tour');
    const fresh = await expect({ state: 'tour' });
    assert.equal(fresh.tour.id, 'first_pour');
    assert.equal(fresh.tour.unlocked, 1);
    assert.deepEqual(fresh.tour.bests, Array(12).fill(-1));
    assert.deepEqual(fresh.tour.medals, Array(12).fill(0));
    await capture('overview');
    if (mobile) {
      await page.setViewportSize({ width: 667, height: 375 });
      await page.waitForFunction(() => window.__breakfastBallsState.hud_size[0] === 667);
      await capture('landscape');
      await target('tour_play');
      await page.setViewportSize(portrait);
      await page.waitForFunction(() => window.__breakfastBallsState.hud_size[0] === 390);
    }
    await press('tour_play');
    const tee = await expect({ state: 'aim', player_count: 1, strokes: 0, club: 11 });
    assert(tee.tour.active);
    console.log(layout, 'tee', JSON.stringify(tee.performance));
    await capture('first-pour');
    const won = await stroke(0.95, 'tour_result');
    assert(won.tour.medal >= 1 && won.tour.feedback && won.tour.improved);
    assert.equal(won.tour.medals[0], won.tour.medal);
    assert.equal(won.tour.unlocked, 2);
    const awarded = await stored();
    assert.equal(awarded.bests.first_pour, won.tour.score);
    await capture('medal');
    pass('fresh season, measured carry, medal and unlock');

    await press('tour_watch');
    await expect({ state: 'replay' });
    const watched = await expect({ state: 'tour_result' });
    assert.deepEqual(watched.ball, won.ball);
    assert.deepEqual(await stored(), awarded, 'watching a shot cannot update progress');
    const retryPoint = await target('tour_retry');
    if (mobile) {
      await page.touchscreen.tap(retryPoint.x, retryPoint.y);
      await page.touchscreen.tap(retryPoint.x, retryPoint.y);
    } else await page.mouse.dblclick(retryPoint.x, retryPoint.y);
    const retry = await expect({ state: 'aim', strokes: 0 });
    assert.equal(retry.tour.attempt, tee.tour.attempt + 1, 'double retry starts one new attempt');
    assert.deepEqual(retry.ball, tee.ball);
    const missed = await stroke(0.50, 'tour_result');
    assert.equal(missed.tour.medal, 0);
    assert(missed.tour.feedback && missed.tour.next_goal && !missed.tour.improved);
    assert.deepEqual(missed.tour.bests, won.tour.bests);
    assert.deepEqual(missed.tour.medals, won.tour.medals);
    await capture('retry');
    await press('tour');
    await expect({ state: 'tour' });
    await press('tour_stop:1');
    await page.waitForFunction(() => window.__breakfastBallsState.tour.index === 1);
    await capture('unlocked');
    await press('tour_play');
    await expect({ state: 'aim', strokes: 0, course_index: 2 });
    if (mobile) { await press('more'); await press('pause'); }
    else await page.keyboard.press('Escape');
    await expect({ state: 'pause' });
    await press('menu');
    const restored = await expect({ state: 'menu' });
    for (const key of ['golfer', 'mode', 'player_count', 'course_index', 'tees', 'round_length', 'practice_streak']) {
      assert.equal(restored[key], home[key], key + ' restored on exit');
    }
    assert(!restored.tour.active);
    await page.reload();
    await launch();
    await press('tour');
    const resume = await expect({ state: 'tour' });
    assert.equal(resume.tour.id, 'sea_breeze');
    assert.equal(resume.tour.unlocked, 2);
    assert.deepEqual(resume.tour.bests, won.tour.bests);
    assert.deepEqual(resume.tour.medals, won.tour.medals);
    pass('watch shot, worse retry, second stop, settings restored and progress survives reload');
  }

  try {
    await page.goto(url);
    if (!process.argv.includes('--finale')) {
      await opening();
      await page.reload();
    }
    await page.evaluate(([key, data]) => localStorage.setItem(key, JSON.stringify(data)), [storageKey, finale]);
    await launch();
    await press('tour');
    const last = await expect({ state: 'tour' });
    assert.equal(last.tour.id, 'sunday_special');
    await press('tour_play');
    await expect({ state: 'aim', hole_number: 13, strokes: 3, club: 13 });
    const short = await stroke(0.04, 'result');
    const settled = await stored();
    assert.equal(settled.checkpoint.step, 11);
    assert.equal(settled.checkpoint.state.strokes, 4);
    pass('fixture, settled putt and saved lie');
    await page.reload();
    await launch();
    await press('tour');
    await expect({ state: 'tour' });
    await capture('resume');
    await press('tour_play');
    const recovered = await expect({ state: 'aim', hole_number: 13, strokes: 4, club: 13 });
    assert.deepEqual(recovered.player_scores[0], [4, 3]);
    assert.deepEqual(recovered.ball, short.ball);
    assert.deepEqual(await stored(), settled, 'relaunch does not count a shot or start another attempt');
    const finish = await stroke(0.04, 'tour_result');
    assert.equal(finish.tour.score, 12);
    assert(finish.tour.medals.every(medal => medal > 0));
    assert.deepEqual((await stored()).checkpoint, {});
    await capture('finale');
    await press('tour_next');
    await expect({ state: 'tour_recap' });
    await capture('recap');
    await press('menu');
    await expect({ state: 'menu' });
    assert.deepEqual(submissions, [], 'no public records submitted');
    pass('instant reload, same lie, finale and recap');

    if (mobile) await press('play');
    else await page.keyboard.press('Enter');
    await expect({ state: 'name_entry' });
    if (mobile) await press('confirmname');
    else await page.keyboard.press('Enter');
    const normal = await expect({ state: 'aim', strokes: 0 });
    assert(!normal.tour.active && !normal.practice_active && !normal.online_active);
    assert.deepEqual(errors, []);
    pass('normal round starts and browser console is clean');
  } catch (error) {
    console.error(layout, 'SAVE', await stored().catch(() => null));
    console.error(layout, 'STATE', await snapshot().catch(() => null), 'BROWSER ERRORS', errors);
    await capture('failure').catch(() => {});
    throw error;
  } finally {
    await context.close();
  }
}

await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chromium' });
try {
  if (!process.argv.includes('--mobile')) await journey(browser, false);
  if (!process.argv.includes('--desktop')) await journey(browser, true);
} finally {
  await browser.close();
}
