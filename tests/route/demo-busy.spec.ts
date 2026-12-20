import { test, expect, type Browser, type Page, type Route, type TestInfo } from '@playwright/test';
import { TRY_AGAIN } from './page-words';

// A busy demo when the page makes its workspace: the start (POST /workspace) is refused with 429 and Retry-After, as
// the edge refuses an address that sends too much. The page waits as long as Retry-After says, counting the seconds
// down in one sentence with no grey placeholders under it, asks again by itself with a growing pause, and draws the
// board once the start is answered. Refused for good, it sends the start four times in all and then says the demo is
// still busy, with Try again, which brings the board. The refusals are made in the browser alone, so the spec changes
// nothing on the fixture. At 1280 by 800 light and dark, and at a phone's size.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const START = /\/api\/v1\/workspace$/;
const busyIn = (seconds: number) =>
  `The demo is busy: trying again in ${seconds} ${seconds === 1 ? 'second' : 'seconds'}.`;
const GAVE_UP = 'The demo is still busy. Wait a minute, then press Try again.';
const EDGE_BUSY = 'Too many requests from your address: wait a few seconds and try again.\n';

/** The sizes are set by each test; the phone project would only repeat them. */
const once = (testInfo: TestInfo) => test.skip(testInfo.project.name === 'phone', 'Each size is set by the test itself.');

/** Refuses the next `times` starts as the edge does, with Retry-After `seconds`, and passes the rest on; counts them. */
async function refuseStarts(page: Page, times: number, seconds: number) {
  const sent: number[] = [];
  let left = times;
  await page.route(START, async (route: Route) => {
    if (route.request().method() !== 'POST') return route.continue();
    sent.push(Date.now());
    if (left-- > 0)
      return route.fulfill({
        status: 429,
        contentType: 'text/plain; charset=utf-8',
        headers: { 'Retry-After': String(seconds) },
        body: EDGE_BUSY,
      });
    return route.continue();
  });
  return sent;
}

// A documentation address of its own for each visitor, as the demo's edge writes it: the demo opens no workspace for a
// request whose address it cannot tell.
let visitorNumber = 0;
const nextAddress = () => `198.51.100.${(((process.pid * 13) % 150) + 20 + ++visitorNumber) % 250 + 1}`;

async function opened(browser: Browser, width: number, height: number, colorScheme: 'light' | 'dark') {
  const context = await browser.newContext({
    viewport: { width, height },
    colorScheme,
    extraHTTPHeaders: { 'X-Forwarded-For': nextAddress() },
  });
  return { context, page: await context.newPage() };
}

const SIZES = [
  { label: 'desk-light', width: 1280, height: 800, scheme: 'light' },
  { label: 'desk-dark', width: 1280, height: 800, scheme: 'dark' },
  { label: 'phone-light', width: 390, height: 844, scheme: 'light' },
] as const;

for (const size of SIZES)
  test(`two busy refusals: the countdown, then the board by itself, ${size.label}`, async ({ browser }, testInfo) => {
    once(testInfo);
    test.setTimeout(180_000);
    const { context, page } = await opened(browser, size.width, size.height, size.scheme);
    try {
      const sent = await refuseStarts(page, 2, 2);
      await page.goto(pagePath);
      const card = page.getByTestId('start-refused');
      await expect(card).toBeVisible({ timeout: 30_000 });
      const line = page.getByTestId('start-refused-line');
      await expect(line).toHaveText(/^The demo is busy: trying again in (2 seconds|1 second)\.$/);
      // One sentence, with no grey placeholders under it and none of the edge's own words.
      await expect(page.getByTestId('page-frame')).toHaveCount(0);
      await expect(page.locator('.mantine-Skeleton-root')).toHaveCount(0);
      await expect(page.locator('body')).not.toContainText('wait a few seconds');
      await expect(page.locator('body')).not.toContainText('wait an hour');
      const status = page.getByTestId('start-refused-status');
      await expect(status).toHaveAttribute('role', 'status');
      await expect(status).toHaveAttribute('aria-live', 'polite');
      await expect(status).toHaveText(busyIn(2));
      await page.screenshot({ path: testInfo.outputPath(`busy-${size.label}.png`) });
      // The second wait is twice the first.
      await expect(status).toHaveText(busyIn(4), { timeout: 10_000 });
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      await expect(card).toHaveCount(0);
      expect(sent).toHaveLength(3);
      expect(sent[1] - sent[0]).toBeGreaterThanOrEqual(1_900);
      expect(sent[2] - sent[1]).toBeGreaterThanOrEqual(3_900);
      await page.screenshot({ path: testInfo.outputPath(`board-after-busy-${size.label}.png`) });
    } finally {
      await context.close();
    }
  });

test('refused for good: four starts in all, then the demo is still busy, and Try again brings the board', async ({ browser }, testInfo) => {
  once(testInfo);
  test.setTimeout(180_000);
  const { context, page } = await opened(browser, 1280, 800, 'light');
  try {
    const sent = await refuseStarts(page, 1_000, 1);
    await page.goto(pagePath);
    const card = page.getByTestId('start-refused');
    await expect(card).toHaveAttribute('data-state', 'gave-up', { timeout: 60_000 });
    await expect(page.getByTestId('start-refused-line')).toHaveText(GAVE_UP);
    await expect(page.getByTestId('start-refused-status')).toHaveText(GAVE_UP);
    await page.screenshot({ path: testInfo.outputPath('gave-up-desk-light.png') });
    // Waits of 1, 2 and 4 seconds; nothing more is sent by itself.
    await page.waitForTimeout(10_000);
    expect(sent).toHaveLength(4);
    expect(sent[3] - sent[0]).toBeGreaterThanOrEqual(6_900);
    await page.unroute(START);
    await card.getByRole('button', { name: TRY_AGAIN }).click();
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
  } finally {
    await context.close();
  }
});
