import { test, expect, type Page } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// The figures under the board say whether they are good or bad, on a real start. Each tile gives what its figure is
// part of, a comparison inside the data and which way is better, all read from the board route's own answer and the
// workspace's, and the same as the reference's Friday figures: the stock figure's units out of every unit on hand, the
// orders past their ship date out of every open order, the suppliers' least and most often on time by the promised
// date beside the all-supplier figure, and what counts as a damp spell. At 1280 by 800 the strip stays under the
// table and the first screen keeps Lakeview Supermarket's order whole; on a phone the tiles stack, one to a line.
// Every test only reads.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

interface Percent { numerator: number; denominator: number; tenths: number | null }
interface Figure {
  id: 'supplier_on_time' | 'stock_inside_window' | 'orders_past_committed' | 'humidity';
  numerator: number | null;
  denominator: number | null;
  tenths: number | null;
  value: number | null;
  secondary: Percent | null;
  bySupplier: { rows: { delivered: number; lateCommitted: Percent }[] } | null;
}
interface Reference {
  board: { summary: { V2: { open: number } }; parts: { onHand: number }[] };
  extras: { fridayStrip: { stock_inside_window: { value: number }; orders_past_committed: { value: number } } };
}

function reference(): Reference {
  const read = (name: string) => {
    const file = join(referenceDir, name);
    if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
    return JSON.parse(readFileSync(file, 'utf8'));
  };
  return { board: read('board.json'), extras: read('extras.json') };
}

const count = (n: number) => n.toLocaleString('en-US');
// A share in tenths rounded half up, written with one decimal, as the page and the routes write it.
const tenths = (n: number, d: number) => Math.floor((2000 * n + d) / (2 * d));
const share = (n: number, d: number) => `${(tenths(n, d) / 10).toFixed(1)}%`;
const inTen = (n: number, d: number) => Math.floor((20 * n + d) / (2 * d));

async function openBoard(page: Page) {
  const board = page.waitForResponse(
    (r) => {
      const url = new URL(r.url());
      return r.request().method() === 'GET' && url.pathname.endsWith('/api/v1/board') && !url.searchParams.get('cursor');
    },
    { timeout: 60_000 },
  );
  const workspace = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'),
    { timeout: 60_000 },
  );
  await page.goto(pagePath);
  return { board: await (await board).json(), workspace: await (await workspace).json() };
}

test('each figure under the board gives its whole, a comparison and which way is better', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The words are read at desktop width; the phone test reads the stacking.');
  test.setTimeout(120_000);
  const ref = reference();
  const { board, workspace } = await openBoard(page);
  const figure = (id: Figure['id']) => (board.figures as Figure[]).find((f) => f.id === id)!;

  // The route: the stock figure's units over every unit on hand, as the reference counts them ingredient by ingredient.
  const stock = figure('stock_inside_window');
  const onHand = ref.board.parts.reduce((sum, p) => sum + p.onHand, 0);
  expect({ numerator: stock.numerator, denominator: stock.denominator, tenths: stock.tenths }, 'the stock share').toEqual({
    numerator: ref.extras.fridayStrip.stock_inside_window.value,
    denominator: onHand,
    tenths: tenths(ref.extras.fridayStrip.stock_inside_window.value, onHand),
  });
  expect(board.summary.openOrders, 'every open order').toBe(ref.board.summary.V2.open);

  const strip = page.getByRole('region', { name: 'Figures' });
  await expect(strip).toBeVisible({ timeout: 30_000 });

  // Suppliers: the all-supplier share by the promised date, the least and most often on time beside it.
  const suppliers = figure('supplier_on_time');
  const onTime = suppliers.bySupplier!.rows.map((r) => ({ n: r.delivered - r.lateCommitted.numerator, d: r.delivered }));
  const worst = onTime[0];
  const best = onTime[onTime.length - 1];
  for (const r of onTime) {
    expect(r.n * worst.d - worst.n * r.d, 'the first row is the least on time').toBeGreaterThanOrEqual(0);
    expect(best.n * r.d - r.n * best.d, 'the last row is the most on time').toBeGreaterThanOrEqual(0);
  }
  await expect(strip.getByTestId('tile-supplier_on_time-bar')).toHaveText(
    `By supplier: ${share(worst.n, worst.d)} to ${share(best.n, best.d)} · higher is better`,
  );

  // Stock: its units out of every unit in stock, the share, which way is better, and the plain meaning out of ten.
  await expect(strip.getByTestId('tile-stock_inside_window-value')).toHaveText(
    `${count(stock.value!)} units of ${count(onHand)} in stock`,
  );
  await expect(strip.getByTestId('tile-stock_inside_window-bar')).toHaveText(`${share(stock.value!, onHand)} · lower is better`);
  await expect(strip.getByTestId('tile-stock_inside_window-meaning')).toHaveText(
    `${inTen(stock.value!, onHand)} in 10 units in stock expire too soon to ship`,
  );

  // Orders: past their ship date out of every open order of the plan.
  const past = figure('orders_past_committed');
  expect(past.value, 'the orders past their ship date').toBe(ref.extras.fridayStrip.orders_past_committed.value);
  await expect(strip.getByTestId('tile-orders_past_committed-value')).toHaveText(
    `${count(past.value!)} of ${count(board.summary.openOrders)} open orders`,
  );
  await expect(strip.getByTestId('tile-orders_past_committed-bar')).toHaveText(
    `${share(past.value!, board.summary.openOrders)} · lower is better`,
  );

  // Humidity: what counts as a damp spell, from the workspace's rules.
  await expect(strip.getByTestId('tile-humidity-rule')).toHaveText(
    `A damp spell: ${workspace.humidity.threshold}% or more for ${workspace.humidity.minHours} h in a row · lower is better`,
  );

  // Each bar is as long as its share.
  const bars = await strip.locator('.strip-share').evaluateAll((els) =>
    els.map((el) => {
      const track = el.querySelector('.strip-bar')!.getBoundingClientRect().width;
      const fill = el.querySelector('.strip-bar-fill')!.getBoundingClientRect().width;
      return { id: el.getAttribute('data-testid'), part: track > 0 ? fill / track : -1 };
    }),
  );
  const want: Record<string, number> = {
    'tile-supplier_on_time-bar': (suppliers.secondary!.tenths ?? 0) / 1000,
    'tile-stock_inside_window-bar': tenths(stock.value!, onHand) / 1000,
    'tile-orders_past_committed-bar': tenths(past.value!, board.summary.openOrders) / 1000,
  };
  expect(bars.map((b) => b.id).sort(), 'three bars').toEqual(Object.keys(want).sort());
  for (const b of bars) expect(Math.abs(b.part - want[b.id!]), `${b.id} as long as its share`).toBeLessThan(0.02);

  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  await strip.screenshot({ path: join(out, 'strip-reference.png') });
});

test('keeps the strip under the table, the first screen whole at 1280 by 800, and the tiles stacked on a phone', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  await page.goto(pagePath);
  const strip = page.getByRole('region', { name: 'Figures' });
  await expect(strip.getByTestId('tile-stock_inside_window-bar')).toBeVisible({ timeout: 60_000 });
  const m = await page.evaluate(() => {
    const box = (el: Element | null | undefined) => (el ? el.getBoundingClientRect() : null);
    const start = box(document.querySelector('[data-testid="start-here"]')?.closest('tr'));
    const table = box(document.querySelector('.app-orders table'));
    const tiles = [...document.querySelectorAll('.strip-tile')].map((t) => t.getBoundingClientRect());
    return {
      startBottom: start ? start.bottom + window.scrollY : null,
      tableBottom: table ? table.bottom + window.scrollY : null,
      tilesTop: Math.min(...tiles.map((t) => t.top + window.scrollY)),
      lefts: tiles.map((t) => Math.round(t.left)),
      widths: tiles.map((t) => Math.round(t.width)),
      stripWidth: document.querySelector('.strip-row')!.getBoundingClientRect().width,
      sideways: document.documentElement.scrollWidth - window.innerWidth,
      viewport: window.innerHeight,
    };
  });
  testInfo.annotations.push({ type: 'the strip', description: JSON.stringify(m) });
  expect(m.sideways, 'no sideways scroll').toBeLessThanOrEqual(0);
  expect(m.tilesTop, 'the tiles under the table').toBeGreaterThanOrEqual(m.tableBottom!);
  if (testInfo.project.name === 'phone') {
    // One tile to a line, each as wide as the strip.
    expect(new Set(m.lefts).size, 'the tiles stacked').toBe(1);
    for (const w of m.widths) expect(Math.abs(w - m.stripWidth), 'each tile as wide as the strip').toBeLessThanOrEqual(1);
  } else {
    expect(m.startBottom, "Lakeview Supermarket's order whole on the first screen").not.toBeNull();
    expect(m.startBottom!, "Lakeview Supermarket's order whole on the first screen").toBeLessThanOrEqual(m.viewport);
  }
});
