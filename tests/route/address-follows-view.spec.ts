import { test, expect, type Page } from '@playwright/test';

// The address names the view in front of the visitor and nothing else, on a real start. A first visit marks the start
// order on the board ("Start here") and leaves the board's own address. "Why not?" opens the order's window at the
// order's address, and closing the window returns the address to the board, with the row still marked. Back and
// Forward walk the two views in order, a reload of the board shows the board with the same row marked and no window,
// and the order's address opened afresh (a shared link) opens that order's window. An address the page does not know
// shows the board under the board's own address.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const BOARD = /^(#\/?)?$/;
const ORDER = /^#\/orders\/[^/]+$/;

const hash = (page: Page) => new URL(page.url()).hash;
const marked = (page: Page) => page.locator('tr[aria-selected="true"]');
const frame = (page: Page) => page.locator('.evidence-window');

test('the address follows the board and the order window, through Back, Forward, a reload and a shared link', async ({ page, browser }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The addresses are the same at every size; the desktop walks them.');
  test.setTimeout(240_000);

  await page.goto(pagePath);
  await expect(marked(page).getByTestId('start-here')).toHaveCount(1, { timeout: 120_000 });
  expect(hash(page), 'a first visit marks the start order and keeps the board address').toMatch(BOARD);
  await expect(frame(page)).toHaveCount(0);
  const startId = await marked(page).getAttribute('data-order-id');
  expect(startId, 'the marked row names its order').toBeTruthy();

  await marked(page).getByRole('button', { name: /^Why not\?/ }).click();
  await expect(frame(page)).toBeVisible({ timeout: 30_000 });
  await expect.poll(() => hash(page), { timeout: 10_000 }).toMatch(ORDER);
  const orderHash = hash(page);
  expect(decodeURIComponent(orderHash)).toBe(`#/orders/${startId}`);

  await page.getByRole('dialog').getByRole('button', { name: 'Close', exact: true }).click();
  await expect(frame(page)).toHaveCount(0, { timeout: 10_000 });
  expect(hash(page), 'closing the window returns the address to the board').toBe('#/');
  await expect(marked(page)).toHaveAttribute('data-order-id', startId!);

  await page.goBack();
  await expect(frame(page), 'Back reopens the order window').toBeVisible({ timeout: 30_000 });
  expect(hash(page)).toBe(orderHash);
  await page.goForward();
  await expect(frame(page), 'Forward closes it again').toHaveCount(0, { timeout: 10_000 });
  expect(hash(page)).toBe('#/');

  await page.reload();
  await expect(marked(page)).toHaveAttribute('data-order-id', startId!, { timeout: 120_000 });
  expect(hash(page), 'a reload of the board shows the board').toBe('#/');
  await expect(frame(page)).toHaveCount(0);

  // A shared link: a browser of its own, with nothing kept from this visit.
  const other = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const shared = await other.newPage();
  await shared.goto(new URL(`${pagePath}${orderHash}`, page.url()).href);
  await expect(frame(shared), "an order's link opens that order").toBeVisible({ timeout: 120_000 });
  expect(hash(shared)).toBe(orderHash);
  await other.close();

  await page.goto(`${pagePath}#/nowhere`);
  await expect.poll(() => hash(page), { timeout: 60_000 }).toBe('#/');
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
});
