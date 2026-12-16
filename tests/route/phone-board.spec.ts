import AxeBuilder from '@axe-core/playwright';
import { test, expect, type Page } from '@playwright/test';

// The board's tabs and the late deliveries list on a real instance, through the real gateway. On a phone the four tabs
// show short names with their counts from the board's answer, all four whole across the screen with no sideways scroll,
// while each tab keeps its whole name with the count; wider, each tab is named by the words and count it shows, and axe
// finds no tab whose name leaves out what it shows. Home and End choose the first and the last tab as the arrows choose
// the next. On a phone the list of late deliveries puts the share late against the promised date straight after the
// supplier, in view first. On a phone, in Chromium and in WebKit, the Released tab after a release, the "Why not?"
// window of an order that is short and the list of late deliveries draw each order, ingredient and supplier as a
// labelled block: nothing on the page or in any of their boxes scrolls sideways, and the line that says to scroll
// sideways is not shown. Nothing on the fixture is changed: "released" reads the fixture made after the release of the
// orders due now.

// The page's address on the install route under test (see first-screen.spec.ts).
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const WORDS = { due_now: 'Due now', next_7_days: 'Next 7 days', later: 'Later', released: 'Released' } as const;
const SHORT = { due_now: 'Now', next_7_days: '7 days', later: 'Later', released: 'Released' } as const;
const KEYS = Object.keys(WORDS) as (keyof typeof WORDS)[];
const count = (n: number) => new Intl.NumberFormat('en-GB').format(n);
/** A phone's project: Pixel 7 in Chromium, or the phone in WebKit. */
const isPhone = (name: string) => name === 'phone' || name === 'phone-webkit';

/** The board, with the tabs' counts from its first answer. */
async function openBoard(page: Page): Promise<Record<keyof typeof WORDS, number>> {
  const answer = page.waitForResponse(
    (r) => {
      const url = new URL(r.url());
      return r.request().method() === 'GET' && url.pathname.endsWith('/api/v1/board') && !url.searchParams.get('cursor');
    },
    { timeout: 90_000 },
  );
  await page.goto(pagePath);
  const body = await (await answer).json();
  await expect(page.getByTestId('board-tab-due_now')).toContainText(count(body.tabs.due_now), { timeout: 60_000 });
  return body.tabs;
}

test('tabs', async ({ page }, info) => {
  const tabs = await openBoard(page);
  const list = page.getByRole('tablist', { name: 'Board tabs' });
  const phone = isPhone(info.project.name);
  for (const key of KEYS) {
    const tab = list.getByRole('tab', { name: `${WORDS[key]} ${count(tabs[key])}`, exact: true });
    // Named by its whole words and its count; on a phone it shows the short name with the same count.
    await expect(tab).toHaveText(`${phone ? SHORT[key] : WORDS[key]} ${count(tabs[key])}`);
    await expect(tab).toHaveAttribute('data-testid', `board-tab-${key}`);
  }
  // No tab is cut by the screen's edge, and the row does not scroll sideways.
  const fit = await list.evaluate((el) => {
    const box = el.getBoundingClientRect();
    return {
      scrolls: el.scrollWidth > el.clientWidth + 1,
      cut: [...el.querySelectorAll('[role="tab"]')]
        .filter((t) => {
          const b = t.getBoundingClientRect();
          return b.left < box.left - 0.5 || b.right > box.right + 0.5 || b.right > window.innerWidth;
        })
        .map((t) => t.textContent),
    };
  });
  expect(fit).toEqual({ scrolls: false, cut: [] });
  // axe finds no tab whose name leaves out the words and count it shows.
  const axe = await new AxeBuilder({ page }).include('[role="tablist"]').withRules(['label-content-name-mismatch']).analyze();
  expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([]);
  // On a phone, where the name is given beside the short words shown, axe checks that it holds them; wider, the name
  // is the words shown, so the rule has nothing to check.
  expect((phone ? axe.passes : axe.inapplicable).map((r) => r.id)).toContain('label-content-name-mismatch');
  if (phone) return;

  // Home and End choose the first and the last tab, and the table shows it, as the arrows do.
  const selected = () => list.locator('[aria-selected="true"]');
  await page.getByTestId('board-tab-due_now').click();
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('ArrowRight');
  await expect(selected()).toHaveAttribute('data-testid', 'board-tab-later');
  await page.keyboard.press('End');
  await expect(page.getByTestId('board-tab-released')).toBeFocused();
  await expect(selected()).toHaveAttribute('data-testid', 'board-tab-released');
  await page.keyboard.press('Home');
  await expect(page.getByTestId('board-tab-due_now')).toBeFocused();
  await expect(selected()).toHaveAttribute('data-testid', 'board-tab-due_now');
  await expect(page.getByRole('tabpanel')).toHaveAttribute(
    'aria-labelledby',
    (await page.getByTestId('board-tab-due_now').getAttribute('id'))!,
  );
});

test('suppliers', async ({ page }, info) => {
  test.skip(!isPhone(info.project.name), 'The order of the columns at desktop width is checked by board.spec.ts.');
  await page.goto(`${pagePath}#/suppliers`);
  const table = page.getByRole('dialog', { name: 'Late deliveries by supplier' }).getByRole('table', { name: 'Late deliveries by supplier' });
  await expect(table).toBeVisible({ timeout: 90_000 });
  await expect(table.getByRole('columnheader')).toHaveText([
    'Rank',
    'Supplier',
    'Late against the promised date',
    'Delivered',
    'Late against the date we asked for',
    'Overdue, not yet delivered',
  ]);
  // Every row's late share is the third cell, and the first row's is whole inside the table's box and the screen.
  for (const row of await table.locator('tbody tr').all())
    await expect(row.locator('td').nth(2)).toHaveText(/^[\d,]+ \(\d+(\.\d)?%\)/);
  const seen = await table.evaluate((t) => {
    const pct = t.querySelector('tbody tr .sl-late-pct')!.getBoundingClientRect();
    const box = (t.closest('.app-scroll') ?? t.parentElement!).getBoundingClientRect();
    return pct.right <= Math.min(box.right, window.innerWidth) + 0.5 && pct.left >= box.left - 0.5;
  });
  expect(seen, "the first row's late share is in view first").toBe(true);
});

/**
 * What scrolls sideways in an element and everything inside it: each box whose content is wider than it and that may
 * scroll (its overflow auto or scroll), with both widths, and the page itself when it is wider than the screen. Empty
 * when nothing does.
 */
async function sideways(page: Page, selector: string): Promise<string[]> {
  return page.locator(selector).first().evaluate((root) => {
    const found: string[] = [];
    const doc = document.documentElement;
    if (doc.scrollWidth > window.innerWidth + 1) found.push(`the page: ${doc.scrollWidth} in ${window.innerWidth}`);
    for (const el of [root, ...root.querySelectorAll('*')]) {
      if (el.scrollWidth <= el.clientWidth + 1 || !/auto|scroll/.test(getComputedStyle(el).overflowX)) continue;
      const id = el.getAttribute('data-testid') ?? (typeof el.className === 'string' ? el.className : el.tagName);
      found.push(`${id}: ${el.scrollWidth} in ${el.clientWidth}`);
    }
    return found;
  });
}

/** Whether the line that says to scroll sideways shows anywhere in the element. */
async function scrollCueShown(page: Page, selector: string): Promise<boolean> {
  return page.locator(selector).first().locator('[data-testid="scroll-cue"]').isVisible();
}

test('released', async ({ page }, info) => {
  test.skip(!isPhone(info.project.name), "The Released tab's table at desktop width is checked by board.spec.ts.");
  const tabs = await openBoard(page);
  expect(tabs.released, 'the fixture holds a release').toBeGreaterThan(0);
  await page.getByTestId('board-tab-released').click();
  const panel = page.getByRole('tabpanel');
  const cards = panel.locator('tbody tr[data-order-id]');
  await expect(cards.first()).toBeVisible({ timeout: 30_000 });
  await expect(page.getByTestId('released-banner')).toBeVisible();
  // Every released order is a card whose cells stand inside the screen: none is drawn past its right edge.
  const past = await cards.evaluateAll((rows) =>
    rows.flatMap((r) =>
      [...r.querySelectorAll('td')]
        .filter((td) => {
          const b = td.getBoundingClientRect();
          return b.width > 0 && b.right > window.innerWidth + 0.5;
        })
        .map((td) => `${r.getAttribute('data-order-id')}: ${td.className}`),
    ),
  );
  expect(past, 'cells drawn past the screen').toEqual([]);
  expect(await sideways(page, '[role="tabpanel"]'), 'boxes that scroll sideways on the Released tab').toEqual([]);
  expect(await sideways(page, '[data-testid="released-banner"]'), "boxes that scroll sideways in the release's banner").toEqual([]);
  expect(await scrollCueShown(page, '[role="tabpanel"]'), 'the line that says to scroll sideways').toBe(false);
});

test('why not', async ({ page }, info) => {
  test.skip(!isPhone(info.project.name), 'The window at desktop width is checked by layout.spec.ts.');
  await openBoard(page);
  // The first order the board offers "Why not?" for: an order that is short.
  const why = page.locator('[data-testid^="why-not-"]').first();
  await why.scrollIntoViewIfNeeded();
  await why.click();
  const content = page.locator('.evidence-window-content');
  await expect(content.locator('.ev-parts .ev-part-result').first()).toBeVisible({ timeout: 30_000 });
  // Each ingredient's result stands inside the window on a line of its own, above or below its figures, never beside them.
  const placed = await content.evaluate((el) => {
    const box = el.getBoundingClientRect();
    return [...el.querySelectorAll('.ev-parts .ev-part')].map((part) => {
      const result = part.querySelector('.ev-part-result')!.getBoundingClientRect();
      const usable = part.querySelector('.ev-part-usable')!.getBoundingClientRect();
      const inside = result.left >= box.left - 0.5 && result.right <= box.right + 0.5;
      return inside && (result.bottom <= usable.top + 0.5 || result.top >= usable.bottom - 0.5);
    });
  });
  expect(placed.length, 'ingredients in the window').toBeGreaterThan(0);
  expect(placed.every(Boolean), "every ingredient's result inside the window").toBe(true);
  expect(await sideways(page, '.evidence-window-content'), 'boxes that scroll sideways in Why not?').toEqual([]);
  expect(await scrollCueShown(page, '.evidence-window-content'), 'the line that says to scroll sideways').toBe(false);
});

test('suppliers fit', async ({ page }, info) => {
  test.skip(!isPhone(info.project.name), 'The list at desktop width is checked by board.spec.ts.');
  await page.goto(`${pagePath}#/suppliers`);
  const dialog = page.getByRole('dialog', { name: 'Late deliveries by supplier' });
  const table = dialog.getByRole('table', { name: 'Late deliveries by supplier' });
  await expect(table).toBeVisible({ timeout: 90_000 });
  expect(await sideways(page, '[role="dialog"]'), 'boxes that scroll sideways in the list').toEqual([]);
  expect(await scrollCueShown(page, '[role="dialog"]'), 'the line that says to scroll sideways').toBe(false);
  // Each supplier is a block: its late share against the promised date a line of its own, named by its column.
  const lines = await table.locator('tbody tr').evaluateAll((rows) =>
    rows.map((r) => {
      const cell = r.querySelector('td[data-label="Late against the promised date"]');
      if (!cell) return 'no labelled cell';
      // A line of its own, not a column of a table, and whole on the screen.
      const display = getComputedStyle(cell).display;
      const b = cell.getBoundingClientRect();
      return display !== 'table-cell' && b.right <= window.innerWidth + 0.5 ? 'ok' : `${display} to ${Math.round(b.right)}`;
    }),
  );
  expect(lines.length, 'suppliers listed').toBeGreaterThan(1);
  expect(lines.filter((l) => l !== 'ok'), 'rows whose late share is not a labelled line in view').toEqual([]);
});
