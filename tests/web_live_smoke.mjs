import assert from 'node:assert/strict';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const url = process.env.WEB_URL || 'https://breakfast-balls.vercel.app';
const origin = new URL(url).origin;
const bypass = process.env.VERCEL_AUTOMATION_BYPASS_SECRET;
const headers = bypass ? { 'x-vercel-protection-bypass': bypass } : {};
const output = new URL('../test-results/', import.meta.url);
await mkdir(output, { recursive: true });
const local = JSON.parse(await readFile(new URL('../builds/web/build-info.json', import.meta.url), 'utf8'));
const response = await fetch(url + '/build-info.json', { headers, redirect: 'error' });
assert.equal(response.status, 200);
assert.deepEqual(await response.json(), local, 'public build matches the tested local manifest');
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
// AudioWorklet requests bypass page routing; let Vercel issue its scoped cookie.
if (bypass) await page.context().request.get(url, {
  headers: { ...headers, 'x-vercel-set-bypass-cookie': 'true' }, maxRedirects: 0
});
if (bypass) await page.route('**/*', route => route.continue({ headers: {
  ...route.request().headers(), ...(new URL(route.request().url()).origin === origin ? headers : {})
} }));
const errors = [];
page.on('pageerror', e => errors.push(e.message));
page.on('console', msg => { if (msg.type() === 'error') errors.push(msg.text()); });
const waitState = state => page.waitForFunction(state => window.__breakfastBallsState?.state === state, state, { timeout: 90000 });
try {
  await page.goto(url);
  assert.equal(await page.evaluate(() => window.isSecureContext), true);
  // Check the recovered launcher and roster independently of the local manifest.
  // A build from an older branch could otherwise pass a byte comparison.
  const splash = page.locator('#splash-art');
  await splash.evaluate(image => image.decode());
  assert.match(await splash.evaluate(image => image.currentSrc), /\/splash\.webp$/);
  const portraits = Array.from({ length: 9 }, (_, id) => local.files[`golfer-${id}.webp`]?.sha256);
  assert(portraits.every(Boolean) && new Set(portraits).size === 9, 'nine distinct lobby portraits');
  await page.locator('#play').click();
  await waitState('menu');
  await page.waitForFunction(() => window.__breakfastBallsState?.donate_visible === true);
  await page.screenshot({ path: fileURLToPath(new URL('web-live-home.png', output)) });
  console.log('PASS public HTTPS build launches');
  const box = await page.locator('#canvas').boundingBox();
  const click = (x, y) => page.mouse.click(box.x + x * box.width / 1280, box.y + y * box.height / 800);
  const secret = page.locator('#online-golfer option[value="8"]');
  assert.equal(await secret.count(), 0);
  for (const [x, y, id] of [[774, 447, 5], [595, 300, 0], [955, 447, 6], [595, 300, 0], [774, 447, 8]]) {
    await click(x, y);
    await page.waitForFunction(expected => window.__breakfastBallsState.golfer === expected, id);
  }
  assert.equal(await secret.textContent(), 'Bengal Benedict');
  assert.deepEqual(await page.evaluate(() => window.__breakfastBallsState.golfer_ratings), [10, 10, 10, 10, 10]);
  console.log('PASS splash artwork, clubhouse selection and secret golfer unlock');
  await click(232, 710);
  await waitState('aim');
  assert.equal(await page.evaluate(() => window.__breakfastBallsState.golfer), 8);
  await page.waitForFunction(() => window.__breakfastBallsState?.donate_visible === false);
  await page.keyboard.down('Space');
  await page.waitForFunction(() => window.__breakfastBallsState?.charge > 0.3);
  await page.keyboard.up('Space');
  await waitState('flight');
  await waitState('result');
  console.log('PASS public game completes a real practice shot');
  assert.equal(errors.length, 0, errors.join('\n'));
  await page.screenshot({ path: fileURLToPath(new URL('web-live.png', output)) });
  await writeFile(new URL('web-live-report.json', output), JSON.stringify({ url, manifestMatches: true,
    errors, state: await page.evaluate(() => window.__breakfastBallsState) }, null, 2));
  console.log('LIVE_SMOKE: manifest matches, playable shot, zero browser errors.');
} finally { await browser.close(); }
