import { test, expect, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// The release review's orders left out, on a real instance through the real gateway, at 1280 by 800.
// Each left-out order is pressed like a link: by the keyboard, it closes the review as Discard does, nothing is
// reserved, and that order's "Why not?" opens with the focus on its heading. Closing that window puts the focus on the
// order's own "Why not?" on the board, never on the page's body.
// The workspace is reset first, so the release review leaves orders out whatever ran before; nothing is released or
// decided.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

function readJson(name: string) {
  const file = join(referenceDir, name);
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}
const demoPosition = () => (readJson('extras.json') as { demonstrationOrder: { position: number } }).demonstrationOrder.position;

/** The page open, the start row drawn and the board's first reads over, so nothing is still "Checking.". */
async function openBoard(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId(`order-row-${demoPosition()}`)).toBeAttached({ timeout: 120_000 });
  await expect
    .poll(() => page.evaluate(() => document.body.innerText.includes('Checking.')), { timeout: 240_000, intervals: [1_000] })
    .toBe(false);
}

async function resetWorkspace(page: Page) {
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

async function releasedOrders(page: Page): Promise<number> {
  const board = await (await page.request.get(`${pagePath}api/v1/board?tab=released`)).json();
  return board.tabs.released as number;
}

test("opens a left-out order's Why not? from the release review, closing the review first", async ({ page }, testInfo) => {
  test.skip(/phone/.test(testInfo.project.name), 'The left-out orders are pressed by the keyboard at desktop width.');
  test.setTimeout(300_000);
  await resetWorkspace(page);
  await openBoard(page);
  expect(await releasedOrders(page), 'nothing released at the start').toBe(0);
  await page.getByTestId('review-today').click();
  const review = page.getByTestId('release-preview');
  await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 60_000 });
  const leftOut = review.getByTestId('release-review-excluded').getByRole('button');
  // Today's preview leaves out the orders due now that are not ready, each by its queue place, store and state.
  await expect(leftOut.first()).toBeVisible();
  const first = leftOut.first();
  const words = ((await first.textContent()) ?? '').trim();
  const match = /^(\d+) (.+?) \((short of .+|stock of .+ expires too soon)\)$/.exec(words);
  expect(match, `a left-out order reads "<queue> <store> (<state> of <ingredient>)": ${words}`).not.toBeNull();
  const [, position, store] = match!;
  await expect(first).toHaveAccessibleDescription("Closes this review and opens the order's Why not?");

  // By the keyboard: the focus is on the order's words inside the review, and Enter presses them.
  await first.focus();
  await expect(first).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(review, 'the review closes as its Discard does').toBeHidden({ timeout: 15_000 });
  const heading = page.getByTestId('evidence-heading');
  await expect(heading, "the order's Why not? takes the focus").toBeFocused({ timeout: 30_000 });
  await expect(page.getByTestId('evidence-panel')).toContainText(store, { timeout: 30_000 });
  await expect(page).toHaveURL(/#\/orders\/[0-9a-f-]+$/);
  const row = page.getByTestId(`order-row-${position}`);
  await expect(row).toHaveAttribute('aria-selected', 'true');
  expect(await releasedOrders(page), 'nothing is reserved').toBe(0);

  // Closing the window puts the focus on the order's own Why not? on the board.
  await page.getByTestId('evidence-title-bar').getByRole('button', { name: 'Close', exact: true }).click();
  await expect(row.getByTestId(`why-not-${position}`)).toBeFocused({ timeout: 15_000 });
});
