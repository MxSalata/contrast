import { randomUUID } from 'node:crypto';
import { test, expect, type Page } from '@playwright/test';

// The tour on a phone the size of a common one (390 by 844, a touch screen): its second card stands in the bar at the
// foot of the screen while the order's window is open as a sheet above it. The card's Back, Tour menu and Next are in
// the page's accessibility tree, nothing of the window lies over them, and a finger's tap on Next goes on to the third
// card, on the shortage view. A second walk goes through every card to the tour's end by a finger's taps alone: on each
// card its forward button is whole on the screen and a tap lands on it, its numbered marks stand on the screen and off
// the bar, and while the order's window is open the bar is compact and the control Next presses shows whole in the
// window, above the bar.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

const card = (page: Page) => page.getByRole('region', { name: 'Tour', exact: true });
const forward = (page: Page) => card(page).getByTestId('kit-tour-forward');
const title = (page: Page) => card(page).locator('.kit-tour-title');

test.use({ viewport: { width: 390, height: 844 } });

/** The workspace back at its first start, so the tour's cards are a first visit's. */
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

/** What lies at the middle of an element: whether a finger's tap there lands on the element itself. */
async function tapLandsOn(page: Page, testId: string) {
  const box = (await page.getByTestId(testId).boundingBox())!;
  const x = box.x + box.width / 2;
  const y = box.y + box.height / 2;
  const lands = await page.evaluate(
    ([x, y, id]) => {
      const el = document.elementFromPoint(x as number, y as number);
      const target = document.querySelector(`[data-testid="${id}"]`);
      return !!el && !!target && target.contains(el);
    },
    [x, y, testId] as const,
  );
  return { x, y, lands };
}

test("the order's sheet closed by hand at the second card stays closed, and Next goes on to the third card", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The phone project holds the tour on a phone.');
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.evaluate(() => localStorage.clear());
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.getByRole('button', { name: 'Take the tour' }).click();
  await expect(title(page)).toHaveText('The board', { timeout: 30_000 });
  await forward(page).tap();
  await expect(title(page)).toHaveText(/^What .+'s order needs$/, { timeout: 30_000 });
  const sheet = page.locator('.evidence-window');
  await expect(sheet).toBeVisible({ timeout: 60_000 });
  await page.waitForTimeout(1_500);
  await sheet.getByRole('button', { name: 'Close' }).first().tap();
  await expect(sheet).toHaveCount(0, { timeout: 10_000 });
  // The sheet stays closed while the card stands in the bar (the tour pressed Why not? once, as the step came).
  for (let i = 0; i < 8; i++) {
    await page.waitForTimeout(750);
    await expect(sheet, `the sheet is still closed ${(i + 1) * 750} ms after Close`).toHaveCount(0);
  }
  await expect(title(page)).toHaveText(/^What .+'s order needs$/);
  await page.screenshot({ path: testInfo.outputPath('tour-phone-closed-step2.png') });
  await expect(forward(page)).toBeEnabled({ timeout: 60_000 });
  await forward(page).tap();
  await expect(title(page)).toHaveText('The shortage and its options', { timeout: 60_000 });
  await expect(page).toHaveURL(/#\/shortages\//);
});

test("a finger takes the tour from its second card, over the order's window, to its third", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The phone project holds the tour on a phone.');
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.evaluate(() => localStorage.clear());
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.getByRole('button', { name: 'Take the tour' }).click();
  await expect(title(page)).toHaveText('The board', { timeout: 30_000 });

  // Step 1 to step 2: Next presses Why not? on the Start here row, and the order's window opens as a sheet.
  await forward(page).tap();
  await expect(title(page)).toHaveText(/^What .+'s order needs$/, { timeout: 30_000 });
  const sheet = page.locator('.evidence-window.evidence-sheet');
  await expect(sheet).toBeVisible({ timeout: 60_000 });
  await expect(card(page).getByTestId('kit-tour-next')).toHaveText('Next presses See the shortage.', { timeout: 60_000 });
  await page.waitForTimeout(800);

  // The card is in the bar at the foot of the screen, outside the window, and the sheet ends above the bar.
  const bar = page.getByTestId('kit-tour-phone-bar');
  await expect(bar).toContainText('Next presses See the shortage.');
  await expect(card(page)).toBeInViewport({ ratio: 1 });
  const barBox = (await bar.boundingBox())!;
  const sheetBox = (await sheet.boundingBox())!;
  expect(sheetBox.y + sheetBox.height, "the window's sheet ends above the tour's bar").toBeLessThanOrEqual(barBox.y + 1);

  // The card's three buttons are in the page's accessibility tree, as a screen reader finds them.
  const tree = await page.locator('body').ariaSnapshot();
  for (const name of ['Back', 'Tour menu', 'Next']) expect(tree, `button "${name}" in the tree`).toContain(`button "${name}"`);
  await expect(card(page).getByRole('button', { name: 'Next', exact: true })).toBeEnabled();
  await expect(card(page).getByRole('button', { name: 'Tour menu' })).toBeVisible();

  // Nothing of the window lies over Next or the Tour menu: a tap at their middle lands on them.
  const next = await tapLandsOn(page, 'kit-tour-forward');
  expect(next.lands, "a tap on Next lands on Next, not on the order's window").toBe(true);
  await page.screenshot({ path: testInfo.outputPath('tour-phone-step2.png') });

  // A finger's tap on Next: the window's See the shortage is pressed and the third card stands on the shortage view.
  await page.touchscreen.tap(next.x, next.y);
  await expect(title(page)).toHaveText('The shortage and its options', { timeout: 60_000 });
  await expect(page).toHaveURL(/#\/shortages\//);
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText('Next pressed See the shortage.');
  await expect(bar).toContainText('The shortage and its options');
  await page.screenshot({ path: testInfo.outputPath('tour-phone-step3.png') });
});

/** What a phone shows of the card that stands now: its forward button, its marks, the open sheet and what it asks for. */
async function cardOnScreen(page: Page) {
  return page.evaluate(() => {
    const box = (el: Element | null) => {
      if (!el) return null;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0 ? { top: r.top, bottom: r.bottom, left: r.left, right: r.right } : null;
    };
    const forward = document.querySelector('[data-testid="kit-tour-forward"]');
    const f = box(forward);
    const hit = f ? document.elementFromPoint((f.left + f.right) / 2, (f.top + f.bottom) / 2) : null;
    const sheet = document.querySelector('.evidence-window.evidence-sheet:not(.evidence-minimised)');
    const scroller = sheet ? [...sheet.querySelectorAll('*')].find((el) => el.scrollHeight > el.clientHeight + 1 && ['auto', 'scroll'].includes(getComputedStyle(el).overflowY)) : null;
    return {
      forward: f,
      lands: !!hit && !!forward && forward.contains(hit),
      bar: box(document.querySelector('[data-testid="kit-tour-phone-bar"]')),
      marks: [...document.querySelectorAll('[data-kit-tour-mark]')].map(box).filter((b) => b !== null),
      sheet: box(sheet),
      sheetView: box(scroller ?? null),
      asked: box(sheet?.querySelector('[data-kit-tour-try]') ?? null),
      cameShown: !!box(document.querySelector('[data-testid="kit-tour-phone-bar"] [data-testid="kit-tour-came"]')),
      width: window.innerWidth,
      height: window.innerHeight,
    };
  });
}

test('a finger walks every card of the tour to its end', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The phone project holds the tour on a phone.');
  test.setTimeout(420_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.evaluate(() => localStorage.clear());
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.getByRole('button', { name: 'Take the tour' }).click();

  const titles = [
    'The board',
    /^What .+'s order needs$/,
    'The shortage and its options',
    /^Choose .+, then Decide$/,
    "Review today's release",
    /^Release these \d+ orders$/,
    // The walk skips the release on the sixth card, so the seventh speaks of today's orders, not the last few.
    /^Record the \d+ packs and release today's orders$/,
  ];
  for (const [i, name] of titles.entries()) {
    const n = i + 1;
    await expect(title(page), `card ${n}'s title`).toHaveText(name, { timeout: 60_000 });
    // A card that waits for Supply Chain Orchestrator holds its forward button until the analysis is in, or offers
    // Skip this step once it has waited its longest.
    await expect(forward(page), `card ${n}'s forward button can be pressed`).toBeEnabled({ timeout: 120_000 });
    await page.waitForTimeout(1_000);
    const seen = await cardOnScreen(page);
    const f = seen.forward!;
    expect(f, `card ${n}: its forward button is drawn`).not.toBeNull();
    expect(f.top >= 0 && f.left >= 0 && f.bottom <= seen.height && f.right <= seen.width, `card ${n}: its forward button is whole on the screen`).toBe(true);
    expect(seen.lands, `card ${n}: a tap on its forward button lands on it`).toBe(true);
    for (const m of seen.marks) {
      expect(m.top >= 0 && m.left >= 0 && m.bottom <= seen.height && m.right <= seen.width, `card ${n}: a numbered mark stands on the screen`).toBe(true);
      if (seen.bar) expect(m.bottom <= seen.bar.top || m.top >= seen.bar.bottom, `card ${n}: a numbered mark stands off the bar`).toBe(true);
    }
    if (n === 2) {
      expect(seen.sheet, `card ${n}: the window's sheet is open`).not.toBeNull();
      expect(seen.asked, `card ${n}: what Next presses is in the window`).not.toBeNull();
    }
    if (seen.sheet && seen.bar) {
      expect(seen.sheet.bottom, `card ${n}: the window's sheet ends above the bar`).toBeLessThanOrEqual(seen.bar.top + 1);
      expect(seen.cameShown, `card ${n}: the bar is compact while the sheet is open`).toBe(false);
      if (seen.asked) {
        const view = seen.sheetView ?? seen.sheet;
        expect(seen.asked.top >= view.top - 1 && seen.asked.bottom <= view.bottom + 1, `card ${n}: what Next presses shows whole in the window`).toBe(true);
        expect(seen.asked.bottom, `card ${n}: what Next presses stands above the bar`).toBeLessThanOrEqual(seen.bar.top);
      }
    }
    await page.screenshot({ path: testInfo.outputPath(`tour-phone-card-${n}.png`) });
    await forward(page).tap();
  }
  await expect(page.getByRole('heading', { name: 'That is the tour.' })).toBeVisible({ timeout: 30_000 });
  await page.screenshot({ path: testInfo.outputPath('tour-phone-end.png') });
});
