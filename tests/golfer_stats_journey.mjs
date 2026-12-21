// Browser inputs exercise selection and live rated shots; snapshots are read-only.
import assert from 'node:assert/strict';
import { pressMenu } from './menu_actions.mjs';
import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const profiles = JSON.parse(await readFile(new URL('../game/golfer_profiles.json', import.meta.url), 'utf8'));
const live = process.argv.includes('--live');
const baseURL = process.env.WEB_URL || 'http://127.0.0.1:8063';
const output = new URL(live ? '../test-results/stats-live/' : '../screenshots/stats-review/', import.meta.url);
if (live) {
  const expected = JSON.parse(await readFile(new URL('../builds/web/build-info.json', import.meta.url), 'utf8'));
  const response = await fetch(baseURL + '/build-info.json', { cache: 'no-store' });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), expected, 'public build matches the approved local build');
  console.log('PASS public build matches the approved local manifest');
}
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1050 } });
const errors = [];
page.on('pageerror', error => errors.push(error.message));
page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
const state = () => page.evaluate(() => window.__breakfastBallsState);
const wait = (predicate, arg) => page.waitForFunction(predicate, arg, { timeout: 90000 });
const phase = expected => wait(expected => window.__breakfastBallsState?.state === expected, expected);
async function clickGame(x, y) {
  const box = await page.locator('#canvas').boundingBox();
  await page.mouse.click(box.x + x * box.width / 1280, box.y + y * box.height / 800);
}

try {
  await page.goto(baseURL);
  await page.locator('#play-online').click();
  const initialCount = await page.locator('#online-golfer option').count();
  assert.equal(initialCount, 8, 'only the starting golfers appear before unlocking Bengal');
  for (let i = 0; i < initialCount; i++) {
    await page.locator('#online-golfer').selectOption(String(i));
    assert.deepEqual(await page.locator('#online-golfer-stats [role="meter"]').evaluateAll(nodes => nodes.map(n => Number(n.getAttribute('aria-valuenow')))), profiles[i].ratings);
    assert.equal(await page.locator('#online-golfer-stats > strong').textContent(), profiles[i].archetype);
  }
  await page.locator('#online-golfer').selectOption('2');
  await page.locator('#online-dialog').screenshot({ path: fileURLToPath(new URL('online-selector.png', output)) });
  await page.setViewportSize({ width: 390, height: 844 });
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  assert.equal(await page.locator('#online-golfer-stats').evaluate(n => n.scrollWidth > n.clientWidth), false);
  await page.locator('#online-dialog').screenshot({ path: fileURLToPath(new URL('online-selector-narrow.png', output)) });
  await page.setViewportSize({ width: 1440, height: 1050 });
  await page.locator('#online-close').click();
  await page.getByRole('button', { name: /play.*(browser|golf)|tee off|let.s play|enter.*clubhouse/i }).first().click();
  await phase('menu');
  await pressMenu(page, 'golfers');
  await pressMenu(page, 'players:2'); // Two golfers.
  await pressMenu(page, 'golfer:2'); // Rory for P1.
  await wait(() => window.__breakfastBallsState?.golfer === 2);
  await pressMenu(page, 'slot:1'); // P2.
  await pressMenu(page, 'golfer:5'); // Bready.
  await wait(() => window.__breakfastBallsState?.golfer === 5);
  await pressMenu(page, 'slot:0'); // P1 again.
  await wait(() => window.__breakfastBallsState?.golfer === 2);
  assert.deepEqual((await state()).golfer_ratings, profiles[2].ratings);
  await page.locator('#canvas').screenshot({ path: fileURLToPath(new URL('browser-menu.png', output)) });
  // Pin Challenge exercises real turns without submitting public club records.
  await pressMenu(page, 'home');
  if (live) {
    await pressMenu(page, 'setup');
    await pressMenu(page, 'mode:2');
    await wait(() => window.__breakfastBallsState?.mode === 2);
  }
  await pressMenu(page, 'play');
  await phase('name_entry');
  await page.keyboard.type('RORY'); await page.keyboard.press('Enter');
  await page.keyboard.type('BREAD'); await page.keyboard.press('Enter');
  await phase('aim');
  await clickGame(550, 637); // Driver, regardless of randomly chosen opening hole.
  await wait(() => window.__breakfastBallsState?.club === 0);
  assert.equal((await state()).golfer, 2);
  assert(Math.abs((await state()).club_range - 310.2) < 0.001);
  await page.keyboard.down('Space');
  await wait(() => window.__breakfastBallsState?.charge > 0.3);
  await page.keyboard.up('Space');
  await phase('flight'); await phase('result');
  await page.keyboard.press('Enter'); await phase('aim');
  await wait(() => window.__breakfastBallsState?.player_index === 1);
  await clickGame(550, 637);
  await wait(() => window.__breakfastBallsState?.club === 0);
  const next = await state();
  assert.equal(next.golfer, 5);
  assert.deepEqual(next.golfer_ratings, profiles[5].ratings);
  assert(Math.abs(next.club_range - 267.9) < 0.001);
  await page.locator('#canvas').screenshot({ path: fileURLToPath(new URL('browser-next-player.png', output)) });
  assert.deepEqual(errors, []);
  console.log('GOLFER_STATS_BROWSER: 8 starting online profiles, narrow layout, local selection, rated shot and turn change passed; no browser errors.');
} finally {
  await browser.close();
}
