import { randomUUID } from 'node:crypto';
import { test, expect, type Locator, type Page } from '@playwright/test';

// The tour holds on a real start: its card stays in reach while a long page scrolls under it (pinned to a corner of
// the screen on a desktop, in its bar on a phone), and it stays with the reader who presses the release's Packing list
// its sixth card speaks of, and comes back with them to the board. After the release the board's headline is whole
// under the header. The test releases today's orders, so each run first puts the workspace back to its first start.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

const card = (page: Page) => page.getByRole('region', { name: 'Tour', exact: true });
const forward = (page: Page) => card(page).getByTestId('kit-tour-forward');
const title = (page: Page) => card(page).locator('.kit-tour-title');

/**
 * The test releases today's orders, and the phone's run meets the desktop's release on the same start: every run first
 * puts the workspace back to its first start, so it begins with today's orders ready to release.
 */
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

/** The bottom of the page's sticky header. */
const headerBottom = (page: Page) =>
  page.locator('.app-header').evaluate((el) => el.getBoundingClientRect().bottom);

/** Whether the whole of an element shows on the screen, below the sticky header. */
async function wholeInView(page: Page, el: Locator): Promise<boolean> {
  const box = await el.boundingBox();
  const viewport = page.viewportSize();
  if (!box || !viewport) return false;
  return box.y >= (await headerBottom(page)) - 1 && box.y + box.height <= viewport.height + 1;
}

/** Goes on with Next (or past a step with "Skip this step") until the card's title is `name`. */
async function stepTo(page: Page, name: string) {
  for (let i = 0; i < 7; i++) {
    if ((await title(page).textContent()) === name) return;
    await forward(page).click();
    await page.waitForTimeout(400);
  }
  await expect(title(page)).toHaveText(name);
}

test('keeps its card in reach on a long page and through the Packing list and back, with the headline in view after the release', async ({
  page,
}, testInfo) => {
  test.setTimeout(240_000);
  const phone = testInfo.project.name === 'phone';
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.getByRole('button', { name: 'Take the tour' }).click();
  await expect(title(page)).toHaveText('The board', { timeout: 30_000 });

  // On a phone the card is the bar at the foot of the screen: no numbered mark stands over it and its buttons.
  const noMarkOnTheBar = async (when: string) => {
    if (!phone) return;
    await page.waitForTimeout(800);
    const bar = (await page.getByTestId('kit-tour-phone-bar').boundingBox())!;
    for (const mark of await page.locator('[data-kit-tour-mark]').all()) {
      const box = (await mark.boundingBox())!;
      expect(meet(box, bar), `mark ${await mark.textContent()} meets the tour's bar ${when}`).toBe(false);
    }
  };

  // The third card, over the shortage view, a page several screens long.
  await stepTo(page, 'The shortage and its options');
  await expect(page.getByTestId('packs-fewest')).toBeVisible({ timeout: 120_000 });
  await noMarkOnTheBar('on the third card');
  await page.mouse.wheel(0, 1600);
  await page.waitForTimeout(800);
  // Scrolled away from the card's place, the card is still on the screen with its Next in reach.
  await expect(card(page)).toBeInViewport({ ratio: 1 });
  await expect(forward(page)).toBeInViewport({ ratio: 1 });
  await noMarkOnTheBar('on the third card scrolled down');
  if (!phone) await expect(page.locator('[data-kit-tour-pinned]')).toHaveCount(1);
  await forward(page).click();
  await expect(title(page)).toHaveText('Choose Ask the dock, then Decide');

  // The fifth card asks for the review; the sixth for the Release button in it.
  await stepTo(page, "Review today's release");
  await page.locator('[data-kit-tour="release-today"] button').first().click();
  await forward(page).click();
  await expect(title(page)).toHaveText('Release these 94 orders');
  await page.getByTestId('release-approve').click();
  const packing = page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]');
  await expect(packing).toBeVisible({ timeout: 60_000 });
  await expect(card(page)).toContainText("The lots are reserved. Here is the release's Packing list to print");
  // The release is the headline's news: it shows whole under the header once the release has settled.
  await page.waitForTimeout(3_000);
  expect(await wholeInView(page, page.getByTestId('headline'))).toBe(true);
  await page.screenshot({ path: testInfo.outputPath('tour-released.png') });

  // The person presses the Packing list the card speaks of: the card goes with them.
  await packing.click();
  await expect(page.getByTestId('packing-list')).toBeVisible({ timeout: 30_000 });
  await expect(card(page)).toContainText(
    "The release's Packing list, to print. To go on with the tour, press Next or the link Back to the board.",
    { timeout: 15_000 },
  );
  await expect(title(page)).toHaveText('Release these 94 orders');
  await page.screenshot({ path: testInfo.outputPath('tour-packing-list.png') });
  // Down the list, a page many screens long, the card is still in reach.
  await page.mouse.wheel(0, 2400);
  await page.waitForTimeout(800);
  await expect(forward(page)).toBeInViewport({ ratio: 1 });

  // And back on the board it is there again, at the same step.
  await page.mouse.wheel(0, -4000);
  await page.getByTestId('packing-back').click();
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 30_000 });
  await expect(title(page)).toHaveText('Release these 94 orders', { timeout: 15_000 });
  await expect(card(page)).toContainText("The lots are reserved. Here is the release's Packing list to print");
  await expect(card(page)).toBeInViewport();
  await page.screenshot({ path: testInfo.outputPath('tour-back.png') });
});

type Rect = { x: number; y: number; width: number; height: number };
const meet = (a: Rect, b: Rect) =>
  a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;

/** The element the step rings, its box, and whether it is or holds the section the step names. */
async function ringed(page: Page, name: string) {
  const active = page.locator('[data-kit-tour-active="true"]');
  await expect(active).toHaveCount(1, { timeout: 15_000 });
  const names = await active.evaluate(
    (el, n) => el.getAttribute('data-kit-tour') === n || !!el.querySelector(`[data-kit-tour="${n}"]`),
    name,
  );
  expect(names, `the ringed element is or holds [data-kit-tour="${name}"]`).toBe(true);
  return (await active.boundingBox())!;
}

/** The card's box once it has stood still for a moment (it is placed again on every scroll and resize). */
async function settled(page: Page): Promise<Rect> {
  await page.waitForTimeout(700);
  return (await card(page).boundingBox())!;
}

test('@place the bubble stands beside what it names', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', "On a phone the card is the bar at the foot of the screen.");
  test.setTimeout(300_000);
  // A first visit's cards: the workspace back at its first start (the first test of this file releases).
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const at = `${width} by ${height}`;
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await page.evaluate(() => localStorage.clear());
    await page.goto(pagePath);
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
    await page.getByRole('button', { name: 'Take the tour' }).click();
    await expect(title(page)).toHaveText('The board', { timeout: 30_000 });

    // Step 1: beside the Start here row, clear of the row and of the Release box.
    const row = await ringed(page, 'why-not');
    let box = await settled(page);
    expect(box.width, `step 1 width at ${at}`).toBeGreaterThanOrEqual(320);
    expect(box.width, `step 1 width at ${at}`).toBeLessThanOrEqual(360);
    expect(meet(box, row), `step 1 meets the row at ${at}`).toBe(false);
    const keep = (await page.locator('[data-kit-tour-keep-clear]').first().boundingBox())!;
    expect(meet(box, keep), `step 1 meets the Release box at ${at}`).toBe(false);
    expect(box.x + box.width).toBeLessThanOrEqual(width);
    expect(box.y + box.height).toBeLessThanOrEqual(height);
    // The title at 16 px; the first line at the queue row's own text size; Under the hood open on a desktop.
    expect(await title(page).evaluate((el) => getComputedStyle(el).fontSize)).toBe('16px');
    const rowText = await page
      .locator('[data-kit-tour="why-not"]')
      .evaluate((el) => getComputedStyle(el.closest('tr')!.querySelector('td')!).fontSize);
    expect(await card(page).locator('.kit-tour-say').evaluate((el) => getComputedStyle(el).fontSize)).toBe(rowText);
    await expect(card(page).locator('details[open]')).toHaveCount(1);

    // Step 2: the window at the right, the bubble just left of it, three numbered marks on what the words number.
    await forward(page).click();
    await expect(title(page)).toHaveText("What Lakeview Supermarket's order needs", { timeout: 30_000 });
    const window = page.locator('.evidence-window');
    await expect(window).toBeVisible({ timeout: 60_000 });
    await ringed(page, 'evidence');
    box = await settled(page);
    expect(box.width, `step 2 width at ${at}`).toBeGreaterThanOrEqual(320);
    expect(box.width, `step 2 width at ${at}`).toBeLessThanOrEqual(360);
    const win = (await window.boundingBox())!;
    expect(meet(box, win), `step 2 meets the window at ${at}`).toBe(false);
    expect(win.x - (box.x + box.width), `step 2 gap to the window at ${at}`).toBeLessThanOrEqual(24);
    expect(win.x - (box.x + box.width)).toBeGreaterThanOrEqual(0);
    // Each mark stands beside its section while that section shows in the window; "(3)" brings the shipments, further
    // down the window, into its view, and their mark with them.
    const names = ['why-not-needs', 'why-not-left', 'why-not-shipments'];
    const besideIts = async (n: number) => {
      const m = page.locator(`[data-kit-tour-mark="${n}"]`);
      await expect(m).toHaveText(String(n), { timeout: 15_000 });
      const mb = (await m.boundingBox())!;
      const el = (await page.locator(`[data-kit-tour="${names[n - 1]}"]`).boundingBox())!;
      // From the mark's middle to the nearest point of its section's box.
      const cx = mb.x + mb.width / 2;
      const cy = mb.y + mb.height / 2;
      const dx = Math.max(el.x - cx, 0, cx - (el.x + el.width));
      const dy = Math.max(el.y - cy, 0, cy - (el.y + el.height));
      expect(Math.hypot(dx, dy), `mark ${n} beside its section at ${at}`).toBeLessThanOrEqual(32);
    };
    await besideIts(1);
    await besideIts(2);
    await card(page).locator('[data-kit-tour-mark-ref="3"]').click();
    const content = page.locator('.evidence-window-content');
    await expect
      .poll(
        async () => {
          const s = (await page.locator('[data-kit-tour="why-not-shipments"]').boundingBox())!;
          const c = (await content.boundingBox())!;
          return s.y >= c.y - 1 && s.y + Math.min(s.height, c.height) <= c.y + c.height + 1;
        },
        { message: `(3) brings the shipments into the window's view at ${at}`, timeout: 10_000 },
      )
      .toBe(true);
    await besideIts(3);

    // Step 5: beside the release box.
    await stepTo(page, "Review today's release");
    const release = await ringed(page, 'release');
    box = await settled(page);
    expect(box.width, `step 5 width at ${at}`).toBeGreaterThanOrEqual(320);
    expect(box.width, `step 5 width at ${at}`).toBeLessThanOrEqual(360);
    expect(meet(box, release), `step 5 meets the release box at ${at}`).toBe(false);
    await page.screenshot({ path: testInfo.outputPath(`tour-place-${width}x${height}.png`) });
    await card(page).getByRole('button', { name: 'Exit tour' }).click();
  }
});
