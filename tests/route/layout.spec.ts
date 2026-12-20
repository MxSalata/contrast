import { test, expect, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The page's layout at the widths it is made for, on a default first start: the board's header row stays one line high
// beside the evidence column at 1280 by 800 (no heading wraps that the board can keep on one line, and the table does
// not scroll sideways); the board's due boxes keep each state's pill inside the box at 800 and 1024 wide, with no
// sideways scroll of the page; the shortage view never scrolls the page sideways, on a phone or at 800 wide; the header's
// controls (the name, each rule in force, the workflow entry, the humidity, the tour and the workspace's line) never lie
// over one another, on a phone and at 800, 1024 and 1280 wide; the header's second line is one row at 900, 1060, 1280
// and 1366 wide, its practice line whole or without its middle sentence or with its first sentence alone, and
// "Limits", the reset and the two links on that row; and the receipt dialog's buttons on a phone either share
// a line or fill one, so no short button stands alone at the side of its line. On a large screen the board and the
// shortage view use the width with blocks side by side, never with longer lines: at 1600, 1920, 2560 and 3440 wide
// neither scrolls the page sideways, no line of the board's sentences runs past 100 characters and none of the
// shortage view's past 114 (its measure of about 110, the Why not? window's), and at 2560 their content
// spans at least 70% of the window; from 1600 the shortage's evidence stands beside its options, and around that
// switch (1560, 1600, 1640) the view shows each of its blocks once. The workflow tasks list grows with the window too:
// from 1280 to 2560 each task's row fills the list with its title on one line, and from 1600 the list is 1300 px wide
// or more. Under each of these views the foot's API link starts where the view's own column starts. Why not?'s window
// lays its content out by its own width: at 1920 and 2560 the order and the shipments on the way stand in two columns,
// at 1280 in one, and around the switch (a window just under and just past 1400 px) in one and in two; no table is
// wider than its column, no line runs past 114 characters (its measure of about 110) and the size grip lies below the
// content. On an installation the dashboard's link and the sentence on its sign-in take one line under the figures, at
// 1280 and at 2560 wide. Text grows from a 1600 px window: body text 16 px at 1920 and 17 px at 2560, the chips and
// the small muted lines never under 13 px there, and 1280 as it was.
// On a phone (390 by 844 and 360 by 640) the header is folded to one row, at most 120 px high, with the rules, the
// limits, the reset and "How this was calculated" one press away behind "More"; each order of the board is a card
// with nothing of it off to the side, and the page never scrolls sideways; and the release review, there and on a
// screen as short as a phone on its side, scrolls as one page with one line and both buttons whole in view. Where the
// main pointer is a finger, what is pressed on the board is at least 44 px high. The release review scrolls by keys:
// Tab reaches its lists and End brings its Total row into view; on a phone, where it is one page scrolled from its
// title, Page Down stops with the Total row whole in view on the way down and End takes it to its last line.
// It only opens the receipt's dialog and the release review and closes them again: nothing is recorded or reserved.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

async function openShortage(page: Page) {
  await page.goto(pagePath);
  await page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' })
    .click();
  await expect(page.getByTestId('shortage-state-line')).toBeVisible({ timeout: 30_000 });
}

test("keeps the board's header row one line high at 1280 by 800", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The board beside the evidence column is checked at desktop width.');
  await page.goto(pagePath);
  const orders = page.getByRole('region', { name: 'Orders' });
  await expect(orders.getByRole('columnheader', { name: 'Committed ship date' })).toBeVisible({ timeout: 30_000 });
  const layout = await page.evaluate(() => {
    const date = [...document.querySelectorAll('thead th')].find((t) => t.textContent?.trim() === 'Committed ship date');
    const words = date?.querySelector('.board-th') ?? date;
    const box = date?.closest('.app-scroll');
    return {
      lines: words ? words.getClientRects().length : 0,
      sideways: box ? box.scrollWidth - box.clientWidth : -1,
    };
  });
  expect(layout.lines, 'the committed ship date heading on one line').toBe(1);
  expect(layout.sideways, 'the board fits its box with no sideways scroll').toBeLessThanOrEqual(0);
});

test("keeps every due box's pills inside the box at 800 and 1024 wide, with no sideways scroll", async ({ page }) => {
  for (const width of [800, 1024]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(pagePath);
    await expect(page.getByTestId('due-card-later').locator('.board-card-state').first()).toBeVisible({
      timeout: 30_000,
    });
    const layout = await page.evaluate(() => ({
      page: document.documentElement.scrollWidth - window.innerWidth,
      past: [...document.querySelectorAll('.board-card')].flatMap((card) => {
        const right = card.getBoundingClientRect().right;
        return [...card.querySelectorAll('.board-card-state')].map((pill) => ({
          words: pill.textContent?.trim() ?? '',
          past: Math.round(pill.getBoundingClientRect().right - right),
        }));
      }),
    }));
    expect(layout.past.length, `the due boxes' pills at ${width} px`).toBeGreaterThan(0);
    for (const pill of layout.past)
      expect(pill.past, `"${pill.words}" inside its box at ${width} px`).toBeLessThanOrEqual(0);
    expect(layout.page, `no sideways scroll of the page at ${width} px`).toBeLessThanOrEqual(0);
  }
});

test('never scrolls the page sideways in the shortage view, on a phone and at 800 wide', async ({ page }) => {
  for (const width of [390, 800]) {
    await page.setViewportSize({ width, height: 844 });
    await openShortage(page);
    const widths = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth]);
    expect(widths[0], `no sideways scroll of the page at ${width} px`).toBeLessThanOrEqual(widths[1]);
  }
});

test("keeps the header's controls apart on a phone and at 800, 1024 and 1280 wide", async ({ page }) => {
  for (const width of [390, 800, 1024, 1280]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(pagePath);
    await expect(page.getByTestId('workflow-entry')).toBeVisible({ timeout: 30_000 });
    // On a phone the header is folded to one row: its controls are measured with the rest of it opened by "More".
    if (width === 390) await page.getByTestId('header-more').click();
    await expect(page.getByTestId('header-rules').locator('.header-rule').first()).toBeVisible({ timeout: 30_000 });
    const layout = await page.evaluate(() => {
      const header = document.querySelector('header.app-header');
      const controls = header
        ? [
            ...header.querySelectorAll(
              '.header-brand, .header-rule, .header-workflow, .header-humidity, .header-tour, .header-workspace > *',
            ),
          ].filter((el) => el.getBoundingClientRect().width > 0)
        : [];
      const name = (el: Element) =>
        el.getAttribute('data-testid') ?? el.querySelector('[data-testid]')?.getAttribute('data-testid') ?? el.className;
      const over: string[] = [];
      controls.forEach((a, i) =>
        controls.slice(i + 1).forEach((b) => {
          if (a.contains(b) || b.contains(a)) return;
          const r = a.getBoundingClientRect();
          const s = b.getBoundingClientRect();
          const across = Math.min(r.right, s.right) - Math.max(r.left, s.left);
          const down = Math.min(r.bottom, s.bottom) - Math.max(r.top, s.top);
          if (across > 1 && down > 1) over.push(`${name(a)} and ${name(b)}`);
        }),
      );
      return { controls: controls.length, over };
    });
    expect(layout.controls, `the header's controls at ${width} px`).toBeGreaterThan(3);
    expect(layout.over, `no two header controls overlap at ${width} px`).toEqual([]);
  }
});

test("keeps the header's second line on one row at 900, 1060, 1280 and 1366 wide, the practice line shortened where it must be", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The one-row second line is checked at desktop widths.');
  const forms = [
    'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.',
    'Demonstration on sample data. Reset puts it all back.',
    'Demonstration on sample data.',
  ];
  const shown: string[] = [];
  for (const width of [900, 1060, 1280, 1366]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(pagePath);
    await expect(page.getByTestId('header-reset')).toBeVisible({ timeout: 30_000 });
    await expect(page.getByTestId('header-how')).toBeVisible();
    await expect(page.getByTestId('header-practice')).toHaveText(forms[0]);
    const row = await page.evaluate(async () => {
      // Two frames, so the row has been measured and drawn again in the form it has room for.
      await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
      const line = document.querySelector('[data-testid="header-practice"]')!;
      const sentences = [...line.querySelectorAll<HTMLElement>('[data-sentence]')].filter(
        (el) => getComputedStyle(el).visibility !== 'hidden',
      );
      const boxes = [
        ...sentences,
        document.querySelector('[data-testid="header-limits-control"]')!,
        ...document.querySelectorAll('.header-workspace > *'),
      ]
        .map((el) => ({
          name:
            el.getAttribute('data-testid') ?? el.querySelector('[data-testid]')?.getAttribute('data-testid') ?? el.textContent ?? '',
          box: el.getBoundingClientRect(),
        }))
        .filter((drawn) => drawn.box.width > 0);
      const top = Math.max(...boxes.map((drawn) => drawn.box.top));
      const bottom = Math.min(...boxes.map((drawn) => drawn.box.bottom));
      const bar = document.querySelector('[data-testid="header-limits"]')!.getBoundingClientRect();
      return {
        words: sentences.map((el) => el.textContent).join(''),
        names: boxes.map((drawn) => drawn.name),
        // Everything on the row shares a band of the screen with everything else: nothing is on a second row.
        shared: bottom - top,
        height: bar.height,
        right: Math.max(...boxes.map((drawn) => drawn.box.right)) - bar.right,
        sideways: document.documentElement.scrollWidth - window.innerWidth,
      };
    });
    expect(forms, `the practice line at ${width} px is one of its three forms`).toContain(row.words);
    for (const name of ['header-limits-control', 'header-reset', 'header-how', 'header-api'])
      expect(row.names, `${name} on the second line at ${width} px`).toContain(name);
    expect(row.shared, `the practice line, "Limits", the reset and the links on one row at ${width} px`).toBeGreaterThan(8);
    expect(row.height, `the second line is one row high at ${width} px`).toBeLessThan(44);
    expect(row.right, `nothing of the row past its right end at ${width} px`).toBeLessThanOrEqual(0);
    expect(row.sideways, `no sideways scroll of the page at ${width} px`).toBeLessThanOrEqual(0);
    shown.push(row.words);
  }
  // The line never grows shorter as the window grows wider.
  for (let i = 1; i < shown.length; i += 1)
    expect(forms.indexOf(shown[i]), 'a wider window shows no shorter form').toBeLessThanOrEqual(forms.indexOf(shown[i - 1]));
});

test("keeps no button alone at the side of the receipt dialog's foot on a phone", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await openShortage(page);
  // Every undelivered shipment stands under its own heading: closed until pressed, or open by itself once a decision
  // is in force or today's orders are released. It is pressed only when it is closed, so a press never closes it.
  const shipments = page.getByTestId('fold-shipments');
  await expect(shipments).toBeVisible({ timeout: 60_000 });
  if ((await shipments.getAttribute('open')) === null) await page.getByTestId('fold-shipments-summary').click();
  await expect(shipments).toHaveAttribute('open', '');
  await page.locator('[data-testid^="record-receipt-"]').first().click();
  const dialog = page.getByRole('dialog');
  await expect(dialog.getByRole('button', { name: 'See what this changes', exact: true })).toBeVisible({ timeout: 30_000 });
  const rows = await page.evaluate(() => {
    const foot = document.querySelector('.rc-buttons');
    if (!foot) return null;
    const width = foot.getBoundingClientRect().width;
    const byLine = new Map<number, number[]>();
    for (const b of foot.querySelectorAll(':scope > button')) {
      const r = b.getBoundingClientRect();
      if (!r.width) continue;
      const top = Math.round(r.top);
      byLine.set(top, [...(byLine.get(top) ?? []), r.width]);
    }
    return { width, lines: [...byLine.values()] };
  });
  expect(rows, "the dialog's buttons").not.toBeNull();
  for (const line of rows!.lines)
    if (line.length === 1) expect(line[0], 'a button alone on its line fills it').toBeGreaterThanOrEqual(rows!.width - 2);
  await page.keyboard.press('Escape');
  await expect(dialog).toBeHidden();
});

/**
 * The layout of a view in the window: the page's sideways scroll; the share of the window's width that its blocks span,
 * from the leftmost to the rightmost; and the longest line, in characters, of its sentences (paragraphs and list items
 * outside tables). Run in the page.
 */
function layoutOf({ blocks, text }: { blocks: string; text: string }) {
  const boxes = [...document.querySelectorAll(blocks)]
    .map((el) => el.getBoundingClientRect())
    .filter((r) => r.width > 0 && r.height > 0);
  const span = boxes.length
    ? (Math.max(...boxes.map((r) => r.right)) - Math.min(...boxes.map((r) => r.left))) / window.innerWidth
    : 0;
  let line = 0;
  for (const el of document.querySelectorAll(`${text} :is(p, li)`)) {
    if (el.closest('table') || !el.getClientRects().length) continue;
    const tops = new Map<number, number>();
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      const words = n.textContent ?? '';
      for (let i = 0; i < words.length; i++) {
        const range = document.createRange();
        range.setStart(n, i);
        range.setEnd(n, i + 1);
        const r = range.getClientRects()[0];
        if (!r || !r.width) continue;
        const top = Math.floor(r.top / 4);
        tops.set(top, (tops.get(top) ?? 0) + 1);
      }
    }
    for (const count of tops.values()) line = Math.max(line, count);
  }
  return { sideways: document.documentElement.scrollWidth - window.innerWidth, span, line };
}

test('uses a large screen for the board and the shortage view, with blocks side by side and lines kept short', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'A large screen is checked at desktop widths.');
  for (const [width, height] of [
    [1600, 900],
    [1920, 1080],
    [2560, 1440],
    [3440, 1440],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await expect(page.getByRole('region', { name: 'Orders' }).getByRole('columnheader', { name: 'Store' })).toBeVisible({
      timeout: 30_000,
    });
    const board = await page.evaluate(layoutOf, { blocks: '.app-home > *', text: '.app-home' });
    expect(board.sideways, `no sideways scroll of the board at ${width} px`).toBeLessThanOrEqual(0);
    expect(board.line, `the board's longest line at ${width} px`).toBeLessThanOrEqual(100);
    if (width === 2560) expect(board.span, 'the board spans at least 70% of a 2560 px window').toBeGreaterThanOrEqual(0.7);

    await openShortage(page);
    const view = await page.evaluate(layoutOf, { blocks: '.sh-body > *', text: '.sh-body' });
    const beside = await page.evaluate(() => {
      // The options stand for the left column, the four closed headings of the evidence for the right one.
      const head = document.querySelector('[data-testid="option-cards"]')?.getBoundingClientRect();
      const evidence = document.querySelector('.sh-body .sh-folds')?.getBoundingClientRect();
      return !!head && !!evidence && evidence.left >= head.right && evidence.top < head.bottom;
    });
    expect(view.sideways, `no sideways scroll of the shortage view at ${width} px`).toBeLessThanOrEqual(0);
    expect(view.line, `the shortage view's longest line at ${width} px`).toBeLessThanOrEqual(114);
    expect(beside, `the evidence beside the situation and its options at ${width} px`).toBe(true);
    if (width === 2560)
      expect(view.span, 'the shortage view spans at least 70% of a 2560 px window').toBeGreaterThanOrEqual(0.7);
    expect(await footLeft(page, '.sh-panel'), `the API link under the shortage view at ${width} px`).toBe(0);
    await page.goto(pagePath);
    await expect(page.getByRole('region', { name: 'Orders' })).toBeVisible({ timeout: 30_000 });
    expect(await footLeft(page, '.app-home'), `the API link under the board at ${width} px`).toBe(0);
  }
});

/** How far the foot's API link starts from the left edge of the view's own column, in pixels. */
function footLeft(page: Page, view: string) {
  return page.evaluate(
    (selector) =>
      Math.round(
        document.querySelector('.app-footer a')!.getBoundingClientRect().left -
          document.querySelector(selector)!.getBoundingClientRect().left,
      ),
    view,
  );
}

test("lays Why not?'s content out by the window's own width: two columns from 1400 px, one below, lines kept short", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The window is checked at desktop widths.');
  // 1740 and 1760 wide give a window just under and just past 1400 px: the switch itself, not only sizes far from it.
  for (const [width, height, columns] of [
    [1280, 800, 1],
    [1740, 990, 1],
    [1760, 990, 2],
    [1920, 1080, 2],
    [2560, 1440, 2],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    // Lakeview Supermarket's row, the one marked "Start here".
    await page
      .getByRole('table', { name: 'Orders' })
      .getByRole('row')
      .filter({ has: page.getByTestId('start-here') })
      .getByRole('button', { name: 'Why not?' })
      .click({ timeout: 30_000 });
    const dialog = page.getByRole('dialog', { name: /^Lakeview Supermarket · queue \d+ · Short$/ });
    await expect(dialog.getByTestId('evidence-inbound')).toBeVisible({ timeout: 30_000 });
    const frame = await page.evaluate(() => {
      const content = document.querySelector('.evidence-window-content')!;
      const [order, inbound] = [...content.querySelectorAll('.ev-column')].map((c) => c.getBoundingClientRect());
      const tables = [...content.querySelectorAll('table')].every((t) => {
        const column = (t.closest('.ev-column') ?? content).getBoundingClientRect();
        return t.getBoundingClientRect().width <= column.width + 1;
      });
      const grip = document.querySelector('.evidence-grip')!.getBoundingClientRect();
      return {
        content: content.clientWidth,
        beside: inbound.left >= order.right && inbound.top < order.bottom,
        tables,
        gripClear: grip.top >= content.getBoundingClientRect().bottom,
      };
    });
    const text = await page.evaluate(layoutOf, { blocks: '.ev-column', text: '.evidence-window-content' });
    expect(frame.beside, `two columns side by side in a ${frame.content} px window at ${width} px`).toBe(columns === 2);
    expect(frame.tables, `no table wider than its column at ${width} px`).toBe(true);
    expect(frame.gripClear, `the size grip below the content at ${width} px`).toBe(true);
    expect(text.line, `the window's longest line at ${width} px`).toBeLessThanOrEqual(114);
  }
});

test('uses a large screen for the workflow tasks list, each task across the whole list with its title on one line', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'A large screen is checked at desktop widths.');
  test.setTimeout(240_000);
  for (const [width, height] of [
    [1280, 800],
    [1440, 900],
    [1920, 1080],
    [2560, 1440],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(`${pagePath}#/tasks`);
    // The product raises the first workflow task a little after a first start.
    await expect(page.getByTestId('tasks-open').locator(':scope > li').first()).toBeVisible({ timeout: 150_000 });
    const list = await page.evaluate(() => {
      const view = document.querySelector('[data-testid="tasks-view"]')!.getBoundingClientRect();
      const rows = [...document.querySelectorAll('[data-testid="tasks-open"] > li')].map((li) => {
        const title = li.querySelector<HTMLElement>('.tasks-row-title')!;
        return {
          width: li.getBoundingClientRect().width,
          titleLines: Math.round(title.getBoundingClientRect().height / parseFloat(getComputedStyle(title).lineHeight)),
        };
      });
      return { sideways: document.documentElement.scrollWidth - window.innerWidth, view: view.width, rows };
    });
    expect(list.sideways, `no sideways scroll of the tasks list at ${width} px`).toBeLessThanOrEqual(0);
    for (const row of list.rows) {
      expect(row.width, `a task's row fills the list at ${width} px`).toBeGreaterThanOrEqual(list.view - 60);
      expect(row.titleLines, `a task's title on one line at ${width} px`).toBe(1);
    }
    if (width >= 1600) expect(list.view, `the tasks list at ${width} px`).toBeGreaterThanOrEqual(1300);
    expect(await footLeft(page, '[data-testid="tasks-view"]'), `the API link under the tasks list at ${width} px`).toBe(0);
  }
});

test("puts the dashboard's link and its sign-in sentence on one line under the figures, at 1280 and 2560 wide", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The strip is checked at desktop widths.');
  test.setTimeout(240_000);
  for (const [width, height] of [
    [1280, 800],
    [2560, 1440],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    // The workspace gives the product's dashboard address once the dashboard is built, a little after a first start.
    let address: string | null = null;
    await expect
      .poll(
        async () => {
          const answer = await page.request.get('api/v1/workspace');
          address = answer.ok() ? (((await answer.json()).links?.biDashboard as string | null) ?? null) : null;
          return address !== null;
        },
        { message: "the workspace gives the dashboard's address", timeout: 150_000, intervals: [5_000] },
      )
      .toBe(true);
    // Opened again, so the page draws the workspace as it now stands.
    await page.goto(pagePath);
    const link = page.getByTestId('open-bi-dashboard');
    await expect(link).toBeVisible({ timeout: 60_000 });
    const cell = await link.evaluate((a) => {
      // The sentence the link names as its description: on a local start it says the user and password are under Contest tasks.
      const sentence = document.getElementById(a.getAttribute('aria-describedby')!)!;
      const box = sentence.getBoundingClientRect();
      const tiles = [...document.querySelectorAll('.strip-tile')].map((t) => t.getBoundingClientRect());
      return {
        sentenceWidth: box.width,
        sentenceLines: Math.round(box.height / parseFloat(getComputedStyle(sentence).lineHeight)),
        sentenceBeside: box.left >= a.getBoundingClientRect().right,
        underTiles: tiles.every((t) => box.top >= t.bottom),
        sideways: document.documentElement.scrollWidth - window.innerWidth,
      };
    });
    expect(cell.sideways, `no sideways scroll at ${width} px`).toBeLessThanOrEqual(0);
    expect(cell.sentenceLines, `the sign-in sentence on one line at ${width} px`).toBe(1);
    expect(cell.sentenceBeside, `the sign-in sentence beside the link at ${width} px`).toBe(true);
    expect(cell.underTiles, `the dashboard's line under the figures at ${width} px`).toBe(true);
    expect(cell.sentenceWidth, `the sign-in sentence's width at ${width} px`).toBeGreaterThanOrEqual(300);
  }
});

test('shows each of the shortage view\'s blocks once around the switch to two columns', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The switch is checked at desktop widths.');
  const seen: string[][] = [];
  for (const width of [1560, 1600, 1640]) {
    await page.setViewportSize({ width, height: 900 });
    await openShortage(page);
    const headings = await page.evaluate(() =>
      [...document.querySelectorAll('.sh-paper :is(h2, h3, h4)')]
        .filter((h) => h.getClientRects().length > 0)
        .map((h) => h.textContent?.trim() ?? ''),
    );
    expect(new Set(headings).size, `no heading twice at ${width} px`).toBe(headings.length);
    seen.push([...headings].sort());
  }
  expect(seen[1], 'the same blocks at 1600 as at 1560').toEqual(seen[0]);
  expect(seen[2], 'the same blocks at 1640 as at 1600').toEqual(seen[1]);
});

// Text grows with a large screen: body text is 15 px at 1280 (as before), 16 px at 1920 and 17 px at 2560, the table's
// text grows with it, and the header's chips and the small muted lines are never under 13 px at 1920 and 2560. At
// 1280 the chips and the small lines keep their 12 px.
test('grows the text on a large screen and leaves 1280 as it was', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Text sizes are checked at desktop widths.');
  for (const [width, height, body] of [
    [1280, 800, 15],
    [1920, 1080, 16],
    [2560, 1440, 17],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await expect(page.getByTestId('board-all-dates')).toBeVisible({ timeout: 30_000 });
    await expect(page.getByTestId('header-rules').locator('.header-rule').first()).toBeVisible({ timeout: 30_000 });
    const sizes = await page.evaluate(() => {
      const px = (selector: string) => {
        const el = document.querySelector(selector);
        return el ? parseFloat(getComputedStyle(el).fontSize) : 0;
      };
      return {
        body: px('body'),
        cell: px('.app-board td'),
        chip: px('.header-rules > .header-rule'),
        allDates: px('[data-testid="board-all-dates"]'),
        taskFigure: px('.app-task-figure'),
      };
    });
    expect(sizes.body, `body text at ${width} px`).toBeCloseTo(body, 1);
    expect(sizes.cell, `the table's text at ${width} px`).toBeGreaterThanOrEqual(body * 0.96 - 0.01);
    if (width === 1280) {
      expect(sizes.chip, 'a chip at 1280 px').toBe(12);
      expect(sizes.allDates, 'the line of all dates at 1280 px').toBe(12);
    } else {
      for (const [name, size] of [
        ['a chip', sizes.chip],
        ['the line of all dates', sizes.allDates],
        ["a contest task's second line", sizes.taskFigure],
      ] as const)
        expect(size, `${name} at ${width} px`).toBeGreaterThanOrEqual(13);
    }
  }
});

const PHONES: [number, number][] = [
  [390, 844],
  [360, 640],
];

test('folds the header to one row on a phone, with the rest of it behind More', async ({ page }) => {
  for (const [width, height] of PHONES) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    const more = page.getByTestId('header-more');
    await expect(more).toBeVisible({ timeout: 30_000 });
    await expect(more).toHaveText('More');
    await expect(more).toHaveAttribute('aria-expanded', 'false');
    await expect(page.getByTestId('workflow-entry')).toBeVisible();
    await expect(page.getByTestId('header-rules')).toBeHidden();
    await expect(page.getByTestId('header-limits')).toBeHidden();
    const header = page.locator('header.app-header');
    const folded = await header.evaluate((h) => h.getBoundingClientRect().height);
    expect(folded, `the folded header's height at ${width} px`).toBeLessThanOrEqual(120);
    await more.click();
    await expect(more).toHaveAttribute('aria-expanded', 'true');
    await expect(page.getByTestId('header-rules').locator('.header-rule').first()).toBeVisible();
    await expect(page.getByRole('button', { name: 'Limits' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'How this was calculated' })).toBeVisible();
    await more.click();
    await expect(page.getByTestId('header-rules')).toBeHidden();
    expect(
      await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth),
      `no sideways scroll of the page at ${width} px`,
    ).toBeLessThanOrEqual(0);
  }
});

test('shows each order as a card on a phone, with nothing of it off to the side', async ({ page }) => {
  for (const [width, height] of PHONES) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    const row = page.getByTestId('order-row-93');
    await expect(row).toBeAttached({ timeout: 30_000 });
    await row.scrollIntoViewIfNeeded();
    await expect(row).toContainText('Lakeview Supermarket');
    await expect(row.getByRole('button', { name: 'Why not?' })).toBeVisible();
    const card = await row.evaluate((tr) => {
      const box = tr.getBoundingClientRect();
      const cells = [...tr.querySelectorAll('td')].filter((td) => td.getBoundingClientRect().width > 0);
      const scroller = tr.closest('.app-scroll');
      return {
        left: box.left,
        right: box.right,
        outside: cells
          .filter((td) => td.getBoundingClientRect().left < box.left - 1 || td.getBoundingClientRect().right > box.right + 1)
          .map((td) => td.className),
        named: [...tr.querySelectorAll('td[data-label]')].map((td) => [
          td.getAttribute('data-label'),
          getComputedStyle(td, '::before').content !== 'none',
        ]),
        boxScrolls: scroller ? scroller.scrollWidth - scroller.clientWidth : null,
        pageScrolls: document.documentElement.scrollWidth - window.innerWidth,
      };
    });
    expect(card.left, `the card's left edge at ${width} px`).toBeGreaterThanOrEqual(0);
    expect(card.right, `the card's right edge at ${width} px`).toBeLessThanOrEqual(width);
    expect(card.outside, `no fact of the card outside it at ${width} px`).toEqual([]);
    expect(card.named, `each fact under its column's name at ${width} px`).toEqual([
      ['Queue', true],
      ['Baskets', true],
      ['Committed ship date', true],
      ['Blocking ingredient', true],
      ['Next action', true],
    ]);
    expect(card.boxScrolls, `the orders do not scroll sideways at ${width} px`).toBeLessThanOrEqual(1);
    expect(card.pageScrolls, `no sideways scroll of the page at ${width} px`).toBeLessThanOrEqual(0);
    await expect(page.getByRole('region', { name: 'Orders' }).getByTestId('scroll-cue')).toHaveCount(0);
  }
});

test('lets the whole release review scroll on a phone or a short screen, with both buttons whole in view', async ({
  page,
}) => {
  for (const [width, height] of [
    [390, 664],
    [360, 640],
    [844, 390],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await page.getByTestId('review-today').click();
    const review = page.getByTestId('release-preview');
    const approve = review.getByTestId('release-approve');
    await expect(approve).toBeVisible({ timeout: 30_000 });
    await expect(approve, `the Release button whole in view at ${width} by ${height}`).toBeInViewport({ ratio: 1 });
    await expect(review.getByTestId('release-discard')).toBeInViewport({ ratio: 1 });
    await expect(review.getByTestId('release-review-pinned')).toHaveText(
      /^Releasing reserves stock for these \d+ orders\.$/,
    );
    const scroll = review.getByTestId('release-review-scroll');
    const sizes = await scroll.evaluate((el) => ({ shown: el.clientHeight, all: el.scrollHeight }));
    expect(sizes.shown, `the scrolling part of the review at ${width} by ${height}`).toBeGreaterThanOrEqual(height * 0.45);
    // Its last list can be brought into view, and the buttons stay where they were.
    await review.getByTestId('release-review-orders').scrollIntoViewIfNeeded();
    await expect(review.getByTestId('release-review-orders')).toBeInViewport();
    await expect(approve).toBeInViewport({ ratio: 1 });
    await review.getByTestId('release-discard').click();
    await expect(review).toBeHidden();
  }
});

// The release review's ingredient table ends with its total as a row of the same table: the word "Total" under the
// ingredients and each figure under its own column, on one line like the rows above it, at 1280 by 720, 1280 by 800,
// 1920 by 1080 and 390 by 844, for today's orders and (where the board's tick boxes are in view) for one ticked order.
// It only opens the review and closes it again.
async function totalRow(page: Page) {
  const review = page.getByTestId('release-preview');
  await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 30_000 });
  const total = review.getByTestId('release-review-parts-total');
  await total.scrollIntoViewIfNeeded();
  return total.evaluate((row) => {
    const table = row.closest('table')!;
    const head = [...table.querySelectorAll('thead tr > *')];
    const rows = [...table.querySelectorAll('tbody tr')];
    const cells = [...row.children];
    const box = (e: Element) => e.getBoundingClientRect();
    const near = (a: number, b: number) => Math.abs(a - b) < 1.5;
    return {
      display: getComputedStyle(row).display,
      last: rows.at(-1) === row,
      cells: cells.length,
      columns: head.length,
      underColumns: cells.every((c, i) => !!head[i] && near(box(c).left, box(head[i]).left) && near(box(c).right, box(head[i]).right)),
      oneLine: cells.every((c) => near(box(c).top, box(cells[0]).top) && near(box(c).bottom, box(cells[0]).bottom)),
      height: box(row).height,
      rowHeight: box(rows[0]).height,
    };
  });
}

test("keeps the release review's total a row of its table, each figure under its column", async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  for (const [width, height] of [
    [1280, 720],
    [1280, 800],
    [1920, 1080],
    [390, 844],
  ]) {
    await page.setViewportSize({ width, height });
    const orders: [string, () => Promise<void>][] = [["today's", () => page.getByTestId('review-today').click()]];
    if (testInfo.project.name !== 'phone' && width >= 1280)
      orders.push([
        'one ticked',
        async () => {
          // The ready orders from queue position 1 stand folded on the Due now tab: "Show them" opens them first.
          const orders = page.getByRole('region', { name: 'Orders' });
          await orders.getByRole('button', { name: 'Show them' }).first().click();
          await orders.getByTestId('select-order-1').check();
          await page.getByTestId('preview-selected').click();
        },
      ]);
    for (const [which, open] of orders) {
      await page.goto(pagePath);
      await expect(page.getByTestId('review-today')).toBeEnabled({ timeout: 30_000 });
      await open();
      const row = await totalRow(page);
      const at = `for ${which} orders at ${width} by ${height}`;
      expect(row.display, `the total is drawn as a table's row ${at}`).toBe('table-row');
      expect(row.last, `the total is the table's last row ${at}`).toBe(true);
      expect(row.cells, `the total has one cell per column ${at}`).toBe(row.columns);
      expect(row.underColumns, `each of the total's figures is under its column ${at}`).toBe(true);
      expect(row.oneLine, `the total's figures stand on one line ${at}`).toBe(true);
      expect(row.height, `the total row is no taller than two rows ${at}`).toBeLessThan(row.rowHeight * 2);
      await page.getByTestId('release-preview').getByTestId('release-discard').click();
      await expect(page.getByTestId('release-preview')).toBeHidden();
    }
  }
});

test("gives what is pressed on the board a finger's height on a touch screen", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'Sizes for a finger are checked where the main pointer is one.');
  await page.goto(pagePath);
  await expect(page.getByTestId('order-row-93')).toBeAttached({ timeout: 30_000 });
  // On a phone the run of ready orders opens folded from its first card: "Show them" is measured as it stands, then
  // pressed, so that the first order's tick box is there to measure.
  const showThem = page.locator('.board-fold button').first();
  await expect(showThem).toBeVisible();
  const showThemHeight = Math.round((await showThem.boundingBox())!.height);
  await showThem.tap();
  await expect(page.getByTestId('select-order-1')).toBeAttached();
  const heights: Record<string, number | null> = await page.evaluate(() => {
    const pressed: Record<string, Element | null | undefined> = {
      More: document.querySelector('[data-testid="header-more"]'),
      Workflow: document.querySelector('[data-testid="workflow-entry"]'),
      'See the shortage': document.querySelector('[data-testid="shortage-list-link"]'),
      "Review today's release": document.querySelector('[data-testid="review-today"]'),
      'the Due now tab': document.querySelector('[data-testid="board-tab-due_now"]'),
      'the search by store': document.querySelector('[data-testid="board-search"]'),
      'the filter by state': document.querySelector('[data-testid="board-state-filter"]'),
      'Why not?': document.querySelector('[data-testid="why-not-93"]'),
      "a store's name": document.querySelector('[data-testid="order-row-93"] .board-store-name'),
      'a tick box': document.querySelector('[data-testid="select-order-1"]')?.closest('label'),
      'a contest task': document.querySelector('[data-testid="contest-task-next-lot"]'),
    };
    return Object.fromEntries(
      Object.entries(pressed).map(([name, el]) => [name, el ? Math.round(el.getBoundingClientRect().height) : null]),
    );
  });
  heights['Show them'] = showThemHeight;
  for (const [name, height] of Object.entries(heights))
    expect(height, `${name} is at least 44 px high`).toBeGreaterThanOrEqual(44);
});

// The release review scrolls by keys. Beside each other its two lists are a region named for what it holds, which Tab
// reaches from the dialog's title before any control inside it, and End then brings the ingredient table's Total row
// into view, without a pointer. On a phone the whole review scrolls as one page with its title inside, so the keys
// scroll it from the title on: Page Down, a screen at a time, stops once with the Total row whole in view (more of the
// review follows it than a phone's screen holds, so End shows the end, not the Total), and End then takes the review
// to its last line. It only opens the review and closes it again.
test('lets the keyboard scroll the release review, its lists reached by Tab and scrolled by End', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  const sizes = testInfo.project.name === 'phone' ? [[390, 664]] : [[1280, 800], [1280, 720], [1920, 1080]];
  for (const [width, height] of sizes) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await expect(page.getByTestId('review-today')).toBeEnabled({ timeout: 30_000 });
    await page.getByTestId('review-today').click();
    const review = page.getByTestId('release-preview');
    await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 30_000 });
    const title = review.getByRole('heading', { name: 'Release review' });
    await title.focus();
    const onePage = review.getByTestId('release-review-scroll');
    let area = onePage;
    if ((await onePage.count()) === 0) {
      area = review.getByRole('region', { name: 'What will be reserved, by ingredient and by order', exact: true });
      await expect(area, `the lists' region at ${width} by ${height}`).toHaveAttribute('tabindex', '0');
      const showAll = review.getByTestId('release-review-show-all');
      let reached = false;
      for (let i = 0; i < 25 && !reached; i++) {
        await page.keyboard.press('Tab');
        reached = await area.evaluate((el) => el === document.activeElement);
        if (!reached) expect(await showAll.evaluate((el) => el === document.activeElement), 'the region before "Show all"').toBe(false);
      }
      expect(reached, `Tab reaches the lists' region at ${width} by ${height}`).toBe(true);
    }
    const total = review.getByTestId('release-review-parts-total');
    const before = await area.evaluate((el) => el.scrollTop);
    const scrolls = await area.evaluate((el) => el.scrollHeight > el.clientHeight + 1);
    if (area === onePage) {
      // A key's scroll may glide: each press is read once the review has stood still for 150 ms.
      const settled = () =>
        area.evaluate(
          (el) =>
            new Promise<number>((done) => {
              let last = el.scrollTop;
              const tick = () =>
                setTimeout(() => (el.scrollTop === last ? done(last) : ((last = el.scrollTop), tick())), 150);
              tick();
            }),
        );
      // The presses stop once the release review is at its end: one whose Total row never stands whole then fails
      // on that, not on a last press that has nowhere to go.
      let seen = false;
      let atEnd = false;
      for (let i = 0; i < 10 && !seen && !atEnd; i++) {
        const from = await settled();
        await page.keyboard.press('PageDown');
        await expect
          .poll(() => area.evaluate((el) => el.scrollTop), { message: `Page Down scrolls the review at ${width} by ${height}` })
          .toBeGreaterThan(from);
        await settled();
        seen = await total.evaluate((row) => {
          const r = row.getBoundingClientRect();
          const a = row.closest('[data-testid="release-review-scroll"]')!.getBoundingClientRect();
          return r.top >= a.top && r.bottom <= a.bottom;
        });
        atEnd = await area.evaluate((el) => el.scrollTop + el.clientHeight >= el.scrollHeight - 1);
      }
      expect(seen, `Page Down stops with the Total row whole in view at ${width} by ${height}`).toBe(true);
      await page.keyboard.press('End');
      await settled();
      const left = await area.evaluate((el) => el.scrollHeight - el.clientHeight - el.scrollTop);
      expect(left, `End takes the review to its last line at ${width} by ${height}`).toBeLessThanOrEqual(1);
      await review.getByTestId('release-discard').click();
      await expect(review).toBeHidden();
      continue;
    }
    await page.keyboard.press('End');
    if (scrolls) {
      await expect
        .poll(() => area.evaluate((el) => el.scrollTop), { message: `End scrolls the review at ${width} by ${height}` })
        .toBeGreaterThan(before);
    }
    await expect(total, `the Total row in view after End at ${width} by ${height}`).toBeInViewport();
    await review.getByTestId('release-discard').click();
    await expect(review).toBeHidden();
  }
});

// The shortage view leads with what to do: at 1280, 1920 and 2560 wide the option cards stand directly under the tiles
// (at 1280 before the shortage's figures), "Recommended by the rules" is whole on its card, every figure of the tiles
// keeps its words on one line ("net +103" never broken), the status chips of the shipments' table take at most three
// lines, and "+6 more" under the picture is never clipped. The marked row's status keeps 4.5:1 against its fill, light and dark.
test('puts the options directly under the tiles and keeps their words whole, at 1280, 1920 and 2560 wide', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The wide layouts are checked at desktop widths.');
  test.setTimeout(180_000);
  for (const [width, height] of [
    [1280, 800],
    [1920, 1080],
    [2560, 1440],
  ]) {
    for (const scheme of ['light', 'dark'] as const) {
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize({ width, height });
      await openShortage(page);
      await expect(page.getByTestId('option-cards')).toBeVisible({ timeout: 60_000 });
      await expect(page.getByTestId('shortage-result')).toBeVisible({ timeout: 60_000 });
      const m = await page.evaluate(() => {
        const box = (s: string) => document.querySelector(s)!.getBoundingClientRect();
        const lines = (el: Element) => {
          const h = el.getBoundingClientRect().height;
          const lh = parseFloat(getComputedStyle(el).lineHeight);
          return Math.round(h / lh);
        };
        const luminance = (rgb: string) => {
          const [r, g, b] = (rgb.match(/[\d.]+/g) ?? []).slice(0, 3).map((v) => {
            const c = Number(v) / 255;
            return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
          });
          return 0.2126 * r + 0.7152 * g + 0.0722 * b;
        };
        const badge = document.querySelector('tr[data-suggested] .sh-status .mantine-Badge-root');
        const label = badge?.querySelector('.mantine-Badge-label') ?? badge;
        const [a, b] = badge
          ? [luminance(getComputedStyle(label!).color), luminance(getComputedStyle(badge).backgroundColor)]
          : [1, 1];
        return {
          gap: box('[data-testid="option-cards"]').top - box('[data-testid="shortage-result"]').bottom,
          beforeFigures:
            box('[data-testid="option-cards"]').top < box('[data-testid="fold-figures"]').top,
          picks: [...document.querySelectorAll('.sh-option .mantine-Badge-label')].map(
            (l) => l.scrollWidth <= l.clientWidth + 0.5,
          ),
          parts: [...document.querySelectorAll('[data-testid="shortage-result"] .cmp-fig')].map((p) => p.getClientRects().length),
          pills: [...document.querySelectorAll('.sh-inbound .sh-status .mantine-Badge-label')].map(lines),
          // "+6 more": neither the button nor a box inside it clips its words.
          moreClipped: (() => {
            const more = document.querySelector('.sh-shipment-chips > button:last-child');
            if (!more) return false;
            return [more, ...more.querySelectorAll('span')].some(
              (e) => getComputedStyle(e).overflowX !== 'visible' && e.scrollWidth > e.clientWidth + 0.5,
            );
          })(),
          contrast: badge ? (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05) : null,
        };
      });
      const at = `at ${width} px, ${scheme}`;
      expect(m.gap, `the options directly under the tiles ${at}`).toBeLessThanOrEqual(80);
      if (width === 1280) expect(m.beforeFigures, `the options before the figures ${at}`).toBe(true);
      expect(m.picks.length, `a card marked by the rules ${at}`).toBeGreaterThan(0);
      expect(m.picks.every(Boolean), `"Recommended by the rules" whole ${at}`).toBe(true);
      expect(m.parts.length).toBeGreaterThan(0);
      expect(m.parts.every((n) => n === 1), `each figure of the tiles on one line with its words ${at}`).toBe(true);
      expect(Math.max(...m.pills), `the status chips on at most three lines ${at}`).toBeLessThanOrEqual(3);
      expect(m.moreClipped, `"+N more" whole ${at}`).toBe(false);
      if (m.contrast !== null)
        expect(m.contrast, `the marked row's status against its fill ${at}`).toBeGreaterThanOrEqual(4.5);
    }
  }
});

// On a phone "Why not?"'s ingredients are cards: the result of each stands in the sheet, never behind a sideways
// scroll, at 390 by 844 and 360 by 640.
test("keeps each ingredient's result in Why not?'s sheet on a phone", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The sheet is checked on a phone.');
  for (const [width, height] of [
    [390, 844],
    [360, 640],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await page.getByTestId('why-not-93').click({ timeout: 30_000 });
    const content = page.locator('.evidence-window-content');
    await expect(content.locator('.ev-parts')).toBeAttached({ timeout: 30_000 });
    const m = await content.evaluate((el) => {
      const c = el.getBoundingClientRect();
      const cells = [...el.querySelectorAll('.ev-parts .ev-part-result')].map((td) => td.getBoundingClientRect());
      return {
        sideways: el.scrollWidth - el.clientWidth,
        results: cells.length,
        inside: cells.every((r) => r.width > 0 && r.left >= c.left - 1 && r.right <= c.right + 1),
      };
    });
    expect(m.results, `an ingredient's result at ${width} px`).toBeGreaterThan(0);
    expect(m.inside, `every result inside the sheet at ${width} px`).toBe(true);
    expect(m.sideways, `no sideways scroll in the sheet at ${width} px`).toBeLessThanOrEqual(0);
  }
});

// On a phone (390 by 844 and 360 by 640) the list of late deliveries draws each supplier as a block of named lines,
// nothing of it behind a sideways scroll and no line saying to scroll sideways; at 1280 by 800 it stays a table of six
// columns under their names, as "Why not?"'s ingredients do, so the phone's blocks never reach a desk.
test("keeps each supplier's figures in the late deliveries list on a phone", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The list is checked on a phone here.');
  for (const [width, height] of [
    [390, 844],
    [360, 640],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(`${pagePath}#/suppliers`);
    const dialog = page.getByRole('dialog', { name: 'Late deliveries by supplier' });
    await expect(dialog.getByRole('table')).toBeVisible({ timeout: 90_000 });
    const m = await dialog.evaluate((el) => {
      const boxes = [el, ...el.querySelectorAll('*')].filter(
        (b) => b.scrollWidth > b.clientWidth + 1 && /auto|scroll/.test(getComputedStyle(b).overflowX),
      );
      const cells = [...el.querySelectorAll('tbody td[data-label]')].map((td) => td.getBoundingClientRect());
      return {
        sideways: boxes.length,
        page: document.documentElement.scrollWidth - window.innerWidth,
        cells: cells.length,
        inside: cells.every((r) => r.right <= window.innerWidth + 0.5 && r.left >= -0.5),
      };
    });
    expect(m.sideways, `boxes that scroll sideways in the list at ${width} px`).toBe(0);
    expect(m.page, `the page's sideways scroll at ${width} px`).toBeLessThanOrEqual(0);
    expect(m.cells, `named figures at ${width} px`).toBeGreaterThan(0);
    expect(m.inside, `every figure on the screen at ${width} px`).toBe(true);
    await expect(dialog.getByTestId('scroll-cue')).toHaveCount(0);
  }
});

test('keeps the late deliveries list and Why not?\'s ingredients as tables at 1280 by 800', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The tables are checked at 1280 by 800 here.');
  await page.goto(`${pagePath}#/suppliers`);
  const dialog = page.getByRole('dialog', { name: 'Late deliveries by supplier' });
  const table = dialog.getByRole('table');
  await expect(table).toBeVisible({ timeout: 90_000 });
  const look = (sel: string) =>
    page.locator(sel).first().evaluate((t) => ({
      table: getComputedStyle(t).display,
      head: t.querySelector('thead')!.getBoundingClientRect().height > 0,
      cells: [...t.querySelectorAll('tbody td')].map((td) => getComputedStyle(td).display),
    }));
  const list = await look('.sl-table');
  expect(list.table).toBe('table');
  expect(list.head, 'the column names show').toBe(true);
  expect(new Set(list.cells)).toEqual(new Set(['table-cell']));
  await page.goto(pagePath);
  await page.getByTestId('why-not-93').click({ timeout: 30_000 });
  await expect(page.locator('.evidence-window-content .ev-parts')).toBeVisible({ timeout: 30_000 });
  const parts = await look('.evidence-window-content .ev-parts');
  expect(parts.table).toBe('table');
  expect(new Set(parts.cells)).toEqual(new Set(['table-cell']));
});

// The option cards compare at a glance: every card the rules produce has a line "Gains:" and a line "Costs:", and across
// the row of cards each of the two lines starts at the same height, however long the names above them; "Recommended by
// the rules" stays whole on its card. At 1280, 1600 (where the view first stands in two columns, its narrowest cards),
// 1920 and 2560 wide, light and dark; on a phone the cards stand one under the other, as before, each with both lines.
test("lines up the option cards' gains and costs and keeps the rules' pick whole", async ({ page }, testInfo) => {
  test.setTimeout(180_000);
  const sizes =
    testInfo.project.name === 'phone'
      ? [[390, 844]]
      : [
          [1280, 800],
          [1600, 900],
          [1920, 1080],
          [2560, 1440],
        ];
  for (const [width, height] of sizes) {
    for (const scheme of ['light', 'dark'] as const) {
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize({ width, height });
      await openShortage(page);
      await expect(page.getByTestId('option-cards')).toBeVisible({ timeout: 60_000 });
      await expect(page.locator('[data-testid^="option-costs-"]').first()).toBeVisible({ timeout: 60_000 });
      const m = await page.evaluate(() => {
        const items = [...document.querySelectorAll('[data-testid="option-cards"] > [data-testid^="option-"]')];
        const top = (el: Element | null) => (el ? Math.round(el.getBoundingClientRect().top) : null);
        return {
          cards: items.map((item) => ({
            left: Math.round(item.getBoundingClientRect().left),
            gains: top(item.querySelector('[data-testid^="option-gains-"]')),
            costs: top(item.querySelector('[data-testid^="option-costs-"]')),
          })),
          picks: [...document.querySelectorAll('.sh-option .mantine-Badge-label')].map(
            (l) => l.textContent !== '' && l.scrollWidth <= l.clientWidth + 0.5,
          ),
        };
      });
      const at = `at ${width} px, ${scheme}`;
      expect(m.cards.length, `three option cards ${at}`).toBe(3);
      for (const c of m.cards) {
        expect(c.gains, `a "Gains:" line on every card ${at}`).not.toBeNull();
        expect(c.costs, `a "Costs:" line under it ${at}`).toBeGreaterThan(c.gains!);
      }
      if (testInfo.project.name === 'phone') {
        expect(new Set(m.cards.map((c) => c.left)).size, `the cards one under the other ${at}`).toBe(1);
      } else {
        expect(new Set(m.cards.map((c) => c.left)).size, `the cards side by side ${at}`).toBe(3);
        expect(new Set(m.cards.map((c) => c.gains)).size, `every "Gains:" at one height ${at}`).toBe(1);
        expect(new Set(m.cards.map((c) => c.costs)).size, `every "Costs:" at one height ${at}`).toBe(1);
      }
      expect(m.picks.length, `a card marked by the rules ${at}`).toBeGreaterThan(0);
      expect(m.picks.every(Boolean), `"Recommended by the rules" whole ${at}`).toBe(true);
    }
  }
});

// The board's lines on its first screen and in its strip.

// On a phone (390 by 844) the board's table stays still from the moment the shortage's line is drawn while that line
// takes its action and the line under it its figures: the line never drops to its first sentence alone on the way.
test("keeps the board's table still on a phone while the shortage's lines arrive", async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phone size is opened here, from the desktop project.');
  test.setTimeout(300_000);
  const context = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 } });
  const page = await context.newPage();
  await page.addInitScript(() => {
    const tops: number[] = [];
    const lines: string[] = [];
    Object.assign(window, { boardTops: tops, boardLines: lines });
    const tick = () => {
      const table = document.querySelector('.app-orders table');
      const card = document.querySelector('.app-shortages');
      const line = document.querySelector('[data-testid^="shortage-line-"]');
      // From the moment the shortage's line is drawn: what comes before it is the board's own first paint.
      if (table && card && line) {
        const top = Math.round(table.getBoundingClientRect().top - card.getBoundingClientRect().top);
        if (tops[tops.length - 1] !== top) tops.push(top);
      }
      const text = line?.textContent ?? '';
      if (text && lines[lines.length - 1] !== text) lines.push(text);
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  await page.goto(pagePath);
  const shortages = page.getByRole('region', { name: 'Shortages' });
  await expect(shortages.locator('[data-testid^="shortage-line-"]').first()).toBeVisible({ timeout: 60_000 });
  await expect
    .poll(
      async () => {
        const line = shortages.locator('[data-testid^="shortage-line-"]').first();
        const trade = shortages.locator('[data-testid^="shortage-trade-"]').first();
        const text = (await line.textContent()) ?? '';
        if (/(Checking|Analysing)\.$/.test(text)) return 'checking';
        if ((await line.getAttribute('data-action')) === 'waiting') return 'line waiting';
        if ((await trade.count()) && (await trade.getAttribute('data-state')) === 'waiting') return 'trade waiting';
        return 'settled';
      },
      { message: "the shortage's lines settled at 390 by 844", timeout: 240_000, intervals: [1_000] },
    )
    .toBe('settled');
  await page.waitForTimeout(1_000);
  const { tops, lines } = await page.evaluate(() => {
    const w = window as unknown as { boardTops: number[]; boardLines: string[] };
    return { tops: w.boardTops, lines: w.boardLines };
  });
  testInfo.annotations.push({ type: "the shortage's line, in order", description: lines.join(' | ') });
  await context.close();
  expect(Math.max(...tops) - Math.min(...tops), `the table's top under the first card at 390 by 844: ${tops.join(', ')}`).toBeLessThanOrEqual(1);
});

// The suppliers' tile under the board keeps its small line on one line at 1280, 1366, 1536 and 1920 wide: the most
// often late supplier with both of its figures where that fits, else the share late out of ten.
test("keeps the suppliers' tile's small line on one line at 1280, 1366, 1536 and 1920 wide", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The strip at desktop widths.');
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
    [1920, 1080],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    const note = page.getByTestId('tile-supplier_on_time-late-in-ten');
    await expect(note).toHaveText(/\S/, { timeout: 60_000 });
    const m = await note.evaluate((el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      return { lines: new Set(Array.from(range.getClientRects(), (r) => Math.round(r.top))).size, text: el.textContent };
    });
    testInfo.annotations.push({ type: `the tile's small line at ${width} wide`, description: m.text ?? '' });
    expect(m.lines, `the tile's small line on one line at ${width} by ${height}: "${m.text}"`).toBe(1);
  }
});

// The due boxes' captions say "open baskets" without making a box taller than "baskets" alone would, at 1280, 1366,
// 1536 and 1920 wide: where the word would add a line, the caption keeps "baskets".
test('keeps each due box as high as its caption without "open" would make it', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The due boxes at desktop widths.');
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
    [1920, 1080],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath);
    await expect(page.locator('.board-card-baskets').first()).toHaveText(/\d (open )?baskets?$/, { timeout: 60_000 });
    const boxes = await page.evaluate(() =>
      [...document.querySelectorAll<HTMLElement>('.board-card-states')].map((el) => {
        const plain = el.cloneNode(true) as HTMLElement;
        plain.style.cssText = `position:absolute;visibility:hidden;left:0;top:0;width:${el.getBoundingClientRect().width}px`;
        const baskets = plain.querySelector('.board-card-baskets');
        if (baskets) baskets.textContent = (baskets.textContent ?? '').replace(' open ', ' ');
        el.parentElement!.appendChild(plain);
        const without = plain.getBoundingClientRect().height;
        plain.remove();
        return { text: el.textContent, shown: el.getBoundingClientRect().height, without };
      }),
    );
    testInfo.annotations.push({ type: `the due boxes' captions at ${width} wide`, description: boxes.map((b) => b.text).join(' | ') });
    for (const b of boxes)
      expect(b.shown, `"${b.text}" at ${width} by ${height}: as high as without "open"`).toBeLessThanOrEqual(b.without + 0.5);
    expect(boxes.some((b) => / open baskets?$/.test(b.text ?? '')), `"open baskets" on a box at ${width} wide`).toBe(true);
  }
});

// Why this order?: the button under the late shipment's figures and the order it opens under the tiles.
test('keeps Why this order? and the order it opens inside the column', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  const sizes: [number, number][] = testInfo.project.name === 'phone' ? [[390, 844]] : [[1280, 800], [1920, 1080]];
  for (const [width, height] of sizes) {
    for (const scheme of ['light', 'dark'] as const) {
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize({ width, height });
      await openShortage(page);
      const button = page.getByRole('button', { name: /^Why this order\?/ }).first();
      await expect(button).toBeVisible({ timeout: 60_000 });
      await button.click();
      const panel = page.getByTestId('show-one');
      await expect(panel.getByTestId('show-one-after')).toBeVisible({ timeout: 120_000 });
      // On a phone the row's buttons stand under its other figures, reaching left out of their cell, so there they are
      // held inside the row.
      const phone = testInfo.project.name === 'phone';
      const m = await page.evaluate((phone) => {
        const r = (s: string) => document.querySelector(s)!.getBoundingClientRect();
        const result = r('[data-testid="shortage-result"]');
        const one = r('[data-testid="show-one"]');
        const opener = document.querySelector('[aria-controls][aria-expanded="true"]')!;
        const tile = opener.closest(phone ? 'tr' : 'td')!.getBoundingClientRect();
        const b = opener.getBoundingClientRect();
        return {
          inside: one.left >= result.left - 0.5 && one.right <= result.right + 0.5,
          below: one.top >= tile.bottom,
          buttonInTile: b.left >= tile.left && b.right <= tile.right && b.bottom <= tile.bottom,
          overflow: document.documentElement.scrollWidth - window.innerWidth,
        };
      }, phone);
      const at = `at ${width} px, ${scheme}`;
      expect(m.inside, `the order inside the column ${at}`).toBe(true);
      expect(m.below, `the order under the tiles ${at}`).toBe(true);
      expect(m.buttonInTile, `Why this order? inside its ${phone ? 'row' : 'cell'} ${at}`).toBe(true);
      expect(m.overflow, `no sideways scroll ${at}`).toBeLessThanOrEqual(0);
    }
  }
});

// The boundary under the tiles and its link to 119 and 120.
// At 1280 by 800, 1366 by 768 and 1536 by 864, light and dark, the boundary line under the tiles stays one line, and
// "Compare 119 and 120 packs" brings the stop at the first loss and the figures it leads to whole into view, under the
// page's header.
test('keeps the boundary on one line and lands its link with the first loss and the figures in view', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Measured at desk sizes.');
  test.setTimeout(240_000);
  await page.goto(`./#/shortages/${episodeId}`);
  const boundary = page.getByTestId('packs-boundary');
  await expect(boundary).toBeVisible({ timeout: 200_000 });
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    for (const scheme of ['light', 'dark'] as const) {
      await page.setViewportSize({ width, height });
      await page.emulateMedia({ colorScheme: scheme });
      await page.evaluate(() => window.scrollTo(0, 0));
      const at = `at ${width} by ${height}, ${scheme}`;
      const lines = await boundary.evaluate((p) =>
        Math.round(p.getBoundingClientRect().height / parseFloat(getComputedStyle(p).lineHeight)),
      );
      expect(lines, `the boundary on one line ${at}`).toBe(1);
      await boundary.getByRole('button', { name: /^Compare \d+ and \d+ packs$/ }).click();
      const loss = page.getByTestId('packs-stop-loss');
      await expect(loss).toBeFocused();
      await expect(loss, `the first loss in view ${at}`).toBeInViewport({ ratio: 1 });
      await expect(page.getByTestId('packs-figures'), `the figures in view ${at}`).toBeInViewport({ ratio: 1 });
      const header = await page.evaluate(() => document.querySelector('header')?.getBoundingClientRect().bottom ?? 0);
      expect((await page.getByTestId('packs-heading').boundingBox())!.y, `under the header ${at}`).toBeGreaterThanOrEqual(header - 1);
    }
  }
});

// The header's second line with larger text, from 900 px to the page's own 1,280: one row in one of its three forms, or
// the line on a row of its own and the controls under it, never past the bar's edge or over itself.
test("keeps the header's second line inside the bar with larger text, as one row or wrapped under its line", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Measured at desk sizes in Chromium.');
  test.setTimeout(180_000);
  const whole = 'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.';
  const forms = [whole, 'Demonstration on sample data. Reset puts it all back.', 'Demonstration on sample data.'];
  // The text as a reader who asks the browser for larger text has it: the root's size at 150%.
  await page.addInitScript(() => {
    document.addEventListener('DOMContentLoaded', () => {
      const style = document.createElement('style');
      style.textContent = 'html { font-size: 150% !important; }';
      document.head.append(style);
    });
  });
  // 1,280 px too: the page's own width, where with larger text the Release box's review button is the widest thing on
  // the page and must wrap inside its box.
  for (const width of [920, 960, 1000, 1280]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(pagePath);
    await expect(page.getByTestId('header-reset')).toBeVisible({ timeout: 30_000 });
    await expect(page.getByTestId('header-practice')).toHaveText(whole);
    const row = await page.evaluate(async () => {
      await document.fonts.ready;
      // Two frames, so the row has been measured and drawn again in the form it has room for.
      await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
      const bar = document.querySelector<HTMLElement>('[data-testid="header-limits"]')!;
      const line = bar.querySelector<HTMLElement>('[data-testid="header-practice"]')!;
      const sentences = [...line.querySelectorAll<HTMLElement>('[data-sentence]')].filter(
        (el) => getComputedStyle(el).visibility !== 'hidden',
      );
      const controls = [
        bar.querySelector('[data-testid="header-limits-control"]')!,
        ...bar.querySelectorAll('.header-scheme'),
        ...bar.querySelectorAll('.header-workspace > *'),
      ];
      // Every box drawn on the row: each line of each sentence shown, and each control.
      const boxes = [
        ...sentences.flatMap((el, i) => [...el.getClientRects()].map((box) => ({ name: `sentence ${i + 1}`, box }))),
        ...controls.map((el) => ({
          name: el.getAttribute('data-testid') ?? el.querySelector('[data-testid]')?.getAttribute('data-testid') ?? el.className,
          box: el.getBoundingClientRect(),
        })),
      ].filter((drawn) => drawn.box.width > 0 && drawn.box.height > 0);
      const over: string[] = [];
      for (let i = 0; i < boxes.length; i += 1)
        for (let j = i + 1; j < boxes.length; j += 1) {
          const [a, b] = [boxes[i].box, boxes[j].box];
          if (Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1 && Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 1)
            over.push(`${boxes[i].name} over ${boxes[j].name}`);
        }
      const limits = bar.querySelector('[data-testid="header-limits-control"]')!.getBoundingClientRect();
      const lineBox = line.getBoundingClientRect();
      const top = Math.max(...boxes.map((drawn) => drawn.box.top));
      const bottom = Math.min(...boxes.map((drawn) => drawn.box.bottom));
      return {
        wrapped: bar.hasAttribute('data-practice-wrap'),
        words: sentences.map((el) => el.textContent).join(''),
        over,
        // The line's words all drawn: no sentence shown runs past the line's end, where the line would cut it off.
        cut: Math.max(0, ...sentences.flatMap((el) => [...el.getClientRects()].map((box) => box.right))) - lineBox.right,
        shared: bottom - top,
        controlsUnder: limits.top - lineBox.bottom,
        right: Math.max(...boxes.map((drawn) => drawn.box.right)) - bar.getBoundingClientRect().right,
        barRight: bar.getBoundingClientRect().right - window.innerWidth,
        sideways: document.documentElement.scrollWidth - window.innerWidth,
      };
    });
    const at = `at ${width} px with the text at 150%`;
    expect(row.over, `no two items of the second line overlap ${at}`).toEqual([]);
    expect(row.right, `nothing of the second line past its right end ${at}`).toBeLessThanOrEqual(0);
    expect(row.barRight, `the second line inside the window ${at}`).toBeLessThanOrEqual(0);
    expect(row.sideways, `no sideways scroll of the page ${at}`).toBeLessThanOrEqual(0);
    expect(row.cut, `no word of the practice line cut off ${at}`).toBeLessThanOrEqual(1);
    if (row.wrapped) {
      expect(row.words, `the whole line on its own row ${at}`).toBe(whole);
      expect(row.controlsUnder, `"Limits" under the line ${at}`).toBeGreaterThanOrEqual(-1);
    } else {
      expect(forms, `the practice line ${at} is one of its three forms`).toContain(row.words);
      expect(row.shared, `the practice line and the controls on one row ${at}`).toBeGreaterThan(8);
    }
  }
});

test("fades the release review's lists where they pass under its foot, and ends them with room for the fade", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'On a phone the whole review scrolls as one page.');
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(pagePath);
  await page.getByTestId('review-today').click();
  const review = page.getByTestId('release-preview');
  await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 30_000 });
  const lists = review.locator('.release-review-body');
  const look = await lists.evaluate((el) => {
    const style = getComputedStyle(el);
    return {
      mask: style.maskImage || style.getPropertyValue('-webkit-mask-image'),
      room: parseFloat(style.paddingBottom),
      scrolls: el.scrollHeight > el.clientHeight,
    };
  });
  expect(look.scrolls, 'the lists scroll under the foot at 1280 by 800').toBe(true);
  expect(look.mask, 'the lists fade at the foot').toContain('linear-gradient');
  expect(look.room, 'the room under the last row covers the fade').toBeGreaterThanOrEqual(32);
  // Scrolled to the end, the ingredients' total row stands above the faded strip.
  await lists.evaluate((el) => el.scrollTo(0, el.scrollHeight));
  const gap = await review.getByTestId('release-review-parts-total').evaluate((row) => {
    const body = row.closest('.release-review-body')!.getBoundingClientRect();
    return body.bottom - row.getBoundingClientRect().bottom;
  });
  expect(gap, 'the total row clear of the fade').toBeGreaterThanOrEqual(32);
  await review.screenshot({ path: testInfo.outputPath('release-review-fade.png') });
});
