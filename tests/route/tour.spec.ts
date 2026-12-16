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

  // The third card, over the shortage view, a page several screens long.
  await stepTo(page, 'The shortage and its options');
  await expect(page.getByTestId('packs-fewest')).toBeVisible({ timeout: 120_000 });
  await page.mouse.wheel(0, 1600);
  await page.waitForTimeout(800);
  // Scrolled away from the card's place, the card is still on the screen with its Next in reach.
  await expect(card(page)).toBeInViewport({ ratio: 1 });
  await expect(forward(page)).toBeInViewport({ ratio: 1 });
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
