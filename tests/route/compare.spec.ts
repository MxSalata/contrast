import AxeBuilder from '@axe-core/playwright';
import { randomUUID } from 'node:crypto';
import { expect, test, type APIRequestContext, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The deliveries compared in one table, at the top of the shortage view, on a real start: in Chromium, Firefox and
// WebKit at 1280 by 800 and 1366 by 768, and on a phone at 390 by 844 and 360 by 740, light and dark, as the start
// came and after a reset. The table stays shorter than the two rows of boxes it stands in for; each column's figures
// line up on their right edge; no figure breaks; the count of ready orders made short is the heaviest figure, in the
// short state's colour, with "Show me one" under it in its own cell; on a phone at 390 the table needs no sideways
// scroll. "Show me one" is reached by Tab and opened by Enter, the focus staying on it. Every figure is read from the
// page; none is written here, so the test holds under either reading of the 21st day. The table and the order it opens
// carry no violation the accessibility engine finds, light and dark.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

async function reset(request: APIRequestContext) {
  const now = await request.get('api/v1/workspace');
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const answer = await request.post('api/v1/workspace/reset', {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(answer.status(), 'the reset answers 200').toBe(200);
}

async function openShortage(page: Page) {
  await page.goto(pagePath);
  await page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' })
    .click();
  await expect(page.getByTestId('compare-table')).toBeVisible({ timeout: 120_000 });
  // The table is whole once the board's count stands in the cells of the orders due now.
  await expect(page.getByTestId('result-due-now')).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('lead-due-now-wait')).toHaveCount(0, { timeout: 60_000 });
  await expect(page.getByTestId('decide-button')).toBeVisible({ timeout: 120_000 });
}

type Measure = {
  scheme: string | null;
  height: number;
  rows: number;
  /** Per numeric column, the spread of its figures' right edges. */
  spread: number[];
  /** Figures taller than one line. */
  broken: string[];
  lost: { weight: number; size: number; netSize: number; state: string | null; color: string; netColor: string };
  button: { inCell: boolean; below: boolean } | null;
  wrap: { scrollWidth: number; clientWidth: number; tabIndex: string | null };
  bottoms: { table: number; cards: number; decide: number; advice: number; height: number };
};

const measure = (page: Page) =>
  page.evaluate((): Measure => {
    const table = document.querySelector('[data-testid="compare-table"]') as HTMLTableElement;
    const wrap = table.parentElement as HTMLElement;
    const rows = [...table.querySelectorAll('tbody tr')] as HTMLTableRowElement[];
    const spread = [1, 2, 3, 4].map((col) => {
      const rights = rows
        .map((r) => r.cells[col]?.querySelector('.cmp-fig')?.getBoundingClientRect().right)
        .filter((x): x is number => x !== undefined);
      return rights.length ? Math.max(...rights) - Math.min(...rights) : 0;
    });
    const broken = [...table.querySelectorAll<HTMLElement>('.cmp-fig')]
      .filter((f) => f.getBoundingClientRect().height > parseFloat(getComputedStyle(f).lineHeight) * 1.3)
      .map((f) => f.textContent ?? '');
    const late = table.querySelector('[data-testid="result-shown"]') as HTMLTableRowElement;
    const fig = late.querySelector('[data-testid="result-lost"] .cmp-fig') as HTMLElement;
    const net = late.querySelector('[data-testid="result-net"] .cmp-fig') as HTMLElement;
    const cell = late.querySelector('[data-testid="result-lost"]') as HTMLElement;
    const button = cell.querySelector('button');
    const c = cell.getBoundingClientRect();
    const f = fig.getBoundingClientRect();
    const b = button?.getBoundingClientRect();
    const bottom = (s: string) => document.querySelector(s)?.getBoundingClientRect().bottom ?? Infinity;
    const cards = [...document.querySelectorAll('[data-testid="option-cards"] > .sh-option-item')];
    return {
      scheme: document.documentElement.getAttribute('data-mantine-color-scheme'),
      height: wrap.getBoundingClientRect().height,
      rows: rows.length,
      spread,
      broken,
      lost: {
        weight: Number(getComputedStyle(fig).fontWeight),
        size: parseFloat(getComputedStyle(fig).fontSize),
        netSize: parseFloat(getComputedStyle(net).fontSize),
        state: fig.getAttribute('data-state'),
        color: getComputedStyle(fig).color,
        netColor: getComputedStyle(net).color,
      },
      button: b
        ? {
            inCell: b.left >= c.left - 0.5 && b.right <= c.right + 0.5 && b.top >= c.top - 0.5 && b.bottom <= c.bottom + 0.5,
            below: b.top >= f.bottom - 0.5,
          }
        : null,
      wrap: { scrollWidth: wrap.scrollWidth, clientWidth: wrap.clientWidth, tabIndex: wrap.getAttribute('tabindex') },
      bottoms: {
        table: wrap.getBoundingClientRect().bottom,
        cards: cards.length ? Math.max(...cards.map((x) => x.getBoundingClientRect().bottom)) : Infinity,
        decide: bottom('[data-testid="decide-button"]'),
        advice: bottom('[data-testid="shortage-action"]'),
        height: window.innerHeight,
      },
    };
  });

test('compares the deliveries in one table that keeps its figures whole and its cost the heaviest figure', async ({ page, request }, testInfo) => {
  test.setTimeout(600_000);
  const phone = testInfo.project.name === 'phone';
  const sizes: [number, number][] = phone
    ? [
        [390, 844],
        [360, 740],
      ]
    : [
        [1280, 800],
        [1366, 768],
      ];
  for (const when of ['as the start came', 'after a reset'] as const) {
    if (when === 'after a reset') {
      await reset(request);
      episodeId = await candyCanesEpisode(request);
    }
    for (const [width, height] of sizes) {
      await page.setViewportSize({ width, height });
      await openShortage(page);
      for (const scheme of ['light', 'dark'] as const) {
        await page.emulateMedia({ colorScheme: scheme });
        await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', scheme);
        const m = await measure(page);
        const at = `at ${width} by ${height}, ${scheme}, ${when}`;
        testInfo.annotations.push({ type: `the table ${at}`, description: JSON.stringify(m) });
        expect(m.rows, `one row per delivery ${at}`).toBe(2);
        if (width === 1280) expect(m.height, `the table at most 190 px high ${at}`).toBeLessThanOrEqual(190);
        for (const [i, s] of m.spread.entries())
          expect(s, `column ${i + 2}'s figures share their right edge ${at}`).toBeLessThanOrEqual(1);
        expect(m.broken, `no figure breaks ${at}`).toEqual([]);
        expect(m.lost.state, `the count made short in the short state ${at}`).toBe('short');
        expect(m.lost.weight, `the count made short the heaviest ${at}`).toBeGreaterThanOrEqual(700);
        expect(m.lost.size, `the count made short larger than the net ${at}`).toBeGreaterThanOrEqual(m.lost.netSize * 1.4);
        expect(m.lost.color, `the count made short not in the net's ink ${at}`).not.toBe(m.lost.netColor);
        expect(m.button, `Show me one in the late row ${at}`).not.toBeNull();
        expect(m.button!.inCell, `Show me one inside the Become short cell ${at}`).toBe(true);
        expect(m.button!.below, `Show me one under the figure ${at}`).toBe(true);
        if (width === 390) {
          expect(m.wrap.scrollWidth, `no sideways scroll at 390 ${at}`).toBeLessThanOrEqual(m.wrap.clientWidth);
          expect(m.wrap.tabIndex, `the box is no stop for the keys while the table fits ${at}`).toBeNull();
        }
        if (m.wrap.scrollWidth > m.wrap.clientWidth + 1)
          expect(m.wrap.tabIndex, `a box that scrolls is reached by the keys ${at}`).toBe('0');
        if (width === 1280 && height === 800)
          for (const [name, bottom] of Object.entries(m.bottoms).filter(([k]) => k !== 'height'))
            expect(bottom, `${name} on the first screen ${at}`).toBeLessThanOrEqual(m.bottoms.height);
        if (testInfo.project.name === 'desktop' && when === 'as the start came')
          await page.screenshot({ path: testInfo.outputPath(`compare-${width}x${height}-${scheme}.png`) });
      }
    }
  }
});

test('reaches Show me one by the keys and opens the order with Enter, the focus staying on it', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The keys are checked at desk sizes.');
  test.setTimeout(240_000);
  await openShortage(page);
  const button = page.getByTestId('result-all-dates-show-one');
  await expect(button).toHaveAttribute('aria-expanded', 'false');
  // From the element before it in the order of the keys, one Tab lands on it.
  await button.evaluate((el) => {
    const probe = document.createElement('button');
    probe.textContent = 'probe';
    probe.setAttribute('data-testid', 'key-probe');
    el.before(probe);
  });
  await page.getByTestId('key-probe').focus();
  await page.keyboard.press('Tab');
  await expect(button).toBeFocused();
  await page.getByTestId('key-probe').evaluate((el) => el.remove());
  await page.keyboard.press('Enter');
  await expect(button).toHaveAttribute('aria-expanded', 'true');
  await expect(button).toBeFocused();
  const card = page.getByTestId('show-one');
  await expect(card).toBeVisible();
  await expect(button).toHaveAttribute('aria-controls', (await card.getAttribute('id'))!);
  // The table and the open order, once both reads have answered, with no violation an engine of rules finds, light and
  // dark.
  await expect(card).toHaveAttribute('aria-busy', 'false', { timeout: 120_000 });
  for (const scheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme: scheme });
    const axe = await new AxeBuilder({ page }).include('[data-testid="shortage-result"]').analyze();
    expect(
      axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`),
      `the table and the order, ${scheme}`,
    ).toEqual([]);
  }
  await page.keyboard.press('Space');
  await expect(button).toHaveAttribute('aria-expanded', 'false');
  await expect(card).toHaveCount(0);
});
