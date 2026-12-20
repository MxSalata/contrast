import { test, expect } from '@playwright/test';

// "Why not?" on an order whose row is already whole on the screen leaves the page where it is: the answer's window
// opens over it, and once closed the reader is where they were, with the row in sight. A row near the board's foot is
// no reason to scroll the page to its end. The test only reads: nothing is decided or released.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

test("keeps the page where it is for Why not? on a row already in view near the board's foot", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'on a phone the answer is a sheet over the lower part of the screen');
  test.setTimeout(120_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  // The first visit opens Lakeview Supermarket's answer by itself: it is closed first, so the board is the reader's.
  await page.waitForTimeout(1_500);
  if (await page.getByRole('dialog').count()) await page.keyboard.press('Escape');
  await page.evaluate(() => window.scrollTo(0, 200));
  await page.waitForTimeout(500);
  const before = await page.evaluate(() => window.scrollY);
  const end = await page.evaluate(() => document.documentElement.scrollHeight - window.innerHeight);
  // The lowest "Why not?" whose row is whole on the screen.
  const low = await page.evaluate(() => {
    const header = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
    const rows = Array.from(document.querySelectorAll<HTMLElement>('[data-order-id]')).filter((row) => {
      const box = row.getBoundingClientRect();
      return row.querySelector('[data-testid^="why-not-"]') && box.top >= header + 40 && box.bottom <= window.innerHeight;
    });
    const last = rows.at(-1);
    return last ? last.querySelector<HTMLElement>('[data-testid^="why-not-"]')!.dataset.testid! : null;
  });
  expect(low).not.toBeNull();
  await page.getByTestId(low!).click();
  await expect(page.getByTestId('evidence-heading')).toBeVisible({ timeout: 30_000 });
  await page.waitForTimeout(1_000);
  const after = await page.evaluate(() => window.scrollY);
  await page.screenshot({ path: testInfo.outputPath('why-not-low-row.png') });
  testInfo.annotations.push({ type: 'scroll', description: `before ${before}, after ${after}, page end ${end}` });
  expect(Math.abs(after - before)).toBeLessThanOrEqual(2);
});

test("spans the window with Why not?'s lots table, its heading's two lines over each lot's two lines", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'on a phone the answer is a sheet over the lower part of the screen');
  test.setTimeout(120_000);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  // The first visit opens Lakeview's answer by itself; when it has not opened within a few seconds, open it here.
  const opened = await page
    .getByRole('dialog')
    .first()
    .waitFor({ timeout: 5_000 })
    .then(() => true)
    .catch(() => false);
  if (!opened) await page.getByTestId('why-not-93').click();
  await page.getByRole('dialog').getByText('Lots passed over', { exact: true }).first().click();
  const heading = page.getByTestId('lots-column-lot');
  await expect(heading).toBeVisible({ timeout: 60_000 });
  const look = await heading.evaluate((th) => {
    const table = th.closest('table')!;
    const block = table.closest('.ev-block')!;
    const top = (e: Element) => Math.round(e.getBoundingClientRect().top);
    const heads = [...th.querySelectorAll('.ev-line')].map(top);
    const cell = table.querySelector('tbody tr th')!;
    // Each line of the lot's cell: its expiry and its id share the first, its reason is the second.
    const first = [cell.querySelector('.ev-nowrap')!, cell.querySelector('.ev-lot-id')!].map(
      (e) => e.getBoundingClientRect().bottom,
    );
    const reason = cell.querySelector('.ev-line-reason')!.getBoundingClientRect();
    return {
      share: table.getBoundingClientRect().width / block.getBoundingClientRect().width,
      headLines: new Set(heads).size,
      firstLine: Math.abs(first[0] - first[1]),
      under: reason.top >= Math.max(...first) - 1,
    };
  });
  expect(look.share, 'the lots table spans the window').toBeGreaterThan(0.95);
  expect(look.headLines, 'the heading in two lines').toBe(2);
  expect(look.firstLine, "the lot's expiry and id on one line").toBeLessThanOrEqual(3);
  expect(look.under, 'the reason under them').toBe(true);
  await page.getByRole('dialog').screenshot({ path: testInfo.outputPath('lots-passed-over.png') });
});
