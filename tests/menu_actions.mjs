// Use the hit areas from the rendered HUD. The bridge is observation-only.
import assert from 'node:assert/strict';

export async function pressMenu(page, action) {
  await page.waitForFunction(key => window.__breakfastBallsState?.touch_targets[key]?.[3] > 0, action);
  const { hud_size: [width, height], touch_targets, mobile_layout } = await page.evaluate(() => window.__breakfastBallsState);
  const [x, y, w, h] = touch_targets[action];
  const box = await page.locator('#canvas').boundingBox();
  assert(x >= -1 && y >= -1 && x + w <= width + 1 && y + h <= height + 1, action + ' fits the HUD');
  const px = box.x + (x + w / 2) * box.width / width;
  const py = box.y + (y + h / 2) * box.height / height;
  if (mobile_layout) await page.touchscreen.tap(px, py);
  else await page.mouse.click(px, py);
}
