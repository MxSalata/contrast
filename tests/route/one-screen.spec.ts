import { expect, test, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The shortage view's whole choice on one screen, on a real start, opened from the board's "See the shortage" as a
// reader opens it. At 1280 by 800 (in Chromium, Firefox and WebKit) the title, the advice, both rows of tiles, the three
// option cards and the Decide button each lie between the header's bottom and the window's foot, with the page not
// scrolled; the block after the product's steps is the packs control; the rest stands under exactly four closed
// headings, in their order; the effect's old box is gone; and the whole view is under 1,600 px tall. The line at the
// view's top leads back to the board and jumps to how many packs and to every undelivered shipment, each landing in view
// with the focus on its first control; on a phone it is one row. Every word it checks is read from the page or the
// answer, never written here as a figure, so it holds under either reading of the shelf life's last day.
// It only opens the view, its headings and its jumps: nothing is decided, recorded or reserved.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});
/** The product's analysis of the issue may take a minute or two on a first start. */
const analysisWait = 130_000;

const FOLDS = [
  'Stock on hand and incoming deliveries',
  /^Every undelivered shipment of candy canes \(\d+\)$/,
  'The shortage in figures',
  'How the options were ranked',
];

async function openFromBoard(page: Page) {
  await page.goto(pagePath);
  await page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' })
    .click();
  await expect(page.getByRole('heading', { level: 2, name: 'Evidence · issue' })).toBeVisible({ timeout: 30_000 });
  // The choice is whole once the rules have ranked the options and the board's count stands in the first tile.
  await expect(page.getByTestId('proposal-source')).toBeVisible({ timeout: analysisWait });
  await expect(page.getByTestId('decide-button')).toBeVisible();
  await expect(page.getByTestId('result-due-now-wait')).toHaveCount(0, { timeout: 30_000 });
  await expect(page.getByTestId('lead-due-now-wait')).toHaveCount(0, { timeout: 30_000 });
}

test('keeps the whole choice on the first screen at 1280 by 800', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen of the view is measured at a laptop size.');
  test.setTimeout(240_000);
  await page.setViewportSize({ width: 1280, height: 800 });
  await openFromBoard(page);
  const layout = await page.evaluate(() => {
    const box = (el: Element | null) => {
      if (!el) return null;
      const r = el.getBoundingClientRect();
      return { top: r.top, bottom: r.bottom };
    };
    const one = (selector: string) => box(document.querySelector(selector));
    const tiles = [...document.querySelectorAll('[data-testid="shortage-result"] .sh-result-tile')].map(box);
    const cards = [...document.querySelectorAll('[data-testid="option-cards"] > .sh-option-item')].map(box);
    const steps = document.querySelector('[data-testid="product-steps"]');
    const folds = [...document.querySelectorAll('details.sh-fold')].map((d) => ({
      summary: d.querySelector('summary')?.textContent?.trim() ?? '',
      open: (d as HTMLDetailsElement).open,
    }));
    return {
      header: document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0,
      height: window.innerHeight,
      scrollY: window.scrollY,
      parts: {
        title: one('[data-testid="shortage-title"]'),
        advice: one('[data-testid="shortage-action"]'),
        cards: cards.length === 3 ? { top: cards[0]!.top, bottom: Math.max(...cards.map((c) => c!.bottom)) } : null,
        decide: one('[data-testid="decide-button"]'),
      },
      tiles,
      cardCount: cards.length,
      afterSteps: steps?.nextElementSibling?.getAttribute('data-testid') ?? null,
      folds,
      viewHeight: document.querySelector('.sh-panel')?.getBoundingClientRect().height ?? 0,
    };
  });
  expect(layout.scrollY, 'the view opens at its top').toBe(0);
  expect(layout.cardCount, 'three option cards').toBe(3);
  expect(layout.tiles.length, 'both shipments show their two tiles').toBe(4);
  const parts: [string, { top: number; bottom: number } | null][] = [
    ...Object.entries(layout.parts),
    ...layout.tiles.map((t, i): [string, { top: number; bottom: number } | null] => [`tile ${i + 1}`, t]),
  ];
  for (const [name, at] of parts) {
    expect(at, `${name} is on the page`).not.toBeNull();
    expect(at!.top, `${name} starts under the header`).toBeGreaterThanOrEqual(layout.header - 1);
    expect(at!.bottom, `${name} ends above the fold`).toBeLessThanOrEqual(layout.height);
  }
  expect(layout.afterSteps, "the packs control comes next after the product's steps").toBe('packs');
  expect(layout.folds.map((f) => f.summary)).toHaveLength(4);
  layout.folds.forEach((f, i) => {
    const want = FOLDS[i]!;
    if (typeof want === 'string') expect(f.summary).toBe(want);
    else expect(f.summary).toMatch(want);
    expect(f.open, `"${f.summary}" is closed when the view opens`).toBe(false);
  });
  await expect(page.locator('body')).not.toContainText('If the candy canes are received');
  expect(layout.viewHeight, 'the whole view at 1280 wide').toBeLessThan(1600);
});

test('leads from the line at its top to the packs control and to every undelivered shipment', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The jumps are pressed at a laptop size; the phone has its own test.');
  test.setTimeout(240_000);
  await page.setViewportSize({ width: 1280, height: 800 });
  await openFromBoard(page);
  const jumps = page.getByTestId('shortage-jumps');
  await expect(jumps.getByRole('link')).toHaveText(['Back to the board', 'How many packs', /^Shipments \(\d+\)$/]);

  // The control answers on its own read; once its stops are drawn, the jump lands on the first of them.
  const stop = page.locator('[data-testid="packs"] .sh-packs-stops button').first();
  await expect(stop).toBeAttached({ timeout: 90_000 });
  await jumps.getByRole('link', { name: 'How many packs' }).click();
  await expect(stop).toBeFocused();
  await expect(stop).toBeInViewport();
  await expect(page.getByTestId('packs-heading')).toBeInViewport();

  await jumps.getByRole('link', { name: /^Shipments \(\d+\)$/ }).click();
  const shipments = page.getByTestId('fold-shipments');
  await expect(shipments).toHaveAttribute('open', '');
  const focused = page.locator('[data-testid^="record-receipt-"]:focus');
  await expect(focused).toHaveCount(1);
  await expect(focused).toBeInViewport();
  // The count in the jump is the table's own count of rows.
  const named = await jumps.getByRole('link', { name: /^Shipments/ }).innerText();
  await expect(shipments.locator('tbody tr')).toHaveCount(Number(named.match(/\d+/)![0]));

  // The way back stands again at the view's end.
  await expect(page.getByTestId('back-to-board-end')).toHaveText('Back to the board');
});

test('keeps the line at its top to one row on a phone', async ({ page }) => {
  test.setTimeout(240_000);
  await page.setViewportSize({ width: 390, height: 844 });
  await openFromBoard(page);
  const line = await page.getByTestId('shortage-jumps').evaluate((el) => {
    const links = [...el.querySelectorAll('a')].map((a) => a.getBoundingClientRect().top);
    return { tops: links, width: document.documentElement.scrollWidth };
  });
  expect(line.tops).toHaveLength(3);
  expect(Math.max(...line.tops) - Math.min(...line.tops), 'the three links on one row').toBeLessThanOrEqual(2);
  expect(line.width, 'the page never scrolls sideways').toBeLessThanOrEqual(390);
});
