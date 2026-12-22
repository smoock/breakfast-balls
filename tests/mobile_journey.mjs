// Drive the exported game with real Chromium touch input. The Godot snapshot is read-only.
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium, devices } from 'playwright';

const baseURL = process.env.WEB_URL || 'http://127.0.0.1:8060';
const output = new URL('../test-results/', import.meta.url);
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome' });
const portrait = { width: 390, height: 844 };
const context = await browser.newContext({ ...devices['Pixel 7'], viewport: portrait, deviceScaleFactor: 2 });
const page = await context.newPage();
const cdp = await context.newCDPSession(page);
const errors = [];
page.on('pageerror', error => errors.push(error.message));
page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
page.setDefaultTimeout(90000);
const canvas = page.locator('#canvas');
const snapshot = () => page.evaluate(() => window.__breakfastBallsState);
const screenshot = name => page.screenshot({ path: fileURLToPath(new URL(`mobile-${name}.png`, output)) });

async function logRendererSample(orientation) {
  const data = await page.evaluate(() => {
    const gl = document.querySelector('#canvas').getContext('webgl2');
    const info = gl.getExtension('WEBGL_debug_renderer_info');
    const { hud_size, performance } = window.__breakfastBallsState;
    return { renderer: gl.getParameter(info ? info.UNMASKED_RENDERER_WEBGL : gl.RENDERER), hud_size, ...performance };
  });
  console.log(`TEE ${orientation}`, JSON.stringify(data));
}

async function expectField(key, value) {
  try {
    await page.waitForFunction(([key, value]) => window.__breakfastBallsState?.[key] === value, [key, value]);
  } catch (error) { throw new Error(`Waiting for ${key} = ${value}`, { cause: error }); }
}

async function target(action) {
  try {
    await page.waitForFunction(key => Boolean(window.__breakfastBallsState?.touch_targets?.[key]), action);
  } catch (error) { throw new Error(`Waiting for visible touch target ${action}`, { cause: error }); }
  const { hud_size: [width, height], touch_targets } = await snapshot();
  const [x, y, w, h] = touch_targets[action];
  const box = await canvas.boundingBox();
  assert(box, 'canvas is visible');
  assert(Math.abs(box.width / box.height - width / height) < 0.03, 'phone canvas matches the HUD aspect ratio');
  assert(x >= -0.1 && y >= -0.1 && x + w <= width + 0.1 && y + h <= height + 0.1, `${action} fits inside HUD`);
  const point = { x: box.x + (x + w / 2) * box.width / width, y: box.y + (y + h / 2) * box.height / height };
  assert(await page.evaluate(({ x, y }) => document.elementFromPoint(x, y)?.id === 'canvas', point), `${action} is reachable`);
  return { ...point, width: w * box.width / width, height: h * box.height / height };
}

async function tap(action) {
  const { x, y } = await target(action);
  await page.touchscreen.tap(x, y);
}

async function touch(type, points = []) {
  await cdp.send('Input.dispatchTouchEvent', {
    type,
    touchPoints: points.map(({ x, y }, index) => ({ id: index + 1, x, y, radiusX: 4, radiusY: 4, force: 1 })),
  });
}

async function charge() {
  const pad = await target('swing');
  await touch('touchStart', [pad]);
  await page.waitForFunction(() => window.__breakfastBallsState?.swing_power > 0.12);
  return pad;
}

async function rotate(width, height) {
  await page.setViewportSize({ width, height });
  await page.waitForFunction(expected => {
    const size = window.__breakfastBallsState?.hud_size;
    const canvas = document.querySelector('#canvas').getBoundingClientRect();
    return size && Math.abs(canvas.width - expected.width) < 2 && (size[0] > size[1]) === (expected.width > expected.height) &&
      Math.abs(canvas.width / canvas.height - size[0] / size[1]) < 0.03;
  }, { width, height });
}

async function checkDock() {
  for (const action of ['swing', 'bag', 'map', 'aim:-1', 'aim:1']) {
    const { width, height } = await target(action);
    assert(Math.min(width, height) >= 40, `${action} touch target is ${width.toFixed(1)} × ${height.toFixed(1)} CSS pixels`);
  }
}

try {
  await mkdir(output, { recursive: true });
  await page.goto(baseURL);
  await page.getByRole('button', { name: 'Play in browser' }).tap();
  await expectField('state', 'menu');
  page.setDefaultTimeout(30000);
  await expectField('mobile_layout', true);
  await screenshot('clubhouse');
  await touch('touchStart', [await target('play')]);
  await touch('touchCancel');
  await tap('settings');
  await target('closesettings');
  await tap('closesettings');
  await target('practice');
  console.log('PASS a cancelled tap does not start a round and settings returns to the clubhouse');
  await tap('setup');
  await target('players:1');
  await tap('golfers');
  for (const golfer of [1, 2, 3, 4, 5, 6, 7, 0]) {
    await tap(`golfer:${golfer}`);
    await expectField('golfer', golfer);
    if (golfer === 7) await screenshot('golfer');
  }
  await tap('setup');
  await tap('home');
  await target('play');
  console.log('PASS select all eight golfers from the phone clubhouse');
  // All home actions stay visible after rotation, even on a short screen.
  for (const [width, height] of [[320,568], [450,320], [459,375], [568,320], [667,375]]) {
    await rotate(width, height);
    await page.waitForFunction(w => window.__breakfastBallsState.hud_size[0] === w, width);
    for (const action of ['courses','setup','golfers','play','tour','practice','help','leaderboard','settings','feedback','donate']) {
      const button = await target(action);
      assert(Math.min(button.width,button.height) >= 44, action + ' has a 44px hit area');
    }
    if (width > height && width < 460) {
      // These two rows used to sit above the canvas on narrow landscapes.
      await tap('courses');
      await tap('closecourses');
      await tap('setup');
      await tap('players:2');
      await expectField('player_count', 2);
      await tap('players:1');
      await expectField('player_count', 1);
    } else {
      await tap('setup');
      await target('players:1');
      for (const action of ['golfers','players:4','mode:2','holes:9','trio:1','home','play']) {
        assert((await target(action)).height >= 44, action + ' fits the setup sheet at ' + width);
      }
    }
    await tap('home');
    await target('practice');
  }
  await tap('golfers');
  await tap('golfer:2');
  await expectField('golfer', 2);
  await tap('home');
  console.log('PASS home actions fit small phones, narrow landscape supports multiplayer setup and direct golfer editing returns home');
  await tap('leaderboard');
  await expectField('state', 'leaderboard');
  await tap('closeleaderboard');
  await expectField('state', 'menu');
  await rotate(portrait.width, portrait.height);
  await tap('setup');
  await tap('trio:1');
  await expectField('amen_corner', true);
  await screenshot('amen-corner');
  await tap('golfers');
  for (let id = 0; id < 8; id++) {
    const tile = await target(`golfer:${id}`);
    assert(Math.min(tile.width, tile.height) >= 44, 'starting portraits are finger-sized');
  }
  assert(!('golfer:8' in (await snapshot()).touch_targets));
  await screenshot('golfers');
  for (const id of [5, 0, 6, 0]) {
    await tap(`golfer:${id}`);
    await expectField('golfer', id);
  }
  await tap('golfer:5');
  await expectField('golfer', 8);
  const secret = await target('golfer:8');
  assert(Math.min(secret.width, secret.height) >= 44, 'Bengal has a reachable portrait');
  await screenshot('unlocked');
  await tap('golfer:0');
  await expectField('golfer', 0);
  await tap('golfer:8');
  await expectField('golfer', 8);
  console.log('PASS secret portrait appears and stays selectable after changing golfers');
  await tap('setup');
  await tap('home');
  // Both screens have a Play button. Its old coordinates hit Practice on the home screen.
  await target('practice');
  await tap('play');
  await expectField('state', 'name_entry');
  await tap('name');
  const nameInput = page.locator('.stage > input:focus');
  await nameInput.waitFor({ state: 'visible' });
  await nameInput.fill('ACE');
  await expectField('name_entry_value', 'ACE');
  await tap('confirmname');
  await expectField('state', 'aim');
  assert.equal((await snapshot()).golfer, 8, 'Bengal reaches the tee');
  assert.deepEqual((await snapshot()).golfer_ratings, [10,10,10,10,10]);
  assert.equal((await snapshot()).player_tags[0], 'ACE');
  await checkDock();
  await expectField('hole_number', 11);
  await expectField('music_track', 'magnolia-11');
  await screenshot('portrait-tee');
  await tap('more');
  await tap('overview');
  await expectField('overview', true);
  await tap('more');
  await tap('overview');
  await expectField('overview', false);
  assert.equal((await snapshot()).strokes, 0);
  console.log('PASS Amen Corner tees off on 11, flyover returns without taking a stroke');
  await logRendererSample('portrait');
  await rotate(320, 568);
  await checkDock();
  await rotate(360, 640);
  await checkDock();
  console.log('PASS open clubhouse records, edit scorecard name, reach the tee, portrait controls fit');

  const tee = await snapshot();
  await tap('bag');
  await target('selectclub:13');
  await screenshot('portrait-bag');
  const choice = tee.club === 3 ? 4 : 3;
  await tap(`selectclub:${choice}`);
  await expectField('club', choice);
  await tap('aim:1');
  await page.waitForFunction(previous => window.__breakfastBallsState.aim !== previous, tee.aim);
  const aimed = await snapshot();
  const course = await target('aimcourse');
  await touch('touchStart', [course]);
  await touch('touchMove', [{ x: course.x - 40, y: course.y }]);
  await touch('touchEnd');
  await page.waitForFunction(previous => window.__breakfastBallsState.aim !== previous, aimed.aim);
  await tap('map');
  await target('closemap');
  await tap('plan');
  await page.waitForFunction(() => window.__breakfastBallsState.planned_power > 0);
  await screenshot('portrait-map');
  await tap('closemap');
  assert.equal((await snapshot()).strokes, 0);
  await tap('power');
  await page.waitForFunction(() => Math.abs(window.__breakfastBallsState.planned_power - 0.5) < 0.01);
  await tap('free');
  await expectField('planned_power', 0);
  await tap('more');
  await tap('card');
  await expectField('state', 'scorecard');
  await tap('next');
  await expectField('state', 'aim');
  assert.deepEqual((await snapshot()).ball, tee.ball, 'viewing the scorecard keeps the lie');
  console.log('PASS select a club, fine aim, drag the fairway and read the yardage book');

  const stroke = await charge();
  await touch('touchMove', [{ x: stroke.x + 40, y: stroke.y }]);
  await page.waitForFunction(() => window.__breakfastBallsState.path_offset > 0.3);
  await screenshot('portrait-swing');
  await touch('touchCancel');
  await expectField('swing_power', 0);
  assert.equal((await snapshot()).path_offset, 0, 'a canceled swing resets its path');
  assert.equal((await snapshot()).strokes, 0, 'interrupted contact cancels the pending shot');
  const held = await charge();
  await touch('touchMove', [{ x: held.x, y: held.y - held.height }]);
  await touch('touchEnd');
  await expectField('swing_power', 0);
  assert.equal((await snapshot()).strokes, 0, 'sliding off Swing abandons the shot');
  await charge();
  await rotate(844, 390);
  await touch('touchEnd');
  await expectField('swing_power', 0);
  assert.equal((await snapshot()).state, 'aim', 'turning the phone mid-swing preserves the lie');
  assert.equal((await snapshot()).strokes, 0, 'turning the phone mid-swing costs no stroke');
  await checkDock();
  await screenshot('landscape-tee');
  await logRendererSample('landscape');
  await rotate(568, 320);
  await checkDock();
  await rotate(667, 375);
  await checkDock();
  await tap('map');
  await target('closemap');
  await screenshot('landscape-map');
  await rotate(portrait.width, portrait.height);
  await target('closemap');
  assert.equal((await snapshot()).book_open, true, 'turning the phone keeps the map open');
  await rotate(667, 375);
  await tap('closemap');
  console.log('PASS canceled touch and rotation clear charge, landscape controls and map fit');

  await charge();
  await touch('touchEnd');
  await expectField('state', 'flight');
  assert.equal((await snapshot()).strokes, 1, 'a release launches exactly one shot');
  await expectField('state', 'result');
  assert.notDeepEqual((await snapshot()).ball, tee.ball, 'shot travels across the course');
  await screenshot('landscape-result');
  await tap('continue');
  await expectField('state', 'aim');
  await rotate(390, 844);
  await tap('more');
  await tap('pause');
  await expectField('state', 'pause');
  await tap('menu');
  await expectField('state', 'menu');
  await expectField('music_track', 'magnolia_morning');
  await tap('practice');
  await expectField('practice_active', true);
  await expectField('music_track', 'magnolia-14');
  await expectField('club', 13);
  await tap('power');
  await page.waitForFunction(() => Math.abs(window.__breakfastBallsState.planned_power - 0.5) < 0.01);
  await screenshot('planned-putt');
  await charge();
  await expectField('power_ready', true);
  await touch('touchEnd');
  await expectField('state', 'flight');
  await expectField('state', 'result');
  await screenshot('drill-result');
  await tap('continue');
  await expectField('state', 'aim');
  assert.equal((await snapshot()).strokes, 0, 'practice retry returns to a fresh shot');
  assert(Math.abs((await snapshot()).planned_power - 0.5) < 0.01, 'power mark is kept for a retry');
  console.log('PASS landscape tee shot, continue, pause, return to clubhouse and portrait practice putt');
  assert.deepEqual(errors, [], 'browser and engine console errors');
} catch (error) {
  await screenshot('failure').catch(() => {});
  console.error('STATE', await snapshot().catch(() => null), '\nBROWSER ERRORS', errors);
  throw error;
} finally {
  await browser.close();
}
