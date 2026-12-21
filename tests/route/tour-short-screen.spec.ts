import { randomUUID } from 'node:crypto';
import { test, expect, type Page } from '@playwright/test';

// The tour on a short laptop screen (911 by 512 CSS pixels at a scale of 1.5: a 1366 by 768 screen at 150 %): on every
// one of its seven cards, Back, the Tour menu and Next lie whole inside the window and below the header, and nothing
// stands over them. A card taller than the room under the header keeps its buttons in view and scrolls its words. At
// 1280 by 800 the second card's words have the room they need and do not scroll. The workspace is put back to its
// first start before each walk.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const SHORT = { width: 911, height: 512 };

const card = (page: Page) => page.getByRole('region', { name: 'Tour', exact: true });
const forward = (page: Page) => card(page).getByTestId('kit-tour-forward');
const title = (page: Page) => card(page).locator('.kit-tour-title');

test.use({ viewport: SHORT, deviceScaleFactor: 1.5 });

async function fromTheFirstStart(page: Page) {
  const api = (route: string) => `${pagePath}api/v1${route}`;
  const now = await page.request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post(api('/workspace/reset'), {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

/** Takes the tour from a fresh board: the workspace at its first start, the tour's own progress forgotten. */
async function freshTour(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.evaluate(() => localStorage.clear());
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.getByRole('button', { name: 'Take the tour' }).click();
  await expect(title(page)).toHaveText('The board', { timeout: 30_000 });
}

/** Waits until the card's Next can be pressed (it waits while the shortage is read or analysed), then a moment more. */
async function ready(page: Page) {
  await expect(forward(page)).not.toHaveAttribute('data-waiting', 'true', { timeout: 180_000 });
  await expect(forward(page)).toBeEnabled({ timeout: 180_000 });
  await page.waitForTimeout(800);
}

/** Every button of the card's row: whole in the window, below the header (outside a dialog), and the topmost at its middle. */
async function buttonsInView(page: Page, at: string) {
  const buttons = card(page).locator('.kit-tour-buttons button');
  const n = await buttons.count();
  expect(n, `the card's buttons at ${at}`).toBeGreaterThanOrEqual(2);
  const inDialog = await card(page).evaluate((el) => !!el.closest('[role="dialog"], [aria-modal="true"]'));
  const header = await page.locator('.app-header').evaluate((el) => el.getBoundingClientRect().bottom);
  for (let i = 0; i < n; i++) {
    const b = buttons.nth(i);
    const name = ((await b.textContent()) ?? '').trim() || `button ${i + 1}`;
    const box = (await b.boundingBox())!;
    expect(box.x, `${name} left edge at ${at}`).toBeGreaterThanOrEqual(0);
    expect(box.y, `${name} top at ${at}`).toBeGreaterThanOrEqual(inDialog ? 0 : header - 1);
    expect(box.x + box.width, `${name} right edge at ${at}`).toBeLessThanOrEqual(SHORT.width);
    expect(box.y + box.height, `${name} foot at ${at}`).toBeLessThanOrEqual(SHORT.height);
    const top = await b.evaluate((el) => {
      const r = el.getBoundingClientRect();
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return !!hit && (el === hit || el.contains(hit));
    });
    expect(top, `${name} is the topmost at its middle at ${at}`).toBe(true);
  }
}

test('on a short screen every card of the tour keeps Back, the Tour menu and Next whole in the window', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The test sets its own short window: one run is enough.');
  test.setTimeout(600_000);
  await freshTour(page);
  const seen: string[] = [];
  for (let step = 1; step <= 7; step++) {
    await ready(page);
    const now = (await title(page).textContent()) ?? '';
    seen.push(now);
    await buttonsInView(page, `step ${step} (${now})`);
    if (step === 2) {
      // The second card, beside the order's open "Why not?" window: its words scroll inside it, its buttons stay put.
      await expect(page.locator('.evidence-window')).toBeVisible({ timeout: 60_000 });
      const body = card(page).locator('.kit-tour-body');
      const scrolls = await body.evaluate((el) => el.scrollHeight > el.clientHeight + 1);
      expect(scrolls, "the second card's words scroll at 911 by 512").toBe(true);
      const before = (await card(page).locator('.kit-tour-buttons').boundingBox())!;
      await body.evaluate((el) => el.scrollTo({ top: el.scrollHeight }));
      await page.waitForTimeout(300);
      const after = (await card(page).locator('.kit-tour-buttons').boundingBox())!;
      expect(Math.abs(after.y - before.y), 'the buttons stay where they are as the words scroll').toBeLessThanOrEqual(1);
      await body.evaluate((el) => el.scrollTo({ top: 0 }));
      for (const colorScheme of ['light', 'dark'] as const) {
        await page.emulateMedia({ colorScheme });
        await page.waitForTimeout(600);
        await buttonsInView(page, `step 2 (${colorScheme})`);
        await page.screenshot({ path: testInfo.outputPath(`tour-step-2-911x512-${colorScheme}.png`) });
      }
      await page.emulateMedia({ colorScheme: 'light' });
    }
    if (step < 7) {
      await forward(page).click();
      await expect(title(page)).not.toHaveText(now, { timeout: 60_000 });
    }
  }
  expect(new Set(seen).size, `seven cards: ${seen.join(' | ')}`).toBe(7);
});

test('at 1280 by 800 the second card has the room its words need and does not scroll', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The test sets its own window: one run is enough.');
  test.setTimeout(300_000);
  await page.setViewportSize({ width: 1280, height: 800 });
  await freshTour(page);
  await ready(page);
  await forward(page).click();
  await expect(title(page)).toHaveText("What Lakeview Supermarket's order needs", { timeout: 60_000 });
  await expect(page.locator('.evidence-window')).toBeVisible({ timeout: 60_000 });
  await ready(page);
  for (const colorScheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme });
    await page.waitForTimeout(600);
    const room = await card(page)
      .locator('.kit-tour-body')
      .evaluate((el) => ({ scroll: el.scrollHeight, client: el.clientHeight }));
    expect(room.scroll, `the second card's words at 1280 by 800 (${colorScheme})`).toBeLessThanOrEqual(room.client + 1);
    const box = (await card(page).boundingBox())!;
    expect(box.y + box.height).toBeLessThanOrEqual(800);
    await page.screenshot({ path: testInfo.outputPath(`tour-step-2-1280x800-${colorScheme}.png`) });
  }
});
