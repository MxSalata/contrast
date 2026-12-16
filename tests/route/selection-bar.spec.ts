import AxeBuilder from '@axe-core/playwright';
import { test, expect, type Locator, type Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// The bar of the ticked orders on a real instance, through the real gateway, in Chromium, Firefox and WebKit, at a
// desktop's size and a phone's. Nothing ticked, the Orders card ends as before with no bar. With orders ticked far down
// the board (after "Show them"), by the keyboard, the bar is in view with their count and baskets and the focus stays on
// the tick box; it stays in view as the board scrolls; the last row, and the page's foot, scroll clear of it. On a
// desktop it sticks to the foot of the window inside the Orders card; on a phone it is pinned to the screen's foot, its
// buttons a finger high, beneath the release review, the "Why not?" sheet and the tour's card. Its button has the words
// of the Release region's button for the ticked orders and opens the same review; Tab reaches it after the table, where
// it draws the page's one focus ring; Escape takes no tick away; "Clear" unticks every order and the bar leaves. The
// automated accessibility check, colour contrast included, passes on the bar in both schemes, and it does not slide in
// for a reader who asks for less motion. It only reads: a review is opened and discarded, nothing is released.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const count = (n: number) => new Intl.NumberFormat('en-US').format(n);
const isPhone = (name: string) => /phone/.test(name);

/** The demonstration order's queue position, read from the reference calculation's outputs. */
function demonstrationPosition(): number {
  const file = join(referenceDir, 'extras.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8')).demonstrationOrder.position;
}

const orders = (page: Page) => page.getByRole('region', { name: 'Orders' });
const bar = (page: Page) => page.getByTestId('selection-bar');

/** The board answered and drawn, its run of ready orders shown; the positions of the last three ready rows drawn. */
async function showReady(page: Page): Promise<number[]> {
  await page.goto(pagePath);
  await expect(page.getByTestId(`order-row-${demonstrationPosition()}`)).toBeAttached({ timeout: 120_000 });
  await expect(bar(page)).toHaveCount(0);
  await expect(page.getByTestId('selection-slot')).toBeEmpty();
  await orders(page).locator('.board-fold button').first().click();
  await expect(page.getByTestId('select-order-1')).toBeAttached({ timeout: 30_000 });
  // Read box by box: Firefox under the test runner closed the page on one read of every box at once.
  const positions: number[] = [];
  for (const box of await orders(page).locator('[data-testid^="select-order-"]').all())
    positions.push(Number((await box.getAttribute('data-testid'))!.replace('select-order-', '')));
  expect(positions.length, 'ready orders to tick').toBeGreaterThanOrEqual(3);
  return positions.slice(-3);
}

/** Ticks a row by the keyboard: the focus is put on its box and Space pressed; the focus stays on the box. */
async function tickByKeys(page: Page, position: number) {
  const box = page.getByTestId(`select-order-${position}`);
  await box.focus();
  await page.keyboard.press('Space');
  await expect(box).toBeChecked();
  await expect(box, 'ticking leaves the focus where it was').toBeFocused();
}

const basketsOf = (page: Page, position: number) =>
  page
    .getByTestId(`order-row-${position}`)
    .locator('.board-col-baskets')
    .innerText()
    .then((t) => Number(t.replace(/\D/g, '')));

/**
 * Whether the bar and another element overlap, and whether that element is the one drawn at the middle of the overlap.
 * With no bar shown nothing is covered.
 */
const topInOverlap = (over: Locator) =>
  over.evaluate((el) => {
    const shown = document.querySelector('[data-testid="selection-bar"]');
    if (!shown) return { overlap: false, onTop: true };
    const a = shown.getBoundingClientRect();
    const b = el.getBoundingClientRect();
    const left = Math.max(a.left, b.left);
    const right = Math.min(a.right, b.right);
    const top = Math.max(a.top, b.top);
    const bottom = Math.min(a.bottom, b.bottom);
    if (right - left < 2 || bottom - top < 2) return { overlap: false, onTop: true };
    const hit = document.elementFromPoint((left + right) / 2, (top + bottom) / 2);
    return { overlap: true, onTop: !!hit && el.contains(hit) };
  });

/** Whether whatever is drawn at the middle of the bar is something other than the bar: a dialog's veil, for one. */
const barCovered = (page: Page) =>
  bar(page).evaluate((el) => {
    const r = el.getBoundingClientRect();
    const hit = document.elementFromPoint((r.left + r.right) / 2, (r.top + r.bottom) / 2);
    return !!hit && !el.contains(hit);
  });

test('stays in view once orders are ticked, opens the same review, and Clear unticks them all', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  const phone = isPhone(testInfo.project.name);
  if (phone) await page.setViewportSize({ width: 390, height: 844 });
  const ticked = await showReady(page);
  for (const p of ticked) await tickByKeys(page, p);
  let baskets = 0;
  for (const p of ticked) baskets += await basketsOf(page, p);

  // In view at once, with the count and the baskets, and the same words as the Release region's button.
  await expect(bar(page)).toBeInViewport({ ratio: 1 });
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(`3 selected · ${count(baskets)} baskets`);
  const theirs = page.getByRole('region', { name: 'Release' }).getByTestId('preview-selected');
  await expect(theirs).toHaveText('Review only the ticked orders (3)');
  await expect(bar(page).getByTestId('selection-bar-review')).toHaveText('Review only the ticked orders (3)');
  // A screen reader is told the count, politely.
  const said = page.getByTestId('ticked-said');
  await expect(said).toHaveAttribute('aria-live', 'polite');
  await expect(said).toHaveText(`3 orders selected, ${count(baskets)} baskets.`, { timeout: 5_000 });

  // Where it stands: inside the Orders card on a desktop, stuck to the window's foot; pinned to the screen's foot on a phone.
  const place = await bar(page).evaluate((el) => {
    const r = el.getBoundingClientRect();
    const card = el.closest('section')!.getBoundingClientRect();
    return {
      slot: getComputedStyle(el.parentElement!).position,
      position: getComputedStyle(el).position,
      left: r.left,
      right: r.right,
      bottom: r.bottom,
      cardLeft: card.left,
      cardRight: card.right,
      width: window.innerWidth,
      height: window.innerHeight,
      coarse: window.matchMedia('(pointer: coarse)').matches,
      buttons: [...el.querySelectorAll('button')].map((b) => b.getBoundingClientRect().height),
    };
  });
  if (phone) {
    expect(place.position).toBe('fixed');
    expect(Math.abs(place.bottom - place.height), 'at the foot of the screen').toBeLessThanOrEqual(1);
    expect(place.left).toBeLessThanOrEqual(0.5);
    expect(Math.abs(place.right - place.width)).toBeLessThanOrEqual(0.5);
  } else {
    expect(place.slot).toBe('sticky');
    expect(place.left, 'inside the Orders card').toBeGreaterThanOrEqual(place.cardLeft);
    expect(place.right, 'inside the Orders card').toBeLessThanOrEqual(place.cardRight);
    expect(place.width - (place.right - place.left), 'not the width of the window').toBeGreaterThan(200);
  }
  if (testInfo.project.name === 'phone') expect(place.coarse, 'a phone in Chromium has a coarse pointer').toBe(true);
  if (place.coarse) for (const h of place.buttons) expect(h, 'a finger high').toBeGreaterThanOrEqual(44);

  // Still in view with the board's head at the top of the window.
  await page.getByTestId('board-heading').scrollIntoViewIfNeeded();
  await page.getByTestId('board-heading').evaluate((el) => el.scrollIntoView({ block: 'start' }));
  await expect(bar(page)).toBeInViewport({ ratio: 1 });

  // The last row scrolls clear of it: brought to the window's foot, then the bar's height and a little more further.
  const clearOfBar = () =>
    bar(page).evaluate((el) => {
      const b = el.getBoundingClientRect();
      const rows = [...document.querySelectorAll('table[aria-label="Orders"] tbody tr[data-order-id]')];
      const last = rows.at(-1)!.getBoundingClientRect();
      const foot = document.querySelector('.app-footer');
      const footBox = foot ? foot.getBoundingClientRect() : null;
      const apart = (r: DOMRect) => r.bottom <= b.top + 0.5 || r.top >= b.bottom - 0.5;
      return {
        lastInView: last.top >= 0 && last.bottom <= window.innerHeight,
        lastClear: apart(last),
        footClear: !footBox || footBox.height === 0 || apart(footBox),
      };
    });
  const height = await bar(page).evaluate((el) => el.getBoundingClientRect().height);
  await page.evaluate((by) => {
    const rows = [...document.querySelectorAll('table[aria-label="Orders"] tbody tr[data-order-id]')];
    rows.at(-1)!.scrollIntoView({ block: 'end' });
    window.scrollBy(0, by);
  }, height + 24);
  await page.waitForTimeout(300);
  const row = await clearOfBar();
  expect(row.lastInView, 'the last row is in view').toBe(true);
  expect(row.lastClear, 'the last row is clear of the bar').toBe(true);
  // At the page's end, its foot is clear of the bar too.
  await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
  await page.waitForTimeout(300);
  expect((await clearOfBar()).footClear, "the page's foot is clear of the bar").toBe(true);

  // Its button opens the review of the ticked orders; the Release region's button opens the same one.
  await bar(page).getByTestId('selection-bar-review').click();
  const review = page.getByTestId('release-preview');
  await expect(review.getByTestId('release-approve')).toHaveText('Release these 3 orders', { timeout: 30_000 });
  const ours = await review.getByTestId('release-review-orders').innerText();
  expect(await barCovered(page), 'the review is drawn over the bar').toBe(true);
  await review.getByTestId('release-discard').click();
  await expect(review).toBeHidden();
  await theirs.click();
  await expect(review.getByTestId('release-approve')).toHaveText('Release these 3 orders', { timeout: 30_000 });
  expect(await review.getByTestId('release-review-orders').innerText(), 'the same orders in the review').toBe(ours);
  await review.getByTestId('release-discard').click();
  await expect(review).toBeHidden();
  await expect(bar(page)).toBeVisible();

  // Tab from the table's last control reaches the bar, through nothing before the table; its controls draw the ring.
  await orders(page).getByRole('table', { name: 'Orders' }).evaluate((table) => {
    const all = [...table.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), input:not([disabled])')];
    all.at(-1)!.focus();
  });
  const clearButton = bar(page).getByTestId('selection-bar-clear');
  for (let i = 0; i < 8 && !(await clearButton.evaluate((el) => el === document.activeElement)); i += 1) {
    await page.keyboard.press('Tab');
    const after = await page.evaluate(() => {
      const table = document.querySelector('table[aria-label="Orders"]')!;
      return !!document.activeElement && !!(table.compareDocumentPosition(document.activeElement) & Node.DOCUMENT_POSITION_FOLLOWING);
    });
    expect(after, 'Tab moves on past the table').toBe(true);
  }
  await expect(clearButton).toBeFocused();
  const ring = await clearButton.evaluate((el) => {
    const probe = document.createElement('span');
    probe.style.color = 'var(--kit-focus-ring)';
    document.body.append(probe);
    const colour = getComputedStyle(probe).color;
    probe.remove();
    const css = getComputedStyle(el);
    return {
      style: css.outlineStyle,
      width: css.outlineWidth,
      colour: css.outlineColor,
      ring: colour,
      themeWidth: getComputedStyle(document.documentElement).getPropertyValue('--kit-focus-ring-width').trim(),
    };
  });
  expect(ring.style).toBe('solid');
  expect(ring.width).toBe(ring.themeWidth);
  expect(ring.colour).toBe(ring.ring);

  // Escape takes no tick away.
  await page.keyboard.press('Escape');
  await expect(bar(page)).toBeVisible();
  for (const p of ticked) await expect(page.getByTestId(`select-order-${p}`)).toBeChecked();

  // The automated accessibility check, colour contrast included, finds nothing on the bar.
  const axe = await new AxeBuilder({ page }).include('[data-testid="selection-bar"]').withTags(['wcag2a', 'wcag2aa', 'wcag21aa']).analyze();
  expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`)).toEqual([]);

  // Clear: every box unticked, the bar gone with the Release region's button.
  await clearButton.click();
  await expect(bar(page)).toHaveCount(0);
  for (const p of ticked) await expect(page.getByTestId(`select-order-${p}`)).not.toBeChecked();
  await expect(theirs).toHaveCount(0);
  await expect(page.getByTestId('selection-slot')).toBeEmpty();
  await expect(said).toHaveText('No orders selected.', { timeout: 5_000 });
});

test('passes the accessibility check in the dark scheme, and does not slide in for a reader who asks for less motion', async ({ page }, testInfo) => {
  test.setTimeout(180_000);
  if (isPhone(testInfo.project.name)) await page.setViewportSize({ width: 390, height: 844 });
  await page.emulateMedia({ colorScheme: 'dark', reducedMotion: 'reduce' });
  const ticked = await showReady(page);
  await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'dark');
  await tickByKeys(page, ticked[2]);
  await expect(bar(page)).toBeInViewport({ ratio: 1 });
  expect(await bar(page).evaluate((el) => getComputedStyle(el).animationName), 'no slide').toBe('none');
  const axe = await new AxeBuilder({ page }).include('[data-testid="selection-bar"]').withTags(['wcag2a', 'wcag2aa', 'wcag21aa']).analyze();
  expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`)).toEqual([]);
  // With motion allowed, it comes up as it appears.
  await page.emulateMedia({ colorScheme: 'light', reducedMotion: 'no-preference' });
  await bar(page).getByTestId('selection-bar-clear').click();
  await expect(bar(page)).toHaveCount(0);
  await tickByKeys(page, ticked[1]);
  expect(await bar(page).evaluate((el) => getComputedStyle(el).animationName)).toBe('selection-bar-in');
});

test("on a phone sits beneath the tour's card and the \"Why not?\" sheet", async ({ page }, testInfo) => {
  test.skip(!isPhone(testInfo.project.name), 'The bar is pinned to the foot of the screen on a phone only.');
  test.setTimeout(180_000);
  await page.setViewportSize({ width: 390, height: 844 });
  const ticked = await showReady(page);
  await tickByKeys(page, ticked[2]);
  await expect(bar(page)).toBeVisible();

  // The "Why not?" sheet of the demonstration order reaches the screen's foot, over the bar.
  const row = orders(page).getByTestId(`order-row-${demonstrationPosition()}`);
  await row.getByRole('button', { name: 'Why not?' }).click();
  const sheet = page.locator('.evidence-window.evidence-sheet');
  await expect(sheet).toBeVisible({ timeout: 30_000 });
  const underSheet = await topInOverlap(sheet);
  expect(underSheet.overlap, 'the sheet and the bar meet at the foot').toBe(true);
  expect(underSheet.onTop, 'the sheet is drawn over the bar').toBe(true);
  await page.keyboard.press('Escape');
  await expect(sheet).toBeHidden();
  await expect(page.getByTestId(`select-order-${ticked[2]}`)).toBeChecked();

  // The tour's card, a bar at the foot of a phone's screen, is drawn over it.
  await page.getByRole('button', { name: 'Take the tour' }).click();
  const card = page.getByRole('region', { name: 'Tour', exact: true });
  await expect(card).toBeVisible({ timeout: 30_000 });
  const underCard = await topInOverlap(card);
  expect(underCard.onTop, "the tour's card is drawn over the bar").toBe(true);
});
