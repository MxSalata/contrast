import { test, expect, type APIRequestContext, type Page, type TestInfo } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { DONE_TAB } from './page-words';

// The route's end on the board (AC-17): after today's release, the receipt of the shipment the guide records and the
// release of the last orders due now, the Due now tab says that every order due now is released, gives each standing
// release's packing list and leads to the Released tab, rather than showing an empty tab. Every figure is read from
// the page: the sentence's count is the Due box's, each link's count is its release's line on the Released tab and its
// packing list's own total. Tab from the Due now tab reaches the first link. The route is walked through the API as
// the guide's steps make it (the receipt's quantity and date are the reference's), from a reset of the workspace, and
// the workspace is put back to its first start at the end. The shortage left for later dates reads as calm on the board:
// no warning, no "Decision needed." and no filled button. Run at 1280 by 800 and 390 by 844 in Chromium, Firefox and
// WebKit (projects of playwright.config.ts), on either reading of the 21st day.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const SIZES = [
  { label: 'desk', width: 1280, height: 800 },
  { label: 'phone', width: 390, height: 844 },
] as const;

interface Receipts {
  shipments: Record<string, { id: string }>;
  scenarios: Record<string, { shipment: string; preview: { lines: { partId: string; quantity: number; expiryDate: string }[] } }>;
}
/** The receipt the guide records after today's release: the reference's scenario of it. */
function guideReceipt() {
  const file = join(referenceDir, 'receipts.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  const r = JSON.parse(readFileSync(file, 'utf8')) as Receipts;
  const scenario = r.scenarios.after_release_a91;
  return { shipmentId: r.shipments[scenario.shipment].id, lines: scenario.preview.lines };
}

const api = (route: string) => `${pagePath}api/v1${route}`;

async function post(request: APIRequestContext, route: string, data: unknown, keyed = false) {
  const now = await request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const headers: Record<string, string> = { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation) };
  if (keyed) headers['Idempotency-Key'] = randomUUID();
  const answer = await request.post(api(route), { headers, data });
  expect(answer.status(), `POST ${route} answers`).toBeLessThan(300);
  return answer.json();
}

const fromTheFirstStart = (request: APIRequestContext) => post(request, '/workspace/reset', {}, true);

async function releaseDueNow(request: APIRequestContext) {
  const preview = await post(request, '/releases/preview', { selection: 'due_now' });
  await post(request, '/releases', { previewToken: preview.previewToken }, true);
}

/** Today's release, the receipt the guide records, then the release of the orders it made ready. */
async function walkToTheEnd(request: APIRequestContext) {
  await fromTheFirstStart(request);
  await releaseDueNow(request);
  const receipt = guideReceipt();
  const preview = await post(request, '/receipts/preview', receipt);
  await post(request, '/receipts', { ...receipt, basedOnPlanId: preview.basis.planId }, true);
  // The receipt is recorded and the plan made again: the board answers on the new plan before the last release.
  await expect
    .poll(async () => (await (await request.get(api('/board?tab=due_now'))).json()).summary.dueNow.ready.orders, {
      message: 'the orders the receipt made ready',
      timeout: 60_000,
    })
    .toBeGreaterThan(0);
  await releaseDueNow(request);
}

const once = (testInfo: TestInfo) => test.skip(testInfo.project.name === 'phone', 'Each size is set by the test itself.');

/** The number at the head of a text. */
const leading = (text: string | null) => Number((text ?? '').replace(/,/g, '').match(/\d+/)?.[0] ?? NaN);

async function dueNowTab(page: Page) {
  // The answer's window of the order a first visit selects is closed first, where it covers the board.
  const window = page.getByRole('dialog').first();
  if (await window.isVisible().catch(() => false)) await page.keyboard.press('Escape');
  await page.getByTestId('board-tab-due_now').click();
  return page.getByTestId('board-done');
}

for (const size of SIZES)
  test(`the Due now tab at the route's end reads as done, with each release's packing list, ${size.label}`, async ({ page, browserName }, testInfo) => {
    once(testInfo);
    test.setTimeout(300_000);
    await page.setViewportSize({ width: size.width, height: size.height });
    await walkToTheEnd(page.request);
    try {
      await page.goto(pagePath);
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      // The end looks finished: a shortage left for later dates carries a clock in place of the warning, asks for no
      // decision as if it were due, and its "See the shortage" is not the filled button.
      // The Shortages region is found by its class: in our runs Firefox's page process has crashed on a search of the whole
      // page by role in the first seconds of this view, while the board is still drawing. The region's name is checked where
      // the first screen is read.
      const shortages = page.locator('.app-shortages').first();
      const seeLinks = shortages.getByTestId('shortage-list-link');
      await expect(seeLinks.first()).toBeVisible({ timeout: 60_000 });
      await expect(shortages.locator('[data-testid^="shortage-later-"]').first()).toBeVisible();
      await expect(shortages.locator('.app-warn')).toHaveCount(0);
      for (const variant of await seeLinks.evaluateAll((all) => all.map((a) => a.getAttribute('data-variant'))))
        expect(variant, 'See the shortage at the end is not filled').toBe('default');
      for (const text of await shortages.locator('[data-testid^="shortage-line-"]').allTextContents())
        expect(text, 'the line at the end').not.toContain('Decision needed.');
      await testInfo.attach('end-lines', {
        body: JSON.stringify(await shortages.locator('[data-testid^="shortage-line-"]').allTextContents()),
        contentType: 'application/json',
      });
      const done = await dueNowTab(page);
      await expect(done).toBeVisible({ timeout: 30_000 });
      await expect(page.getByText('No order is in this tab.')).toHaveCount(0);
      // The sentence's count is the Due box's released figure, and every order due now is released.
      const dueBox = leading(await page.getByTestId('due-card-due_now-headline').textContent());
      expect(dueBox).toBeGreaterThan(0);
      await expect(done).toContainText(DONE_TAB.allReleased(dueBox));
      const links = done.getByRole('link');
      await expect(links.first()).toBeVisible({ timeout: 30_000 });
      const shown = await links.evaluateAll((all) =>
        all.map((a) => ({ id: (a.getAttribute('data-testid') ?? '').replace('board-done-packing-list-', ''), text: a.textContent ?? '', href: a.getAttribute('href') ?? '' })),
      );
      await expect(done).toContainText(DONE_TAB.packFrom(dueBox, shown.length));
      // One link for each standing release, as the releases' own answer lists them.
      const releases = (await (await page.request.get(api('/releases'))).json()) as { items: { state: string }[] };
      expect(shown.length, 'a packing list for each standing release').toBe(
        releases.items.filter((r) => r.state === 'released').length,
      );
      await testInfo.attach('done', { body: JSON.stringify(shown), contentType: 'application/json' });
      await page.screenshot({ path: testInfo.outputPath(`done-${size.label}-${browserName}.png`), fullPage: false });
      await done.screenshot({ path: testInfo.outputPath(`done-block-${size.label}-${browserName}.png`) });
      await page.emulateMedia({ colorScheme: 'dark' });
      await page.screenshot({ path: testInfo.outputPath(`done-${size.label}-${browserName}-dark.png`), fullPage: false });
      await page.emulateMedia({ colorScheme: 'light' });
      // Tab from the Due now tab reaches the first link.
      await page.getByTestId('board-tab-due_now').focus();
      let reached = false;
      for (const key of browserName === 'webkit' ? ['Tab', 'Alt+Tab'] : ['Tab']) {
        await page.getByTestId('board-tab-due_now').focus();
        for (let i = 0; i < 8 && !reached; i++) {
          await page.keyboard.press(key);
          reached = await links.first().evaluate((a) => a === document.activeElement);
        }
        if (reached) break;
      }
      expect(reached, 'Tab from the Due now tab reaches the first packing list').toBe(true);
      // "See all ... released orders" selects the Released tab, whose banner gives each release's line.
      const releasedCount = leading(await page.getByTestId('board-tab-released').locator('.board-tab-count').textContent());
      expect(releasedCount).toBeGreaterThanOrEqual(dueBox);
      await done.getByRole('button', { name: DONE_TAB.seeReleased(releasedCount) }).click();
      await expect(page.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'true');
      await expect(page.getByTestId('board-tab-released')).toBeFocused();
      for (const link of shown) {
        const line = await page.getByTestId(`released-line-${link.id}`).textContent();
        const orders = Number((line ?? '').replace(/,/g, '').match(/: (\d+) orders? released/)?.[1] ?? NaN);
        expect(link.text, `the link of ${link.id} counts its release's orders`).toContain(DONE_TAB.packingList(orders));
      }
      // Each link opens its release's packing list, whose total is the link's count.
      for (const link of shown) {
        await page.goto(`${pagePath}${link.href}`);
        const totals = page.getByTestId('packing-totals');
        await expect(totals).toBeVisible({ timeout: 30_000 });
        await expect(page.getByTestId('packing-release-id')).toContainText(link.id);
        const total = leading(await totals.locator('dd').first().textContent());
        expect(link.text).toContain(DONE_TAB.packingList(total));
      }
    } finally {
      await fromTheFirstStart(page.request);
    }
  });
