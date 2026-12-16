// Exercise the exported Godot clubhouse and the first shot via real mouse/touch input.
import assert from 'node:assert/strict';
import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium, devices } from 'playwright';
import courses from '../game/courses.json' with { type: 'json' };

const url = process.env.WEB_URL || 'http://127.0.0.1:8060';
const output = new URL('../test-results/course-picker/', import.meta.url);
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || 'chromium' });
const desktop = {
  courses: [1069, 89], 'coursetees:1': [990, 611], choosecourse: [850, 699],
  'trio:1': [316, 544], play: [240, 606], confirmname: [644, 523],
  map: [1140, 275], closemap: [640, 762],
};
const portrait = { width: 390, height: 844 };

async function journey(id, mobile) {
  const context = await browser.newContext(mobile
    ? { ...devices['Pixel 7'], viewport: portrait, deviceScaleFactor: 2 }
    : { viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();
  const canvas = page.locator('#canvas');
  const device = mobile ? 'phone' : 'desktop';
  const errors = [];
  page.setDefaultTimeout(90000);
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
  const snapshot = () => page.evaluate(() => window.__breakfastBallsState);
  async function expect(fields) {
    try {
      await page.waitForFunction(expected => Object.entries(expected).every(([key, value]) =>
        window.__breakfastBallsState?.[key] === value), fields);
    } catch (cause) {
      const state = await snapshot();
      const actual = Object.fromEntries(Object.keys(fields).map(key => [key, state?.[key]]));
      throw new Error(`Expected ${JSON.stringify(fields)}, got ${JSON.stringify(actual)}`, { cause });
    }
  }
  async function capture(label) {
    // The observable state can change one frame before the corresponding paint.
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    const suffix = label === id ? id : `${id}-${label}`;
    await page.screenshot({ path: fileURLToPath(new URL(`browser-${device}-${suffix}.png`, output)) });
  }
  async function touchPoint(action) {
    await page.waitForFunction(key => window.__breakfastBallsState?.touch_targets[key]?.[3] >= 40, action);
    const { hud_size: [width, height], touch_targets } = await snapshot();
    const [x, y, w, h] = touch_targets[action];
    const box = await canvas.boundingBox();
    const point = { x: box.x + (x + w / 2) * box.width / width, y: box.y + (y + h / 2) * box.height / height };
    assert(await page.evaluate(({ x, y }) => document.elementFromPoint(x, y)?.id === 'canvas', point),
      `${action} must be reachable`);
    return point;
  }
  async function press(action) {
    if (mobile) {
      const { x, y } = await touchPoint(action);
      await page.touchscreen.tap(x, y);
    } else {
      const [x, y] = action.startsWith('course:') ? [320, 171 + Number(action.split(':')[1]) * 84] : desktop[action];
      const box = await canvas.boundingBox();
      await page.mouse.click(box.x + x * box.width / 1280, box.y + y * box.height / 800);
    }
  }
  async function rotate(viewport) {
    await page.setViewportSize(viewport);
    // The viewport can update a frame before Godot lays out the footer.
    // Wait for a second snapshot with the button in its new place before tapping.
    const resized = await page.waitForFunction(expected => {
      const state = window.__breakfastBallsState;
      const [width, height] = state.hud_size;
      const box = document.querySelector('#canvas').getBoundingClientRect();
      return Math.abs(box.width - expected.width) < 2
        && (width > height) === (expected.width > expected.height)
        && Math.abs(box.width / box.height - width / height) < 0.03 && state;
    }, viewport);
    await page.waitForFunction(previous => {
      const current = window.__breakfastBallsState;
      const [width, height] = current.hud_size;
      const [x, y, w, h] = current.touch_targets.choosecourse ?? [];
      return current !== previous && y > height * 0.65 && h >= 40
        && y + h <= height + 1 && x + w <= width + 1;
    }, resized);
    await resized.dispose();
  }

  try {
    await page.goto(url);
    const launch = page.getByRole('button', { name: /Play in browser/i });
    if (mobile) await launch.tap();
    else await launch.click();
    await expect({ state: 'menu', course_id: 'magnolia', mobile_layout: mobile });
    await press('courses');
    await expect({ course_preview: 0, donate_visible: false });
    for (let i = 0; i < courses.length; i++) {
      await press(`course:${i}`);
      await expect({ course_preview: i, course_id: 'magnolia' });
    }
    await press('coursetees:1');
    if (mobile) await press('closecourses');
    else await page.keyboard.press('Escape');
    await expect({ course_preview: -1, course_id: 'magnolia', tees: 0 });
    console.log('PASS', device, 'browse every course and cancel tentative course and tee changes');

    const index = courses.findIndex(course => course.id === id);
    const course = courses[index];
    await press('courses');
    await expect({ course_preview: 0 });
    await press(`course:${index}`);
    await expect({ course_preview: index });
    await press('coursetees:1');
    await capture(id);
    if (mobile) {
      await rotate({ width: 844, height: 390 });
      await expect({ course_preview: index });
      await capture('landscape');
      await rotate(portrait);
      await expect({ course_preview: index });
    }
    await press('choosecourse');
    await expect({ state: 'menu', course_index: index, course_id: id, course_preview: -1, tees: 1 });
    if (mobile) await press('setup');
    await press('trio:1');
    await expect({ amen_corner: true });
    if (mobile) await press('home');
    await press('play');
    await expect({ state: 'name_entry' });
    await press('confirmname');
    await expect({ state: 'aim', course_id: id, hole_index: course.trio[0], round_tees: 1 });
    const tee = await snapshot();
    assert.deepEqual(tee.round_holes, course.trio);
    const plans = JSON.parse(await readFile(new URL(`../game/courses/${id}.json`, import.meta.url), 'utf8'));
    const advance = plans[course.trio[0]].advance;
    assert(advance > 0 && Math.abs(tee.ball.z + advance) < 0.01, 'ball starts on the mapped club tee');
    await capture('tee');
    await press('map');
    await expect({ book_open: true });
    await capture('book');
    await press('closemap');
    await expect({ state: 'aim', book_open: false });
    assert.deepEqual((await snapshot()).ball, tee.ball);
    console.log('PASS', device, course.name, 'club tee, featured route and yardage book');

    if (mobile) {
      const cdp = await context.newCDPSession(page);
      const point = await touchPoint('swing');
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [point] });
      await page.waitForFunction(() => window.__breakfastBallsState.swing_power > 0.55);
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    } else {
      await page.keyboard.down('Space');
      await page.waitForFunction(() => window.__breakfastBallsState.charge > 0.55);
      await page.keyboard.up('Space');
    }
    await expect({ state: 'result', course_id: id });
    const shot = await snapshot();
    // An underpowered shot can reach water on Sawgrass 16 and incur a penalty.
    assert(shot.shot_time > 0 && [1, 2].includes(shot.strokes), 'one committed shot, with optional penalty');
    if (shot.strokes === 1) assert.notDeepEqual(shot.ball, tee.ball);
    assert.deepEqual(errors, []);
    console.log('PASS', device, 'first shot settles on the selected course');
  } catch (error) {
    console.error(device, 'browser diagnostics', errors);
    await capture('failure').catch(() => {});
    throw error;
  } finally {
    await context.close();
  }
}

try {
  if (process.argv.includes('--all')) {
    for (const { id } of courses) {
      await journey(id, false);
      await journey(id, true);
    }
  } else {
    await journey('sawgrass', false);
    await journey('pebble_beach', true);
  }
} finally {
  await browser.close();
}
