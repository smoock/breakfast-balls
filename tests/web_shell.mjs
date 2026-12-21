// Launcher/browser integration checks against the real exported game.
// Run with the preview server active: node tests/web_shell.mjs
import assert from 'node:assert/strict';
import { chromium } from 'playwright';

const baseURL = process.env.WEB_URL || 'http://127.0.0.1:8060';
const browserOptions = { channel: process.env.BROWSER_CHANNEL || 'chrome', headless: true };
const checks = [];
const pass = message => { checks.push(message); console.log(`PASS ${message}`); };

async function checkPhoneRoomFields(page, touch) {
  // Native selects can silently crop their text even when the dialog itself fits.
  await page.locator('#online-course').selectOption('sawgrass');
  await page.locator('#online-trio').selectOption('1');
  const cramped = await page.locator('#online-dialog').evaluate(dialog => {
    const context = document.createElement('canvas').getContext('2d');
    return [...dialog.querySelectorAll('select')].filter(select => {
      if (!select.clientWidth) return false;
      const style = getComputedStyle(select);
      context.font = style.font;
      const arrow = 18;
      const available = select.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight) - arrow;
      return [...select.options].some(option => context.measureText(option.text).width > available);
    }).map(select => select.id);
  });
  assert.deepEqual(cramped, [], 'golfer, course and round options fit beside the select arrows');
  const join = page.getByRole('button', { name: 'Join with code' });
  if (touch) await join.tap();
  else await join.click();
  const code = page.locator('#online-code');
  await code.fill('ABC234');
  assert(await code.evaluate(input => input.scrollWidth <= input.clientWidth), 'the six-character code fits');
}

const browser = await chromium.launch(browserOptions);
try {
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
  const downloads = [];
  page.on('request', request => {
    if (/\.(wasm|pck)(\?|$)/.test(request.url())) downloads.push(request.url());
  });
  await page.goto(baseURL);
  assert.equal(downloads.length, 0);
  pass('game payload downloads only after Play');
  await page.getByRole('button', { name: 'Controls', exact: true }).focus();
  await page.keyboard.press('Enter');
  assert.equal(await page.locator('#help').evaluate(dialog => dialog.open), true);
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('#help').evaluate(dialog => dialog.open), false);
  assert.equal(await page.evaluate(() => document.activeElement.id), 'controls');
  pass('keyboard opens/closes controls and restores focus');
  await page.getByRole('button', { name: 'Play in browser' }).click();
  await page.waitForFunction(() => document.documentElement.dataset.gameState === 'playing', null, { timeout: 90000 });
  assert(downloads.length >= 2);
  const bounds = await page.locator('#canvas').boundingBox();
  assert(Math.abs(bounds.width / bounds.height - 1.6) < 0.001);
  pass('one Play click starts real engine with exact 16:10 canvas');
  await page.locator('#club-online').click();
  assert(await page.locator('#online-dialog').isVisible());
  await page.keyboard.press('Escape');
  await page.waitForFunction(() => document.activeElement.id === 'canvas');
  pass('open a private room from the clubhouse and return to the same game');
  await page.keyboard.press('Tab');
  await page.keyboard.press('ArrowDown');
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => window.__breakfastBallsState?.clubhouse_page === 'setup');
  await page.locator('#club-online').waitFor({ state: 'hidden' });
  await page.keyboard.press('Escape');
  await page.locator('#club-online').waitFor({ state: 'visible' });
  pass('keyboard opens Round setup and Escape brings back the home toolbar');
  await page.keyboard.press('Shift+Tab');
  assert.equal(await page.evaluate(() => document.activeElement.id), 'controls');
  await page.getByRole('button', { name: 'Back to game' }).click();
  assert.equal(await page.evaluate(() => document.activeElement.id), 'canvas');
  pass('Shift+Tab leaves game input and Back to game restores focus');
  if (await page.evaluate(() => document.fullscreenEnabled)) {
    await page.getByRole('button', { name: /Full screen/ }).click();
    await page.waitForFunction(() => Boolean(document.fullscreenElement));
    await page.getByRole('button', { name: /Exit full screen/ }).click();
    await page.waitForFunction(() => !document.fullscreenElement);
    pass('user gestures enter and exit fullscreen');
  }
  await page.close();

  const mobile = await browser.newPage({
    viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 3,
  });
  await mobile.goto(baseURL);
  assert.equal(await mobile.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  await mobile.getByRole('button', { name: 'Controls', exact: true }).tap();
  assert(await mobile.getByText('Hold Swing to build power.', { exact: false }).isVisible());
  await mobile.getByRole('button', { name: 'Close controls' }).tap();
  await mobile.getByRole('button', { name: 'Play online with friends' }).tap();
  await checkPhoneRoomFields(mobile, true);
  assert(await mobile.getByRole('button', { name: 'Join room' }).isVisible());
  assert(await mobile.locator('#online-create').isHidden());
  await mobile.locator('#online-golfer-stats summary').tap();
  assert.equal(await mobile.getByRole('meter').count(), 5);
  await mobile.locator('#online-host').tap();
  assert(await mobile.locator('#online-create').isVisible());
  assert(await mobile.locator('#online-code').isHidden());
  await mobile.getByRole('button', { name: 'Close online room' }).tap();
  pass('touch launcher offers swing help and access to the online lobby');

  await mobile.getByRole('button', { name: 'Play in browser' }).tap();
  await mobile.waitForFunction(() => document.documentElement.dataset.gameState === 'playing', null, { timeout: 120000 });
  for (const viewport of [{ width: 390, height: 844 }, { width: 844, height: 390 }, { width: 568, height: 320 }]) {
    await mobile.setViewportSize(viewport);
    await mobile.waitForFunction(({ width, height }) => {
      const canvas = document.getElementById('canvas');
      return canvas.width === width && canvas.height === height - 44
        && canvas.clientWidth === canvas.width && canvas.clientHeight === canvas.height
        && document.documentElement.scrollHeight === innerHeight;
    }, viewport);
    assert.equal(await mobile.evaluate(() => window.BreakfastLaunch.phoneLayout), true);
    const bounds = await mobile.getByRole('button', { name: 'Controls', exact: true }).boundingBox();
    assert(bounds.width >= 44 && bounds.height >= 44);
  }
  pass('portrait and landscape canvas use the safe play area and one rendering pixel per CSS pixel');
  await mobile.close();

  const preview = await browser.newPage({ viewport: { width: 1280, height: 960 } });
  const previewURL = new URL(baseURL);
  previewURL.searchParams.set('preview', 'phone');
  await preview.goto(previewURL.href);
  await preview.getByRole('button', { name: 'Play online with friends' }).click();
  await checkPhoneRoomFields(preview, false);
  await preview.getByRole('button', { name: 'Close online room' }).click();
  pass('create and join fields fit on a 390px phone and in the desktop phone preview');
  await preview.getByRole('button', { name: 'Play in browser' }).click();
  await preview.waitForFunction(() => window.__breakfastBallsState?.mobile_layout, null, { timeout: 120000 });
  const previewBox = await preview.locator('#canvas').boundingBox();
  assert.equal(previewBox.width, 390);
  assert.equal(previewBox.height, 800);
  assert.equal(previewBox.x, (1280 - 390) / 2);
  async function previewPoint(action) {
    await preview.waitForFunction(key => !!window.__breakfastBallsState.touch_targets[key], action);
    const [x, y, w, h] = await preview.evaluate(key => window.__breakfastBallsState.touch_targets[key], action);
    return [previewBox.x + x + w / 2, previewBox.y + y + h / 2];
  }
  await preview.mouse.click(...await previewPoint('practice'));
  await preview.mouse.move(...await previewPoint('swing'));
  await preview.mouse.down();
  await preview.waitForFunction(() => window.__breakfastBallsState.swing_power > 0.15);
  await preview.mouse.up();
  await preview.waitForFunction(() => window.__breakfastBallsState.strokes === 1);
  pass('desktop phone preview centers the game and plays a touch-layout shot using a mouse');
  await preview.close();

  const offline = await browser.newPage();
  await offline.route('**/index.js', route => route.abort('failed'));
  await offline.goto(baseURL);
  await offline.getByRole('button', { name: 'Play in browser' }).click();
  await offline.waitForFunction(() => document.documentElement.dataset.gameState === 'error', null, { timeout: 90000 });
  assert(await offline.locator('#error-message').textContent());
  await offline.getByRole('button', { name: 'Try again' }).click();
  await offline.waitForFunction(() => document.documentElement.dataset.gameState === 'idle');
  pass('failed engine script download shows error and retry reloads cleanly');
  await offline.close();

  const noJS = await browser.newPage({ javaScriptEnabled: false });
  await noJS.goto(baseURL);
  assert.equal(await noJS.locator('noscript').isVisible(), true);
  assert.equal(await noJS.getByRole('button', { name: 'Play in browser' }).isDisabled(), true);
  pass('JavaScript-disabled page explains the requirement');
  await noJS.close();
} finally {
  await browser.close();
}

// Real browser feature restriction, without substituting the engine or game state.
const unsupported = await chromium.launch({ ...browserOptions, args: ['--disable-webgl'] });
try {
  const page = await unsupported.newPage();
  await page.goto(baseURL);
  await page.getByRole('button', { name: 'Play in browser' }).click();
  assert.equal(await page.locator('html').getAttribute('data-game-state'), 'error');
  assert.match(await page.locator('#error-message').textContent(), /WebGL 2/);
  pass('browser without WebGL gets an actionable fallback');
} finally {
  await unsupported.close();
}
console.log(`\n${checks.length} shell checks passed.`);
