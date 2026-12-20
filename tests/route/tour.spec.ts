import { randomUUID } from 'node:crypto';
import { test, expect, type Locator, type Page } from '@playwright/test';

// The options' heading once the product has analysed the issue: its issue analysis keeps them.
const OPTIONS_IN_PRODUCT = "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis";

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

/**
 * Goes on with Next (or past a step with "Skip this step") until the card's title is `name`. Each press waits until
 * Next can be pressed (it waits while the shortage is read or analysed) and then until the next card is up (Next may
 * first show the press it makes), so no press lands on the card after.
 */
async function stepTo(page: Page, name: string) {
  for (let i = 0; i < 7; i++) {
    const was = await title(page).textContent({ timeout: 60_000 });
    if (was === name) return;
    // A step that waits offers "Skip this step" after a while: the walk waits for the step's own end instead.
    await expect(forward(page)).not.toHaveAttribute('data-waiting', 'true', { timeout: 180_000 });
    await expect(forward(page)).toBeEnabled({ timeout: 180_000 });
    await forward(page).click();
    await expect(title(page)).not.toHaveText(was ?? '', { timeout: 60_000 });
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

  // The fifth card's press is the review's, which the reader makes here: the tour goes on to the sixth by itself, which
  // asks for the Release button in it.
  await stepTo(page, "Review today's release");
  await page.locator('[data-kit-tour="release-today"] button').first().click();
  await expect(title(page)).toHaveText('Release these 94 orders', { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText("You pressed Review today's release.");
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
    // The title at 16 px; the first line at the queue row's own text size; Under the hood folded on a first visit.
    expect(await title(page).evaluate((el) => getComputedStyle(el).fontSize)).toBe('16px');
    const rowText = await page
      .locator('[data-kit-tour="why-not"]')
      .evaluate((el) => getComputedStyle(el.closest('tr')!.querySelector('td')!).fontSize);
    expect(await card(page).locator('.kit-tour-say').evaluate((el) => getComputedStyle(el).fontSize)).toBe(rowText);
    const hood = card(page).getByTestId('kit-tour-hood');
    await expect(hood).not.toHaveAttribute('open');
    // Folded, the card is shorter than it is with the hood open, and once opened the hood stays open on the cards
    // after (step 2's below).
    const folded = (await card(page).boundingBox())!.height;
    await hood.locator('summary').click();
    await expect(hood).toHaveAttribute('open', '');
    box = await settled(page);
    expect(folded, `step 1 folded is shorter than open at ${at}`).toBeLessThan(box.height);
    // Opened, the larger card still stands clear of the row and of the Release box, inside the window.
    expect(meet(box, row), `step 1 opened meets the row at ${at}`).toBe(false);
    expect(meet(box, keep), `step 1 opened meets the Release box at ${at}`).toBe(false);
    expect(box.x + box.width).toBeLessThanOrEqual(width);
    expect(box.y + box.height).toBeLessThanOrEqual(height);

    // Step 2: the window at the right, the bubble just left of it, three numbered marks on what the words number.
    await forward(page).click();
    await expect(title(page)).toHaveText("What Lakeview Supermarket's order needs", { timeout: 30_000 });
    const window = page.locator('.evidence-window');
    await expect(window).toBeVisible({ timeout: 60_000 });
    // Opened on the first card, Under the hood is open on the second.
    await expect(card(page).getByTestId('kit-tour-hood')).toHaveAttribute('open', '');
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

test('@place the seventh card stands clear of the marked row it asks the reader to press in', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', "On a phone the card is the bar at the foot of the screen.");
  test.setTimeout(600_000);
  // Skipped to the seventh card with nothing released, its title speaks of today's orders, not of the last 3.
  await page.setViewportSize({ width: 1280, height: 800 });
  await freshTour(page);
  await stepTo(page, "Record the 117 packs and release today's orders");
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
  ]) {
    const at = `${width} by ${height}`;
    await page.setViewportSize({ width, height });
    await freshTour(page);
    // The route as a first visit walks it: Ask the dock decided, today's 94 orders released, then the seventh card.
    await stepTo(page, 'Choose Ask the dock, then Decide');
    await page
      .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
      .getByRole('radio', { name: /^A Ask the dock/ })
      .click();
    await page.getByTestId('decide-button').click();
    await expect(forward(page)).toHaveText('Next', { timeout: 120_000 });
    await stepTo(page, 'Release these 94 orders');
    await page.getByTestId('release-approve').click();
    await expect(forward(page)).toHaveText('Next', { timeout: 60_000 });
    await forward(page).click();
    // The title keeps its last figure on the line of the word before it: "the last 3" never leaves a lone "3".
    await expect(title(page)).toHaveText('Record the 117 packs and release the last 3', { timeout: 30_000 });
    expect(await title(page).textContent()).toBe('Record the 117 packs and release the last\u00a03');
    await page.locator('[data-kit-tour="receipt-next"] a[href*="/shortages/"]').first().click();
    // On the shortage view: the card stands beside the marked row, which it rings, and covers neither the row nor its
    // Record receipt, both whole on the screen with the card.
    const row = page.locator('tr[data-suggested]');
    const record = row.locator('[data-testid^="record-receipt-"]');
    await expect(record).toHaveAttribute('data-kit-tour-try', /.+/, { timeout: 30_000 });
    await ringed(page, 'receipt-row');
    // The view looks at the marked row again 400 and 1,200 ms after it opens: the card is measured once both are past.
    await page.waitForTimeout(1_300);
    const box = await settled(page);
    const rowBox = (await row.boundingBox())!;
    const recordBox = (await record.boundingBox())!;
    expect(meet(box, rowBox), `the card meets the marked row at ${at}`).toBe(false);
    expect(meet(box, recordBox), `the card meets its Record receipt at ${at}`).toBe(false);
    expect(await wholeInView(page, row), `the marked row whole on the screen at ${at}`).toBe(true);
    expect(await wholeInView(page, record), `its Record receipt whole on the screen at ${at}`).toBe(true);
    expect(box.y, `the card below the header at ${at}`).toBeGreaterThanOrEqual((await headerBottom(page)) - 1);
    expect(box.y + box.height).toBeLessThanOrEqual(height);
    expect(box.x + box.width).toBeLessThanOrEqual(width);
    await page.screenshot({ path: testInfo.outputPath(`tour-receipt-${width}x${height}.png`) });
  }
});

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

/** The store's name on the Start here row, as the board shows it. */
const startStore = (page: Page) =>
  page.locator('[data-kit-tour="why-not"]').evaluate(
    (el) => el.closest('tr')!.querySelector('.board-store-name')!.textContent!.trim(),
  );

const reducedMotion = (testInfo: { project: { use: { reducedMotion?: string | null } } }) =>
  testInfo.project.use.reducedMotion === 'reduce';

test('@press steps the route by its presses: Next shows each press, then makes it', async ({ page }, testInfo) => {
  test.skip(reducedMotion(testInfo), 'Under reduced motion no pointer is drawn: the @motion test holds that.');
  test.setTimeout(300_000);
  await freshTour(page);
  const store = await startStore(page);
  await expect(card(page).getByTestId('kit-tour-next')).toHaveText('Next presses Why not? on this order.');
  // Next draws the pointer first, and the window opens only after it.
  await forward(page).click();
  await expect(page.getByTestId('kit-tour-press-pointer')).toBeVisible();
  await expect(forward(page)).toBeDisabled();
  await page.screenshot({ path: testInfo.outputPath('press-step1-in-flight.png') });
  await expect(title(page)).toHaveText(`What ${store}'s order needs`, { timeout: 30_000 });
  await expect(page.locator('.evidence-window, [data-kit-tour="evidence"]').first()).toBeVisible();
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText(`Next pressed Why not? on ${store}'s order.`);
  await expect(page.getByTestId('kit-tour-press-pointer')).toHaveCount(0);
  // The second card's Next presses the window's See the shortage the same way.
  await expect(card(page).getByTestId('kit-tour-next')).toHaveText('Next presses See the shortage.', { timeout: 30_000 });
  await forward(page).click();
  await expect(page.getByTestId('kit-tour-press-pointer')).toBeVisible();
  await expect(title(page)).toHaveText('The shortage and its options', { timeout: 30_000 });
  await expect(page).toHaveURL(/#\/shortages\//);
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText('Next pressed See the shortage.');
  await page.screenshot({ path: testInfo.outputPath('press-step3-came.png') });
});

test("@press the person's press is the step", async ({ page }, testInfo) => {
  test.setTimeout(300_000);
  await freshTour(page);
  const store = await startStore(page);
  await page.locator('[data-kit-tour="why-not"]').click();
  await expect(title(page)).toHaveText(`What ${store}'s order needs`, { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText(`You pressed Why not? on ${store}'s order.`);
  await page.screenshot({ path: testInfo.outputPath('own-press-step2.png') });
  // The menu's way out leaves the page to the reader; the card's cross still says Exit tour (a phone's bar has none).
  if (testInfo.project.name !== 'phone')
    await expect(card(page).getByRole('button', { name: 'Exit tour' })).toBeVisible();
  await card(page).getByRole('button', { name: 'Tour menu' }).click();
  await page.getByRole('menuitem', { name: 'Explore on my own' }).click();
  await expect(card(page)).toHaveCount(0);
});

test('@press decided by hand while step 3 is open: step 4 says the decision is recorded and asks for nothing', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The desktop run holds it; the phone walks the same cards.');
  test.setTimeout(300_000);
  await freshTour(page);
  await stepTo(page, 'The shortage and its options');
  // Next waits while the shortage is read or analysed, and the card says so; it never moves on by itself.
  const dockCard = page
    .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
    .getByRole('radio', { name: /^A Ask the dock/ });
  await expect(dockCard).toBeEnabled({ timeout: 120_000 });
  await expect(title(page)).toHaveText('The shortage and its options');
  await dockCard.check();
  await page.getByTestId('decide-button').click();
  await expect(page.getByTestId('decision-area')).toContainText(/Decided \d\d:\d\d/, { timeout: 70_000 });
  await expect(forward(page)).toBeEnabled({ timeout: 30_000 });
  await forward(page).click();
  await expect(title(page)).toHaveText('Choose Ask the dock, then Decide', { timeout: 30_000 });
  await expect(card(page)).toContainText('Your decision is recorded.');
  await expect(card(page).getByTestId('kit-tour-turn')).toHaveCount(0);
  await expect(forward(page)).toHaveText('Next');
  await page.screenshot({ path: testInfo.outputPath('decided-by-hand-step4.png') });
});

test('@press starts on a workspace already decided and released: each card says what is done', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The desktop run holds it; the phone walks the same cards.');
  test.setTimeout(360_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await fromTheFirstStart(page);
  await page.evaluate(() => localStorage.clear());
  // Decided and released on the page, with the tour closed.
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.locator('[data-kit-tour="receipt-next"] a[href*="/shortages/"], a[href*="#/shortages/"]').first().click();
  const dockCard = page
    .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
    .getByRole('radio', { name: /^A Ask the dock/ });
  await expect(dockCard).toBeEnabled({ timeout: 120_000 });
  await dockCard.check();
  await page.getByTestId('decide-button').click();
  await expect(page.getByTestId('decision-area')).toContainText(/Decided \d\d:\d\d/, { timeout: 70_000 });
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await page.locator('[data-kit-tour="release-today"] button').first().click();
  await page.getByTestId('release-approve').click();
  await expect(page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]')).toBeVisible({
    timeout: 60_000,
  });
  // The tour, from its first step.
  await page.getByRole('button', { name: 'Take the tour' }).click();
  await expect(title(page)).toHaveText('The board', { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-offer')).toContainText('Reset this workspace');
  await stepTo(page, 'Choose Ask the dock, then Decide');
  await expect(card(page)).toContainText('Your decision is recorded.', { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-turn')).toHaveCount(0);
  await stepTo(page, 'Release these 94 orders');
  await expect(card(page)).toContainText('The lots are reserved.', { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-turn')).toHaveCount(0);
});

test('@motion under reduced motion Next draws no pointer: the card says what it presses, then presses it', async ({
  page,
}, testInfo) => {
  test.skip(!reducedMotion(testInfo), 'Only where the reader asks for less motion (the tour-reduced-motion project).');
  test.setTimeout(240_000);
  await freshTour(page);
  const store = await startStore(page);
  // What the page shows, in the order it shows it: any pointer, the card's caption, the order's window.
  await page.evaluate(() => {
    const seen: string[] = [];
    (window as unknown as { xSeen: string[] }).xSeen = seen;
    const note = (what: string) => {
      if (!seen.includes(what)) seen.push(what);
    };
    new MutationObserver(() => {
      if (document.querySelector('[data-testid="kit-tour-press-pointer"]')) note('pointer');
      const next = document.querySelector('[data-testid="kit-tour-next"]')?.textContent ?? '';
      if (next.startsWith('Pressing ')) note(`caption: ${next}`);
      if (document.querySelector('[data-kit-tour="evidence"]')) note('window');
    }).observe(document.body, { childList: true, subtree: true, characterData: true });
  });
  await forward(page).click();
  await expect(title(page)).toHaveText(`What ${store}'s order needs`, { timeout: 30_000 });
  await expect(card(page).getByTestId('kit-tour-came')).toHaveText(`Next pressed Why not? on ${store}'s order.`);
  const seen = await page.evaluate(() => (window as unknown as { xSeen: string[] }).xSeen);
  expect(seen, 'the caption, then the window; never a pointer').toEqual([
    `caption: Pressing Why not? on ${store}'s order.`,
    'window',
  ]);
  await page.screenshot({ path: testInfo.outputPath('motion-step2.png') });
});

test("the order's window closed by hand at the second card stays closed, and Next goes on to the third card", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'This case runs in the desktop project; the phone project holds it in tour-phone.spec.ts.');
  test.setTimeout(240_000);
  await freshTour(page);
  await forward(page).click();
  await expect(title(page)).toHaveText(/^What .+'s order needs$/, { timeout: 30_000 });
  const win = page.locator('.evidence-window');
  await expect(win).toBeVisible({ timeout: 60_000 });
  await page.waitForTimeout(1_500);
  await win.getByRole('button', { name: 'Close' }).first().click();
  await expect(win).toHaveCount(0, { timeout: 10_000 });
  // The window stays closed while the card stands on the board (the tour pressed Why not? once, as the step came).
  for (let i = 0; i < 8; i++) {
    await page.waitForTimeout(750);
    await expect(win, `the window is still closed ${(i + 1) * 750} ms after Close`).toHaveCount(0);
  }
  await expect(page).toHaveURL(/#\/$/);
  await expect(title(page)).toHaveText(/^What .+'s order needs$/);
  await page.screenshot({ path: testInfo.outputPath('tour-closed-step2.png') });
  await expect(forward(page)).toBeEnabled({ timeout: 60_000 });
  await forward(page).click();
  await expect(title(page)).toHaveText('The shortage and its options', { timeout: 60_000 });
  await expect(page).toHaveURL(/#\/shortages\//);
});
