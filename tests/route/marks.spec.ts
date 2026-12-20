import { test, expect, type Browser, type Locator, type Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// The states' marks explain themselves, on a real instance through the real gateway, in Chromium, Firefox and WebKit.
// Resting the pointer on the start row's "Short" mark opens a note with the ingredient's name and the count it needs,
// both read here from the board's own answer, and opens it with no request; the note stays clear of the Release region.
// Tab to the row's Why not? opens the same note, Escape closes it and the focus stays. On a phone (390 by 844, touch) a
// tap on the mark opens the note and a tap on an empty place on the page closes it; a tap on a due box shows its tab
// and no note. On a desk the Later box's note on its "whose stock expires too soon" mark stays left of the Release
// region. The filter by state wears the chosen state's colour, its options the page's text colour, and the longest
// state with its icon fits the control at 390 (touched, beside the clear button), 1280 and 1366; the find row stays
// on the tabs' line at 1280, 1366 and 1536. It only reads: nothing is released or recorded.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const isPhone = (name: string) => /phone/.test(name);

function readJson(name: string) {
  const file = join(referenceDir, name);
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}
const demoPosition = () => (readJson('extras.json') as { demonstrationOrder: { position: number } }).demonstrationOrder.position;

interface Item {
  position: number;
  customerName: string;
  state: string;
  primaryBlocker: { partName: string; needed: number; availableAtTurn: number; cause: string } | null;
}

const orders = (page: Page) => page.getByRole('region', { name: 'Orders' });
const release = (page: Page) => page.getByRole('region', { name: 'Release' });
const pill = (page: Page, position: number) => page.getByTestId(`order-row-${position}`).locator('.state-badge');
/** The way the page writes an ingredient in a sentence: its name without the pack size, in small letters. */
const inSentence = (partName: string) => partName.replace(/\s*\([^)]*\)\s*$/, '').trim().toLowerCase();

/** The page open, the start row drawn and the board's first reads over, so nothing is still "Checking.". */
async function openBoard(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId(`order-row-${demoPosition()}`)).toBeAttached({ timeout: 120_000 });
  await expect
    .poll(() => page.evaluate(() => document.body.innerText.includes('Checking.')), { timeout: 240_000, intervals: [1_000] })
    .toBe(false);
  // The tooltips are put away after a rest, so a note left from the page's own first reads never counts.
  await page.mouse.move(1, 1);
  await page.waitForTimeout(500);
}

/** The board's answer for the Due now tab: the start row's item, as the page reads it. */
async function startItem(page: Page): Promise<Item> {
  let item: Item | undefined;
  await expect(async () => {
    const answer = await page.request.get('api/v1/board?tab=due_now');
    expect(answer.status(), 'GET /board?tab=due_now').toBe(200);
    item = ((await answer.json()).items as Item[]).find((i) => i.position === demoPosition());
    expect(item, 'the start row in the answer').toBeTruthy();
  }).toPass({ timeout: 60_000 });
  return item!;
}

type Box = { x: number; y: number; width: number; height: number };
const meets = (a: Box, b: Box) => a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
const boxOf = async (l: Locator) => (await l.boundingBox())!;

async function deskPage(
  browser: Browser,
  baseURL: string | undefined,
  width: number,
  height: number,
  colorScheme: 'light' | 'dark' = 'light',
  hasTouch = false,
) {
  const context = await browser.newContext({ baseURL, viewport: { width, height }, colorScheme, hasTouch });
  const page = await context.newPage();
  await openBoard(page);
  return { context, page };
}

for (const [width, height] of [
  [1280, 800],
  [1366, 768],
] as const) {
  test(`row: the start row's Short mark explains itself on hover and by keyboard at ${width} by ${height}`, async ({ browser, baseURL }, testInfo) => {
    test.skip(isPhone(testInfo.project.name), 'The phone has its own test.');
    test.setTimeout(300_000);
    const { context, page } = await deskPage(browser, baseURL, width, height);
    try {
      const item = await startItem(page);
      const b = item.primaryBlocker!;
      expect(item.state).toBe('short');
      const asked: string[] = [];
      // What the note could ask for: an order's evidence or an ingredient's lots. The page's own reads, which it makes
      // again by itself (the shortages while their analysis runs, the weather's state), are not the note's.
      page.on('request', (r) => {
        if (/\/contrast\/api\/v1\/(orders|parts|lots)(\/|\?|$)/.test(r.url())) asked.push(r.url());
      });
      await pill(page, item.position).hover();
      const note = page.getByTestId(`state-note-${item.position}`);
      await expect(note).toBeVisible({ timeout: 5_000 });
      await expect(note).toContainText(`It needs ${b.needed} `);
      await expect(note).toContainText(inSentence(b.partName));
      await expect(note).toContainText('Press Why not? to see what could clear it.');
      expect(asked, 'no request while the note opens').toEqual([]);
      expect(meets(await boxOf(note), await boxOf(release(page))), 'the note clear of the Release region').toBe(false);
      expect(await pill(page, item.position).getAttribute('tabindex'), 'the mark is no tab stop').toBeNull();

      // By keyboard: from the row's Start here, Tab reaches Why not?, which opens the same note.
      await page.mouse.move(1, 1);
      await expect(note).toBeHidden({ timeout: 5_000 });
      const whyNot = page.getByTestId(`why-not-${item.position}`);
      await page.getByTestId('start-here').focus();
      await page.keyboard.press('Tab');
      await expect(whyNot).toBeFocused();
      const keyNote = page.getByTestId(`why-not-note-${item.position}`);
      await expect(keyNote).toBeVisible({ timeout: 5_000 });
      await expect(keyNote).toContainText(`It needs ${b.needed} `);
      expect(meets(await boxOf(keyNote), await boxOf(release(page))), 'the note clear of the Release region').toBe(false);
      await page.keyboard.press('Escape');
      await expect(keyNote).toBeHidden({ timeout: 5_000 });
      await expect(whyNot).toBeFocused();
      expect(asked, 'no request while the notes open and close').toEqual([]);
    } finally {
      await context.close();
    }
  });

  test(`boxes: the Later box's note stays left of the Release region at ${width} by ${height}`, async ({ browser, baseURL }, testInfo) => {
    test.skip(isPhone(testInfo.project.name), 'The phone has its own test.');
    test.setTimeout(300_000);
    const { context, page } = await deskPage(browser, baseURL, width, height);
    try {
      const mark = page.getByTestId('due-card-later').locator('.board-card-state[data-state="no_lasting_stock"]');
      await expect(mark).toContainText('whose stock expires too soon');
      await mark.hover();
      const note = page.getByTestId('due-card-later-note-no_lasting_stock');
      await expect(note).toBeVisible({ timeout: 5_000 });
      await expect(note).toHaveText(/^Stock expires too soon: /);
      const n = await boxOf(note);
      expect(n.x + n.width, 'the note ends left of the Release region').toBeLessThanOrEqual((await boxOf(release(page))).x);
    } finally {
      await context.close();
    }
  });
}

test('phone: a tap on the mark opens its note, a tap elsewhere closes it, and a tap on a box shows its tab', async ({ browser, baseURL }, testInfo) => {
  test.skip(!['desktop', 'marks-firefox', 'marks-webkit'].includes(testInfo.project.name), 'Once per engine.');
  test.setTimeout(300_000);
  const context = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 }, hasTouch: true });
  try {
    const page = await context.newPage();
    await openBoard(page);
    const item = await startItem(page);
    const mark = pill(page, item.position);
    await mark.scrollIntoViewIfNeeded();
    await mark.tap();
    const note = page.getByTestId(`state-note-${item.position}`);
    // The note opens and stays while it is read. Playwright's Chromium follows its emulated tap with a mouseleave about
    // 50 ms later, which a phone's browser does not send, and the note closes on it; WebKit and Firefox keep it open, so
    // the open note is checked in those two.
    if (testInfo.project.name !== 'desktop') {
      await expect(note).toBeVisible({ timeout: 5_000 });
      await expect(note).toContainText(`It needs ${item.primaryBlocker!.needed} `);
      await page.waitForTimeout(1_500);
      await expect(note, 'the note still open 1.5 s after the tap').toBeVisible();
      const n = await boxOf(note);
      for (const other of [release(page), page.getByTestId('selection-bar')])
        if (await other.isVisible()) expect(meets(n, await boxOf(other)), 'the note clear of the Release region and the selection bar').toBe(false);
    }
    // An empty place on the page: the Orders heading's line, which nothing presses. A phone's browser sends a pointer
    // event for a tap, and the note closes on it; Playwright's Firefox, which emulates a tap without one, is noted.
    const heading = orders(page).getByRole('heading').first();
    const h = await boxOf(heading);
    await page.evaluate(() => {
      (window as unknown as { downs: number }).downs = 0;
      document.addEventListener('pointerdown', () => (window as unknown as { downs: number }).downs++, true);
    });
    await page.touchscreen.tap(h.x + h.width - 4, h.y + h.height / 2);
    const downs = await page.evaluate(() => (window as unknown as { downs: number }).downs);
    if (downs > 0) await expect(note).toBeHidden({ timeout: 5_000 });
    else testInfo.annotations.push({ type: 'tap without a pointer event', description: testInfo.project.name });
    console.log(`${testInfo.project.name}: the tap on the page sent ${downs} pointer event(s)`);

    const later = page.getByTestId('due-card-later');
    await later.scrollIntoViewIfNeeded();
    await later.locator('.board-card-state[data-state="no_lasting_stock"]').tap();
    await expect(later).toHaveAttribute('aria-pressed', 'true', { timeout: 30_000 });
    await page.waitForTimeout(600);
    await expect(page.getByTestId('due-card-later-note-no_lasting_stock')).toHaveCount(0);
  } finally {
    await context.close();
  }
});

/** The filter's control, the chosen word's width in its font beside the room its content box gives, and its colours. */
const filterLook = (page: Page) =>
  page.getByTestId('board-state-filter').evaluate((select: HTMLSelectElement) => {
    const s = getComputedStyle(select);
    const probe = document.createElement('span');
    probe.textContent = select.selectedOptions[0]?.textContent ?? '';
    probe.style.cssText = `position:absolute;visibility:hidden;white-space:nowrap;font:${s.font};letter-spacing:${s.letterSpacing}`;
    document.body.appendChild(probe);
    const words = probe.getBoundingClientRect().width;
    probe.remove();
    const room = select.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
    const root = select.closest<HTMLElement>('.board-state-filter')!;
    const state = root.dataset.state;
    const token = document.createElement('span');
    token.style.color = state ? `var(--kit-state-${state}-text)` : 'inherit';
    root.appendChild(token);
    const tokenColour = getComputedStyle(token).color;
    token.remove();
    const icon = root.querySelector('.mantine-NativeSelect-section[data-position="left"] svg');
    return {
      state,
      words,
      room,
      colour: s.color,
      tokenColour,
      options: [...select.options].map((o) => getComputedStyle(o).color),
      text: getComputedStyle(document.body).color,
      icon: !!icon,
    };
  });

for (const colorScheme of ['light', 'dark'] as const) {
  test(`filter: the chosen state wears its colour and its icon, ${colorScheme}`, async ({ browser, baseURL }, testInfo) => {
    test.skip(isPhone(testInfo.project.name), 'The sizes are set here.');
    test.setTimeout(300_000);
    const { context, page } = await deskPage(browser, baseURL, 1280, 800, colorScheme);
    try {
      const select = page.getByTestId('board-state-filter');
      await select.selectOption('short');
      const look = await filterLook(page);
      expect(look.state).toBe('short');
      expect(look.icon, "the state's icon before its word").toBe(true);
      expect(look.colour, "the control in the short state's text colour").toBe(look.tokenColour);
      expect(look.colour).not.toBe(look.text);
      for (const c of look.options) expect(c, "each option in the page's text colour").toBe(look.text);
      await select.selectOption('');
      const none = await filterLook(page);
      expect(none.state).toBeUndefined();
      expect(none.icon).toBe(false);
    } finally {
      await context.close();
    }
  });
}

for (const [width, height] of [
  [390, 844],
  [1280, 800],
  [1366, 768],
  [1536, 864],
] as const) {
  test(`filter: every state fits with its icon, and the find row keeps the tabs' line, at ${width} by ${height}`, async ({ browser, baseURL }, testInfo) => {
    test.skip(isPhone(testInfo.project.name), 'The sizes are set here.');
    test.setTimeout(300_000);
    // At a phone's width the page is touched: Chromium and WebKit then draw for a finger, with a 44 px clear button.
    const touch = width < 600;
    const { context, page } = await deskPage(browser, baseURL, width, height, 'light', touch);
    try {
      const select = page.getByTestId('board-state-filter');
      for (const state of ['ready', 'short', 'no_lasting_stock']) {
        await select.selectOption(state);
        const look = await filterLook(page);
        expect(look.icon).toBe(true);
        if (touch && testInfo.project.name !== 'marks-firefox') {
          const clear = await boxOf(page.getByTestId('board-find-clear'));
          expect(clear.width, "the clear button is a finger's width beside the filter").toBeGreaterThanOrEqual(44);
        }
        expect(look.words, `"${state}" fits the control at ${width} by ${height}`).toBeLessThanOrEqual(look.room + 0.5);
      }
      await select.selectOption('');
      if (width >= 1280) {
        const line = await page.evaluate(() => {
          const find = document.querySelector('.board-find')!.getBoundingClientRect();
          const tabs = document.querySelector('.board-tabs-row .mantine-Tabs-list')!.getBoundingClientRect();
          const tops = [...document.querySelectorAll('.board-find > *')].map((el) => Math.round(el.getBoundingClientRect().top));
          return { centre: find.top + find.height / 2, tabsTop: tabs.top, tabsBottom: tabs.bottom, tops: [...new Set(tops)] };
        });
        expect(line.tops, `the search and the filter on one line at ${width} by ${height}`).toHaveLength(1);
        expect(line.centre, `the find row beside the tabs at ${width} by ${height}`).toBeGreaterThanOrEqual(line.tabsTop);
        expect(line.centre).toBeLessThanOrEqual(line.tabsBottom);
      }
    } finally {
      await context.close();
    }
  });
}
