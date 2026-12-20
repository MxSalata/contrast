import { expect, test, type Page } from '@playwright/test';

// The menu on a real start. "menu names every view": at 1280 by 800 the header's "Menu" button opens one named
// navigation that lists the board, the shortage with its state, the workflow tasks with the header's count, the
// calendar, the four contest tasks (the humidity with the header chip's live state), then "How this was calculated",
// the API and the tour, with the board marked as the view open, and the practice line above the board keeps all
// three sentences beside the button; Escape closes it and gives the focus back to its button. "menu opens what the page's controls open": the shortage's entry opens the shortage's address and is then
// the one marked, the calendar's entry turns the board to its Calendar as the board's own switch does, and "How this
// was calculated" opens the header's own drawer. "menu on a phone": the menu is the first thing the open "More"
// shows, and its drawer holds the same list. Nothing pressed here changes the workspace.

// The figure tiles under the board and the menu's reach. "tiles stand alike": at 1280 by 800 the four tiles are as
// wide as each other, no title takes more than two lines, every tile's first figure starts on the same line and every
// tile ends on the same line (its link, or its reference line where it has none), and nothing
// in a tile runs past its edge; on the phone they stand one under another, each the strip's width. "menu button shows
// its word where there is room": at 1280 the button shows its icon with its border and its name under the pointer,
// beside a practice line that holds what its row has room for, and from a 1440 px window its word "Menu" beside the
// icon, with the practice line whole and the header no taller.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

const ENTRIES = [
  'Board',
  'Shortage',
  'Workflow',
  'Calendar',
  'Late deliveries by supplier',
  'Next lot to use',
  'Humidity alerts',
  'Dashboard',
  'How this was calculated',
  'API',
  'Take the tour',
];
const SHORTAGE_STATES = ['Decision needed', 'Decided', 'No longer short'];
const PRACTICE = 'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.';

async function boardShown(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await expect(page.locator('tr[data-order-id]').first()).toBeAttached({ timeout: 60_000 });
}

const nav = (page: Page) => page.getByRole('navigation', { name: 'Views of the page' });

async function openMenu(page: Page) {
  const button = page.getByTestId('menu-button');
  await button.click();
  await expect(button).toHaveAttribute('aria-expanded', 'true');
  await expect(nav(page)).toBeVisible();
}

/** Each entry's name: its first line, without the state or count under or beside it. */
const entryNames = (page: Page) =>
  nav(page)
    .locator('.menu-entry .menu-name')
    .evaluateAll((els) => els.map((el) => (el.firstChild?.textContent ?? '').trim()));

test('menu names every view', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phone has its own test below.');
  test.setTimeout(180_000);
  await boardShown(page);

  // The button stands inside the header's second line, in the room of the line's icon, so the practice line keeps
  // all three sentences; it is named "Menu" and is reached by the keyboard.
  await expect(page.getByTestId('header-practice')).toHaveText(PRACTICE, { timeout: 60_000 });
  const button = page.getByTestId('menu-button');
  await expect(button).toHaveAccessibleName('Menu');
  const limits = (await page.getByTestId('header-limits').boundingBox())!;
  const place = (await button.boundingBox())!;
  expect(place.y).toBeGreaterThanOrEqual(limits.y);
  expect(place.y + place.height).toBeLessThanOrEqual(limits.y + limits.height + 0.5);
  await expect(button).toHaveAttribute('aria-expanded', 'false');
  await button.focus();
  await page.keyboard.press('Enter');
  await expect(button).toHaveAttribute('aria-expanded', 'true');
  await expect(nav(page)).toHaveCount(1);
  await expect(nav(page)).toBeVisible();

  expect(await entryNames(page)).toEqual(ENTRIES);
  await expect(nav(page).getByTestId('menu-board')).toHaveAttribute('aria-current', 'true');
  await expect(nav(page).locator('[aria-current]')).toHaveCount(1);

  // The states said beside the names are the page's own: the shortage's, the header's workflow count, and the
  // header's humidity chip.
  const shortageState = nav(page).getByTestId('menu-shortage-state');
  await expect(shortageState).toBeVisible({ timeout: 60_000 });
  expect(SHORTAGE_STATES).toContain((await shortageState.textContent())?.trim());
  // A real start always has tasks to answer and humidity readings, so both are waited for, never skipped.
  // Found by their test ids, which the header alone carries, so the open drawer cannot hide them from the test.
  const headerCount = page.getByTestId('workflow-entry').getByTestId('workflow-count');
  await expect(headerCount).toBeVisible({ timeout: 60_000 });
  const count = (await headerCount.textContent())!.trim().match(/\d+/)![0];
  await expect(nav(page).getByTestId('menu-workflow-count')).toHaveText(`${count} to answer`);
  const chip = page.getByTestId('humidity-chip');
  const humidityState = nav(page).getByTestId('menu-humidity-state');
  await expect(chip).toBeVisible({ timeout: 30_000 });
  await expect(humidityState).toBeVisible({ timeout: 30_000 });
  const said = (await humidityState.textContent())!.trim();
  expect(said.length).toBeGreaterThan(0);
  await expect(chip).toContainText(said);

  // Escape closes the drawer and the focus is back on the button.
  await page.keyboard.press('Escape');
  await expect(nav(page)).toBeHidden();
  await expect(button).toBeFocused();
  await expect(button).toHaveAttribute('aria-expanded', 'false');
});

test('menu opens what the page controls open', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phone has its own test below.');
  test.setTimeout(180_000);
  await boardShown(page);

  // The shortage: its address, and then it is the entry marked.
  await openMenu(page);
  await nav(page).getByTestId('menu-shortage').click();
  await expect(page).toHaveURL(/#\/shortages(\/[^/]+)?$/, { timeout: 30_000 });
  await expect(nav(page)).toBeHidden();
  await openMenu(page);
  await expect(nav(page).getByTestId('menu-shortage')).toHaveAttribute('aria-current', 'page');
  await expect(nav(page).locator('[aria-current]')).toHaveCount(1);

  // The calendar from another view: the board is opened and turned to its Calendar, as its own switch does.
  await nav(page).getByTestId('menu-calendar').click();
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
  const views = page.getByRole('group', { name: 'Order view' });
  await expect(views.getByRole('button', { name: 'Calendar', exact: true })).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('.calendar-day').first()).toBeVisible({ timeout: 60_000 });
  await openMenu(page);
  await expect(nav(page).getByTestId('menu-calendar')).toHaveAttribute('aria-current', 'true');

  // The board's entry turns the board back to its table.
  await nav(page).getByTestId('menu-board').click();
  await expect(views.getByRole('button', { name: 'Table', exact: true })).toHaveAttribute('aria-pressed', 'true');

  // "How this was calculated" opens the header's own drawer.
  await openMenu(page);
  await nav(page).getByTestId('menu-how').click();
  await expect(page.getByRole('dialog', { name: 'How this was calculated' })).toBeVisible({ timeout: 30_000 });
  await expect(page.getByTestId('header-how')).toHaveAttribute('aria-expanded', 'true');
});

test('menu on a phone', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The desktop has its own tests above.');
  test.setTimeout(180_000);
  await boardShown(page);
  await expect(page.getByTestId('menu-button')).toHaveCount(0);
  await page.getByTestId('header-more').click();
  const button = page.getByTestId('menu-button');
  await expect(button).toBeVisible();
  // The first thing the open "More" shows, under the header's first row.
  const more = (await page.getByTestId('header-more').boundingBox())!;
  const place = (await button.boundingBox())!;
  expect(place.y).toBeGreaterThanOrEqual(more.y + more.height - 0.5);
  expect(place.height).toBeGreaterThanOrEqual(44);
  await button.click();
  await expect(nav(page)).toBeVisible();
  expect(await entryNames(page)).toEqual(ENTRIES);
  await expect(nav(page).getByTestId('menu-board')).toHaveAttribute('aria-current', 'true');
  await nav(page).getByTestId('menu-shortage').click();
  await expect(page).toHaveURL(/#\/shortages(\/[^/]+)?$/, { timeout: 30_000 });
  await expect(nav(page)).toBeHidden();
});

/** Each tile's box, its title's height and line height, its first figure's top and its last line's bottom. */
const tileBoxes = (page: Page) =>
  page.locator('.strip-tile').evaluateAll((tiles) =>
    tiles.map((tile) => {
      const box = tile.getBoundingClientRect();
      const head = tile.querySelector<HTMLElement>('.strip-tile-head')!;
      const title = tile.querySelector<HTMLElement>('.strip-tile-title')!;
      const first = head.nextElementSibling!.getBoundingClientRect();
      const lines = [...tile.children].filter((el) => !el.classList.contains('strip-older'));
      const last = lines[lines.length - 1].getBoundingClientRect();
      return {
        id: tile.getAttribute('data-testid'),
        left: box.left,
        top: box.top,
        width: box.width,
        titleHeight: title.getBoundingClientRect().height,
        titleLine: parseFloat(getComputedStyle(title).lineHeight),
        firstTop: first.top,
        lastBottom: last.bottom,
        overflows: tile.scrollWidth > tile.clientWidth + 1,
      };
    }),
  );

test('tiles stand alike', async ({ page }, testInfo) => {
  test.setTimeout(180_000);
  await boardShown(page);
  const strip = page.getByTestId('strip');
  await strip.scrollIntoViewIfNeeded();
  await expect(page.locator('.strip-tile')).toHaveCount(4, { timeout: 60_000 });
  await expect(page.getByTestId('open-suppliers')).toBeVisible({ timeout: 60_000 });
  const tiles = await tileBoxes(page);
  for (const t of tiles) expect(t.overflows, `${t.id} runs past its edge`).toBe(false);

  if (testInfo.project.name === 'phone') {
    // One under another, each as wide as the strip.
    const row = await page.locator('.strip-row').boundingBox();
    for (const [i, t] of tiles.entries()) {
      expect(Math.abs(t.width - row!.width), `${t.id} is the strip's width`).toBeLessThanOrEqual(1);
      if (i > 0) expect(t.top).toBeGreaterThan(tiles[i - 1].top + 20);
    }
    return;
  }

  const widths = tiles.map((t) => t.width);
  expect(Math.max(...widths) - Math.min(...widths), 'the tiles are as wide as each other').toBeLessThanOrEqual(1);
  for (const t of tiles) {
    expect(t.titleHeight, `${t.id}'s title takes at most two lines`).toBeLessThanOrEqual(2 * t.titleLine + 1);
    expect(Math.abs(t.top - tiles[0].top), `${t.id} stands in the same row`).toBeLessThanOrEqual(1);
  }
  const firsts = tiles.map((t) => t.firstTop);
  expect(Math.max(...firsts) - Math.min(...firsts), 'every first figure starts on one line').toBeLessThanOrEqual(1);
  const lasts = tiles.map((t) => t.lastBottom);
  expect(Math.max(...lasts) - Math.min(...lasts), 'every tile ends on one line').toBeLessThanOrEqual(1);
});

/** Whether the practice line leaves a sentence out exactly where its row has no room for the whole line (the room kept
 * free beside the sentences is the page's own 8 px). */
const lineAsRoomAllows = (page: Page) =>
  page.getByTestId('header-limits').evaluate((row) => {
    const style = getComputedStyle(row);
    const line = row.querySelector('.app-limits-text');
    const gap = parseFloat(style.columnGap) || 0;
    let room = row.clientWidth - (parseFloat(style.paddingLeft) || 0) - (parseFloat(style.paddingRight) || 0);
    for (const child of row.children) {
      const width = child === line ? 0 : child.getBoundingClientRect().width;
      if (width > 0) room -= width + gap;
    }
    const sentences = [...row.querySelectorAll('[data-sentence]')].map((s) => s.getBoundingClientRect().width);
    const whole = sentences.length > 0 && sentences.reduce((a, b) => a + b, 0) + 8 <= room;
    const left = row.querySelectorAll('[data-left-out]').length;
    return whole ? left === 0 : left > 0;
  });
const headerHeight = (page: Page) =>
  page.locator('header.app-header').evaluate((h) => Math.round(h.getBoundingClientRect().height));
const wordWidth = (page: Page) =>
  page.locator('[data-testid="header-limits"] .menu-button-word').evaluate((w) => w.getBoundingClientRect().width);

test('menu button shows its word where there is room', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'On a phone the button is inside "More" with its word.');
  test.setTimeout(180_000);
  await boardShown(page);
  const practice = page.getByTestId('header-practice');
  const button = page.getByTestId('header-limits').getByTestId('menu-button');
  // At 1280 the practice line settles at what its row has room for: whole on a workspace never reset, its middle
  // sentence given way where the row also holds the time of the last reset. A sentence is left out exactly where the
  // whole line would not fit beside the row's other controls.
  await expect.poll(() => lineAsRoomAllows(page), { timeout: 60_000 }).toBe(true);

  // At 1280 the icon alone, in its border, named under the pointer and to a screen reader.
  await expect(button).toHaveAccessibleName('Menu');
  expect(await wordWidth(page)).toBeLessThanOrEqual(1);
  await button.hover();
  await expect(page.getByTestId('menu-button-hint')).toHaveText('Menu', { timeout: 5_000 });
  await page.mouse.move(640, 500);
  const border = await button.evaluate((b) => parseFloat(getComputedStyle(b).borderTopWidth));
  expect(border).toBeGreaterThanOrEqual(1);
  const tall = await headerHeight(page);

  // From 1440 the word beside the icon, the practice line still whole, the header no taller.
  await page.setViewportSize({ width: 1440, height: 900 });
  await expect.poll(() => wordWidth(page), { timeout: 10_000 }).toBeGreaterThan(20);
  await expect(button).toHaveText('Menu');
  await expect(practice.locator('[data-left-out]')).toHaveCount(0, { timeout: 10_000 });
  await expect(page.getByTestId('header-limits')).not.toHaveAttribute('data-practice-wrap');
  expect(await headerHeight(page)).toBeLessThanOrEqual(tall);
});
