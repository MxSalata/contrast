import { test, expect, type Page } from '@playwright/test';

// The queue's breakpoint on a real start, at a desk's size. The line where a short ingredient's usable units run out
// crosses the table with a fine rule, carries the breakpoint's mark in the queue's column and names the place in a
// pill, on one line of the band's own height; "Why not?" for Lakeview Supermarket marks the same place in its first
// line, kept on one line with its words. With the calendar shown, the table's own tabs step aside so the days and
// their bars stand whole above the fold, and they come back with the table. The test reads and changes nothing: nothing
// is decided or released.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

/** The board once its rows and its run-out line are drawn, with the answer the first visit opens by itself closed. */
async function openBoard(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await expect(page.locator('tr.board-run-out').first()).toBeAttached({ timeout: 60_000 });
  const dialog = page.getByRole('dialog');
  const opened = await dialog
    .first()
    .waitFor({ state: 'visible', timeout: 5_000 })
    .then(() => true)
    .catch(() => false);
  if (opened) {
    await page.keyboard.press('Escape');
    await expect(dialog).toHaveCount(0);
  }
}

test.beforeEach(({}, info) => {
  test.skip(info.project.name !== 'desktop', 'the board as a table, at a desk');
  test.setTimeout(150_000);
});

test("marks the queue's breakpoint with a rule, its mark in the queue's column and the place in a pill", async ({
  page,
}, info) => {
  await openBoard(page);
  const line = page.locator('tr.board-run-out').first();
  await line.scrollIntoViewIfNeeded();
  // Read as one sentence (its text, the colon a screen reader reads included), the line says what it said before.
  const words = ((await line.textContent()) ?? '').replace(/\s+/g, ' ').trim();
  expect(words).toMatch(/ run out at position [\d,]+[:.] .*Later orders that need them are short\.$/);
  const pill = line.locator('.board-break-pill');
  await expect(pill).toBeVisible();
  await expect(pill).toHaveText(/^\S.* run out at position [\d,]+$/);
  await expect(line.getByTestId('queue-break-mark')).toBeVisible();
  const m = await line.evaluate((tr) => {
    const td = tr.querySelector('td')!;
    const pill = tr.querySelector('.board-break-pill')!;
    const mark = tr.querySelector('[data-testid="queue-break-mark"]')!.getBoundingClientRect();
    const queue = document.querySelector('.app-board thead th.board-col-queue')!.getBoundingClientRect();
    const row = tr.getBoundingClientRect();
    const p = pill.getBoundingClientRect();
    return {
      rowHeight: row.height,
      pillInRow: p.top >= row.top - 0.5 && p.bottom <= row.bottom + 0.5,
      pillLines: pill.getClientRects().length,
      markCentre: (mark.left + mark.right) / 2,
      queue: [queue.left, queue.right],
      rule: `${getComputedStyle(td).borderTopStyle} ${getComputedStyle(td).borderTopWidth}`,
    };
  });
  info.annotations.push({ type: 'breakpoint', description: JSON.stringify(m) });
  // The band keeps its own height: 24 px, as the line had before the pill.
  expect(m.rowHeight).toBeLessThanOrEqual(25);
  expect(m.pillInRow).toBe(true);
  expect(m.pillLines).toBe(1);
  expect(m.markCentre).toBeGreaterThanOrEqual(m.queue[0]);
  expect(m.markCentre).toBeLessThanOrEqual(m.queue[1]);
  expect(m.rule).toBe('solid 1px');
  await line.screenshot({ path: info.outputPath('breakpoint-line.png') });
});

test("keeps the breakpoint's mark and the pill's edge in the system's colours when colours are forced", async ({
  page,
}, info) => {
  await page.emulateMedia({ forcedColors: 'active' });
  await openBoard(page);
  const line = page.locator('tr.board-run-out').first();
  await line.scrollIntoViewIfNeeded();
  const m = await line.evaluate((tr) => {
    const mark = getComputedStyle(tr.querySelector('[data-testid="queue-break-mark"]')!);
    const pill = getComputedStyle(tr.querySelector('.board-break-pill')!);
    const row = tr.getBoundingClientRect();
    return {
      forced: matchMedia('(forced-colors: active)').matches,
      markGround: mark.backgroundColor,
      rowGround: getComputedStyle(tr.querySelector('td')!).backgroundColor,
      pillEdge: `${pill.outlineStyle} ${pill.outlineWidth}`,
      rowHeight: row.height,
    };
  });
  info.annotations.push({ type: 'forced colours', description: JSON.stringify(m) });
  expect(m.forced).toBe(true);
  // The mark is drawn, not left in the ground it stands on.
  expect(m.markGround).not.toBe('rgba(0, 0, 0, 0)');
  expect(m.markGround).not.toBe(m.rowGround);
  expect(m.pillEdge).toBe('solid 1px');
  expect(m.rowHeight).toBeLessThanOrEqual(25);
  await line.screenshot({ path: info.outputPath('breakpoint-line-forced.png') });
});

test("marks the same place in Why not?'s first line, on one line with its words", async ({ page }, info) => {
  await openBoard(page);
  await page.getByTestId('why-not-93').click();
  const first = page.locator('.ev-first-text').first();
  await expect(first).toBeVisible({ timeout: 60_000 });
  await expect(first).toHaveText(/by position [\d,]+\.$/);
  const place = first.locator('.ev-break-place');
  await expect(place).toHaveText(/^position [\d,]+\.$/);
  await expect(place.getByTestId('queue-break-mark')).toBeVisible();
  await expect(place.getByTestId('queue-break-mark')).toHaveAttribute('aria-hidden', 'true');
  // A space's width stands between the mark and the word it marks.
  const gap = await place.evaluate((el) => {
    const mark = el.querySelector('[data-testid="queue-break-mark"]')!;
    const range = document.createRange();
    range.setStart(mark.nextSibling!, 0);
    range.setEnd(mark.nextSibling!, 1);
    return range.getBoundingClientRect().left - mark.getBoundingClientRect().right;
  });
  expect(gap).toBeGreaterThanOrEqual(3);
  // The place is the board's breakpoint: the position the run-out line names.
  const board = (await page.locator('tr.board-run-out .board-break-pill').first().innerText()).match(/[\d,]+$/)?.[0];
  expect((await place.innerText()).replace(/\D/g, '')).toBe(board?.replace(/\D/g, ''));
  const tops = await place.evaluate((el) => [...el.getClientRects()].map((r) => Math.round(r.top)));
  expect(new Set(tops).size).toBe(1);
  await page.getByTestId('evidence-panel').screenshot({ path: info.outputPath('why-not-first-line.png') });
});

test('shows the calendar with its days and bars whole above the fold, and the tabs again with the table', async ({
  page,
}, info) => {
  await openBoard(page);
  await expect(page.locator('.board-tabs-row')).toBeVisible();
  await page.getByRole('button', { name: 'Calendar', exact: true }).click();
  await expect(page.locator('.calendar-day').first()).toBeVisible({ timeout: 60_000 });
  await expect(page.locator('.calendar-bars').first()).toBeAttached({ timeout: 60_000 });
  await expect(page.locator('.board-tabs-row')).toBeHidden();
  // The calendar brings its own heading into view once drawn; the window is taken back to its top until it stays there.
  await expect
    .poll(
      async () => {
        return page.evaluate(async () => {
          window.scrollTo(0, 0);
          await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
          return window.scrollY;
        });
      },
      { timeout: 10_000 },
    )
    .toBe(0);
  const m = await page.evaluate(() => {
    const days = [...document.querySelectorAll('.calendar-day')].map((d) => d.getBoundingClientRect());
    const bars = [...document.querySelectorAll('.calendar-bars')].map((d) => d.getBoundingClientRect());
    return {
      window: window.innerHeight,
      daysBottom: Math.max(...days.map((d) => d.bottom)),
      barsBottom: bars.length ? Math.max(...bars.map((d) => d.bottom)) : null,
    };
  });
  info.annotations.push({ type: 'calendar', description: JSON.stringify(m) });
  expect(m.barsBottom).not.toBeNull();
  expect(m.daysBottom).toBeLessThanOrEqual(m.window);
  await page.screenshot({ path: info.outputPath('calendar-1280.png') });
  // The three due boxes still choose the group while the tabs step aside.
  await page.getByTestId('due-card-next_7_days').click();
  await expect(page.getByTestId('due-card-next_7_days')).toHaveAttribute('aria-pressed', 'true');
  await page.getByRole('button', { name: 'Table', exact: true }).click();
  await expect(page.locator('.board-tabs-row')).toBeVisible();
  await expect(page.getByRole('tab', { name: /^Next 7 days/ })).toHaveAttribute('aria-selected', 'true');
});
