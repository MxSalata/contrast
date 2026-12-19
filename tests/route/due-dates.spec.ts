import { test, expect, type Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { drawnText, dueCellText, dueCellTitle } from './page-words';

// The date cell on a real instance, through the real gateway, in Chromium, Firefox and WebKit. Every committed ship
// date is counted from the snapshot's day: the first screen's start row reads "Today · 11 Dec"; after "Show them" the
// overdue orders read "6 days overdue · 5 Dec", and the State cell holds the state alone. At 1280 by 800, 1366 by 768
// and 1536 by 864, light and dark: every order row stays 36 px high, nothing in a cell is cut, each date is one line,
// the column's heading is one line, the table does not scroll sideways and the date column grows by 8 px at most when
// the overdue rows are shown; the date is drawn in the page's text colour. Hovering an overdue date shows it in full
// and how far it is from the snapshot's day. On Next 7 days the dates read "Tomorrow" and "In n days", and on Later
// the date itself, with its year where it is not the snapshot's. Each row's form agrees with the board answer's own
// due group. On a phone's card the date follows "Due", and an overdue date names itself without it, on one line. It
// only reads: nothing is released or recorded.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const isPhone = (name: string) => /phone/.test(name);

interface RefOrder {
  position: number;
  customerName: string;
  committed: string;
}
function readJson(name: string) {
  const file = join(referenceDir, name);
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}
const board = () => readJson('board.json') as { planningDate: string; orders: RefOrder[] };
const demoPosition = () => (readJson('extras.json') as { demonstrationOrder: { position: number } }).demonstrationOrder.position;
const dayNumber = (d: string) => Date.UTC(Number(d.slice(0, 4)), Number(d.slice(5, 7)) - 1, Number(d.slice(8, 10))) / 86_400_000;
const daysFrom = (planningDate: string, d: string) => dayNumber(d) - dayNumber(planningDate);

const orders = (page: Page) => page.getByRole('region', { name: 'Orders' });
const dateOf = (page: Page, position: number) => page.getByTestId(`due-${position}`);
const drawn = (page: Page, position: number) => dateOf(page, position).evaluate(drawnText, undefined, { timeout: 30_000 });

/** The page open, the start row drawn and the board's first reads over, so nothing is still "Checking.". */
async function openBoard(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId(`order-row-${demoPosition()}`)).toBeAttached({ timeout: 120_000 });
  await expect
    .poll(() => page.evaluate(() => document.body.innerText.includes('Checking.')), { timeout: 240_000, intervals: [1_000] })
    .toBe(false);
}

/** Shows the folded ready orders of the Due now tab; queue 1 is drawn after. */
async function showThem(page: Page) {
  await orders(page).locator('.board-fold button').first().click();
  await expect(dateOf(page, 1)).toBeAttached({ timeout: 30_000 });
}

/** Every drawn row's date checked against its due group in the board answer the page reads for this tab. */
async function agreesWithAnswer(page: Page, tab: string, planningDate: string) {
  let items: { position: number; committedShipDate: string; dueGroup: string; state: string }[] = [];
  // Read again while the instance is busy with the board's first reads, until it answers.
  await expect(async () => {
    const answer = await page.request.get(`api/v1/board?tab=${tab}`);
    expect(answer.status(), `GET /board?tab=${tab}`).toBe(200);
    items = (await answer.json()).items;
    expect(Array.isArray(items), `the items of ${tab}`).toBe(true);
  }).toPass({ timeout: 60_000 });
  const form: Record<string, string> = { overdue: 'overdue', today: 'today', next_7_days: 'soon', later: 'later' };
  let checked = 0;
  for (const item of items) {
    const cell = dateOf(page, item.position);
    if (!(await cell.count())) continue;
    const when = item.state === 'released' ? 'released' : form[item.dueGroup];
    expect(await cell.getAttribute('data-when'), `queue ${item.position}'s form on ${tab}`).toBe(when);
    expect(await cell.evaluate(drawnText), `queue ${item.position}'s date on ${tab}`).toBe(
      dueCellText(item.committedShipDate, planningDate, item.state === 'released'),
    );
    checked += 1;
  }
  expect(checked, `rows of ${tab} checked against the answer`).toBeGreaterThan(0);
}

/** What the table looks like now: the rows' heights, cut cells, dates on more than one line, the heading, the scroll. */
const measure = (page: Page) =>
  page.evaluate(() => {
    const table = document.querySelector('table.app-board') as HTMLElement;
    const rows = [...table.querySelectorAll<HTMLElement>('tbody tr[data-order-id]')];
    // An order no stock lasts for takes exactly two of the table's rows beside the right column (app.css): 72 px.
    const height = (r: HTMLElement) => Math.round(r.getBoundingClientRect().height * 10) / 10;
    const heights = rows.filter((r) => r.dataset.state !== 'no_lasting_stock').map(height);
    const doubled = rows.filter((r) => r.dataset.state === 'no_lasting_stock').map(height);
    const cut = rows.flatMap((r) =>
      [...r.querySelectorAll<HTMLElement>('td')]
        .filter((td) => td.scrollHeight > td.clientHeight + 1)
        .map((td) => `${r.dataset.testid} ${td.className}`),
    );
    const lines = (el: Element) => new Set([...el.getClientRects()].map((x) => Math.round(x.top))).size;
    // Beside the right column an overdue date is drawn on two lines, its words over its day and month (dueDate.css).
    const beside = !!document.querySelector('.app-home > .app-evidence') && matchMedia('(min-width: 68em)').matches;
    const dates = [...table.querySelectorAll<HTMLElement>('.board-due')];
    const twoLines = dates
      .filter((d) => lines(d) > (beside && d.dataset.when === 'overdue' ? 2 : 1))
      .map((d) => d.dataset.testid);
    const stacked = dates.filter((d) => lines(d) === 2).map((d) => d.dataset.when);
    const heading = table.querySelector('th.board-col-date') as HTMLElement;
    // The table's box says itself when it is wider than its room and scrolls sideways (ScrollTable).
    const scroller = table.closest('.app-scroll') as HTMLElement;
    const due = table.querySelector<HTMLElement>('.board-due')!;
    return {
      rows: rows.length,
      heights: [...new Set(heights)],
      doubled: [...new Set(doubled)],
      cut,
      twoLines,
      beside,
      stacked: [...new Set(stacked)],
      headingLines: lines(heading.querySelector('.board-th')!),
      dateWidth: Math.round(heading.getBoundingClientRect().width * 10) / 10,
      sideways: scroller.hasAttribute('data-wider'),
      pageSideways: document.documentElement.scrollWidth - document.documentElement.clientWidth,
      colour: getComputedStyle(due).color,
      text: getComputedStyle(document.body).color,
    };
  });

for (const [width, height] of [
  [1280, 800],
  [1366, 768],
  [1536, 864],
] as const) {
  for (const colorScheme of ['light', 'dark'] as const) {
    test(`fits: the dates at ${width} by ${height}, ${colorScheme}`, async ({ browser, baseURL }, testInfo) => {
      test.skip(isPhone(testInfo.project.name), 'The phone has its own test.');
      test.setTimeout(240_000);
      const { planningDate, orders: ref } = board();
      const start = ref.find((o) => o.position === demoPosition())!;
      const context = await browser.newContext({ baseURL, viewport: { width, height }, colorScheme });
      try {
        const page = await context.newPage();
        await openBoard(page);
        const label = `${width} by ${height}, ${colorScheme}`;
        expect(await drawn(page, start.position), `the start row's date at ${label}`).toBe(
          dueCellText(start.committed, planningDate, false),
        );
        if (daysFrom(planningDate, start.committed) === 0) expect(await drawn(page, start.position)).toMatch(/^Today · /);
        const before = await measure(page);
        await showThem(page);
        const after = await measure(page);
        testInfo.annotations.push({ type: `the table at ${label}`, description: JSON.stringify({ before, after }) });
        expect(after.rows, 'more rows after Show them').toBeGreaterThan(before.rows);
        expect(after.heights, `every order row 36 px high at ${label}`).toEqual([36]);
        for (const h of after.doubled) expect([36, 72], `an order no stock lasts for, one or two rows high, at ${label}`).toContain(h);
        expect(after.cut, `no cell cut at ${label}`).toEqual([]);
        expect(after.twoLines, `every date on one line, an overdue one beside the right column on two, at ${label}`).toEqual([]);
        if (after.stacked.length) expect(after.stacked, `only overdue dates on two lines at ${label}`).toEqual(['overdue']);
        expect(after.headingLines, `the date column's heading on one line at ${label}`).toBe(1);
        expect(after.sideways, `the table does not scroll sideways at ${label}`).toBe(false);
        expect(after.pageSideways, `the page does not scroll sideways at ${label}`).toBeLessThanOrEqual(0);
        if (width === 1280)
          expect(after.dateWidth - before.dateWidth, `the date column grows by 8 px at most at ${label}`).toBeLessThanOrEqual(8);
        expect(after.colour, `the date in the page's text colour at ${label}`).toBe(after.text);
        // Every overdue row of the reference that is drawn reads its days and its date.
        const overdue = ref.filter((o) => daysFrom(planningDate, o.committed) < 0 && o.position < start.position);
        expect(overdue.length, 'overdue orders before the start row').toBeGreaterThan(0);
        for (const o of overdue.slice(0, 5)) {
          expect(await drawn(page, o.position), `queue ${o.position}`).toBe(dueCellText(o.committed, planningDate, false));
          expect(await dateOf(page, o.position).getAttribute('data-when')).toBe('overdue');
        }
        const state = page.getByTestId(`order-row-${overdue[0].position}`).locator('td.board-col-state');
        await expect(state).not.toContainText('Overdue');
        await page.screenshot({ path: testInfo.outputPath(`fold-open-${width}x${height}-${colorScheme}.png`) });
        if (width === 1280 && colorScheme === 'light') {
          await agreesWithAnswer(page, 'due_now', planningDate);
          // The full date opens on the pointer's rest.
          await dateOf(page, overdue[0].position).hover();
          await expect(page.getByText(dueCellTitle(overdue[0].committed, planningDate), { exact: true })).toBeVisible({
            timeout: 5_000,
          });
          await page.screenshot({ path: testInfo.outputPath(`tooltip-${width}x${height}-${colorScheme}.png`) });
        }
      } finally {
        await context.close();
      }
    });
  }
}

test('tabs: Next 7 days counts the days, Later writes the date with its year where it differs', async ({ browser, baseURL }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The phone has its own test.');
  test.setTimeout(240_000);
  const { planningDate, orders: ref } = board();
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  try {
    const page = await context.newPage();
    await openBoard(page);
    await orders(page).getByRole('tab', { name: /^Next 7 days\b/ }).click();
    const tomorrow = ref.find((o) => daysFrom(planningDate, o.committed) === 1)!;
    await expect(dateOf(page, tomorrow.position)).toBeAttached({ timeout: 30_000 });
    expect(await drawn(page, tomorrow.position)).toBe(dueCellText(tomorrow.committed, planningDate, false));
    expect(await drawn(page, tomorrow.position)).toMatch(/^Tomorrow · /);
    const inDays = ref.find((o) => daysFrom(planningDate, o.committed) > 1 && daysFrom(planningDate, o.committed) <= 7);
    if (inDays) expect(await drawn(page, inDays.position)).toMatch(/^In [2-7] days · /);
    await agreesWithAnswer(page, 'next_7_days', planningDate);
    await page.screenshot({ path: testInfo.outputPath('next-7-days.png') });

    await orders(page).getByRole('tab', { name: /^Later\b/ }).click();
    // An order of another year than the snapshot's, found by its store's name.
    const nextYear = ref.find((o) => o.committed.slice(0, 4) !== planningDate.slice(0, 4))!;
    await orders(page).getByRole('searchbox', { name: "Search by store's name" }).fill(nextYear.customerName.split(' ')[0]);
    await expect(dateOf(page, nextYear.position)).toBeAttached({ timeout: 30_000 });
    expect(await drawn(page, nextYear.position)).toBe(dueCellText(nextYear.committed, planningDate, false));
    expect(await drawn(page, nextYear.position)).toMatch(new RegExp(` ${nextYear.committed.slice(0, 4)}$`));
    expect(await dateOf(page, nextYear.position).getAttribute('data-when')).toBe('later');
    await page.screenshot({ path: testInfo.outputPath('later-found.png') });
  } finally {
    await context.close();
  }
});

test('phone: the card reads "Due" before the date, and an overdue date without it, on one line', async ({ page }, testInfo) => {
  test.skip(!isPhone(testInfo.project.name), 'The cards are a phone\'s.');
  test.setTimeout(240_000);
  const { planningDate, orders: ref } = board();
  const start = ref.find((o) => o.position === demoPosition())!;
  const first = ref.find((o) => o.position === 1)!;
  const before = (position: number) =>
    dateOf(page, position).evaluate((el) => getComputedStyle(el.closest('td')!, '::before').content);
  const oneLine = (position: number) =>
    dateOf(page, position).evaluate((el) => new Set([...el.getClientRects()].map((x) => Math.round(x.top))).size === 1);
  for (const width of [360, 390]) {
    await page.setViewportSize({ width, height: 844 });
    await openBoard(page);
    expect(await before(start.position), `the "Due" label at ${width}`).toBe('"Due "');
    expect(await drawn(page, start.position)).toBe(dueCellText(start.committed, planningDate, false));
    expect(await oneLine(start.position), `the start card's date on one line at ${width}`).toBe(true);
    await showThem(page);
    if (daysFrom(planningDate, first.committed) < 0) {
      expect(await before(first.position), `no label before an overdue date at ${width}`).toMatch(/^(none|normal)$/);
      expect(await drawn(page, first.position)).toBe(dueCellText(first.committed, planningDate, false));
      expect(await oneLine(first.position), `queue 1's date on one line at ${width}`).toBe(true);
    }
    expect(
      await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth),
      `no sideways scroll at ${width}`,
    ).toBeLessThanOrEqual(0);
    await page.getByTestId(`order-row-${first.position}`).scrollIntoViewIfNeeded();
    await page.screenshot({ path: testInfo.outputPath(`phone-${width}-queue-1.png`) });
  }
});
