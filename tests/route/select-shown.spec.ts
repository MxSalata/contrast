import AxeBuilder from '@axe-core/playwright';
import { test, expect, type Page } from '@playwright/test';

// The box in the Orders table's heading on a real instance, through the real gateway: it stands over the rows' tick
// boxes and counts the orders shown that can be ticked. With the state filter on Ready, one press ticks every order
// shown and the bar and the Release region count them; a second press unticks them. After a search by a store's name
// it ticks and unticks the orders the search shows and leaves the tick of an order the search hides as it was, while
// the bar keeps the whole count; with some of the orders shown ticked it shows the mixed state, and a press there
// ticks the rest. Space presses it. Where the table shows no order that can be ticked it is disabled and its name
// says so. Its target is at least 24 px each way, it keeps clear of the Queue heading beside it, and the automated
// accessibility check passes on the heading row in both schemes. On a phone, where each order is a card and the
// heading row is not drawn, the box is not there. It only ticks and unticks: nothing is released.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const isPhone = (name: string) => /phone/.test(name);

const orders = (page: Page) => page.getByRole('region', { name: 'Orders' });
const head = (page: Page) => page.getByTestId('select-shown');
const bar = (page: Page) => page.getByTestId('selection-bar');
const rowBoxes = (page: Page) => orders(page).locator('input[data-testid^="select-order-"]');

/** The board answered and drawn. */
async function board(page: Page) {
  await page.goto(pagePath);
  await expect(orders(page).locator('tr[data-order-id]').first()).toBeAttached({ timeout: 120_000 });
}

/** The board with its folded run of ready orders shown. */
async function showReady(page: Page) {
  await board(page);
  await orders(page).locator('.board-fold button').first().click();
  await expect(page.getByTestId('select-order-1')).toBeAttached({ timeout: 30_000 });
}

/** How many of the rows' boxes drawn are ticked. */
const tickedShown = (page: Page) => rowBoxes(page).evaluateAll((boxes) => boxes.filter((b) => (b as HTMLInputElement).checked).length);

test('with the state filter on Ready, one press ticks every order shown and a second unticks them', async ({ page }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The heading row is drawn at desktop width.');
  await board(page);
  await page.getByTestId('board-state-filter').selectOption({ label: 'Ready' });
  await expect(page.getByTestId('board-find-line')).toHaveText(/^\d+ of \d+ orders match\.$/, { timeout: 60_000 });
  const found = Number((await page.getByTestId('board-find-line').innerText()).split(' ')[0]);
  await expect(rowBoxes(page)).toHaveCount(found);
  expect(found, 'ready orders due now').toBeGreaterThan(3);
  await expect(head(page)).toHaveAccessibleName(`Select the ${found} shown`);
  await expect(head(page)).toBeEnabled();
  await expect(head(page)).not.toBeChecked();
  expect(await tickedShown(page)).toBe(0);
  await expect(bar(page)).toHaveCount(0);

  await head(page).click();
  await expect(head(page)).toBeChecked();
  expect(await tickedShown(page)).toBe(found);
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(new RegExp(`^${found} selected · [\\d,]+ baskets$`));
  await expect(page.getByRole('region', { name: 'Release' }).getByTestId('preview-selected')).toHaveText(
    `Review only the ticked orders (${found})`,
  );

  await head(page).click();
  await expect(head(page)).not.toBeChecked();
  expect(await tickedShown(page)).toBe(0);
  await expect(bar(page)).toHaveCount(0);
});

test('after a search by store, ticks and unticks the orders shown by Space and keeps the tick of an order the search hides', async ({
  page,
}, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The heading row is drawn at desktop width.');
  await showReady(page);
  const store = (position: number) => page.getByTestId(`order-row-${position}`).locator('.board-store-name').innerText();
  // The first ready order is ticked; the search is for the first later ready order of another store.
  const kept = 1;
  const keptStore = (await store(kept)).trim();
  let name = '';
  for (let position = 2; position <= 12 && !name; position += 1) {
    if ((await page.getByTestId(`select-order-${position}`).count()) === 0) continue;
    const its = (await store(position)).trim();
    if (its && !its.toLowerCase().includes(keptStore.toLowerCase()) && !keptStore.toLowerCase().includes(its.toLowerCase())) name = its;
  }
  expect(name, 'a ready order of another store among the first twelve').not.toBe('');
  await page.getByTestId(`select-order-${kept}`).check();
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(/^1 selected · /);
  // Some of the orders shown ticked: the mixed state.
  await expect(head(page)).toBeChecked({ indeterminate: true });

  await page.getByTestId('board-search').fill(name);
  await expect(page.getByTestId(`order-row-${kept}`)).toHaveCount(0, { timeout: 60_000 });
  await expect(page.getByTestId('board-find-line')).toHaveText(/^\d+ of \d+ orders match\.$/, { timeout: 60_000 });
  const shown = await rowBoxes(page).count();
  expect(shown, `ready orders of ${name} shown`).toBeGreaterThan(0);
  await expect(head(page)).toHaveAccessibleName(`Select the ${shown} shown`);
  // None of the orders shown is ticked: the box is empty, whatever is ticked out of view.
  await expect(head(page)).not.toBeChecked();
  await expect(head(page)).not.toBeChecked({ indeterminate: true });

  await head(page).focus();
  await page.keyboard.press('Space');
  await expect(head(page)).toBeChecked();
  await expect(head(page), 'the press leaves the focus on the box').toBeFocused();
  expect(await tickedShown(page)).toBe(shown);
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(
    new RegExp(`^${shown + 1} selected · [\\d,]+ baskets? \\(1 not shown\\)$`),
  );

  await page.keyboard.press('Space');
  await expect(head(page)).not.toBeChecked();
  expect(await tickedShown(page)).toBe(0);
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(/^1 selected · [\d,]+ baskets? \(1 not shown\)$/);

  // The search cleared: the order ticked before it is still ticked, and the others are not.
  await page.getByTestId('board-find-clear').click();
  await expect(page.getByTestId(`select-order-${kept}`)).toBeChecked({ timeout: 30_000 });
  expect(await tickedShown(page)).toBe(1);
  await expect(head(page)).toBeChecked({ indeterminate: true });
  // A press in the mixed state ticks the rest and takes no tick away; only the press after it unticks them all.
  const all = await rowBoxes(page).count();
  await head(page).click();
  await expect(head(page)).toBeChecked();
  expect(await tickedShown(page)).toBe(all);
  await expect(page.getByTestId(`select-order-${kept}`)).toBeChecked();
  await head(page).click();
  expect(await tickedShown(page)).toBe(0);
  await expect(bar(page)).toHaveCount(0);
});

test('is disabled and named "No selectable orders shown" where the table shows no order that can be ticked', async ({
  page,
}, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The heading row is drawn at desktop width.');
  await showReady(page);
  await page.getByTestId('select-order-1').check();
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(/^1 selected · /);
  await page.getByTestId('board-state-filter').selectOption({ label: 'Short' });
  await expect(page.getByTestId('board-find-line')).toHaveText(/^\d+ of \d+ orders match\.$/, { timeout: 60_000 });
  await expect(rowBoxes(page)).toHaveCount(0);
  await expect(orders(page).locator('tr[data-order-id]').first()).toBeVisible();
  await expect(head(page)).toBeDisabled();
  await expect(head(page)).toHaveAccessibleName('No selectable orders shown');
  await expect(head(page)).not.toBeChecked();
  await expect(head(page)).not.toBeChecked({ indeterminate: true });
  // The tick made before the filter stays, and the bar still counts it.
  await expect(bar(page).getByTestId('selection-bar-line')).toHaveText(/^1 selected · [\d,]+ baskets? \(1 not shown\)$/);
  await page.getByTestId('board-find-clear').click();
  await expect(page.getByTestId('select-order-1')).toBeChecked({ timeout: 30_000 });
  await bar(page).getByTestId('selection-bar-clear').click();
  await expect(bar(page)).toHaveCount(0);
});

test('stands over the rows\' boxes with a target of at least 24 px each way, clear of the Queue heading, in both schemes', async ({
  page,
}, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The heading row is drawn at desktop width.');
  for (const colorScheme of ['dark', 'light'] as const) {
    await page.emulateMedia({ colorScheme });
    await showReady(page);
    const place = await page.evaluate(() => {
      const box = (el: Element) => el.getBoundingClientRect();
      const label = box(document.querySelector('.board-tick-shown')!);
      const input = box(document.querySelector('[data-testid="select-shown"]')!);
      const row = box(document.querySelector('input[data-testid^="select-order-"]')!);
      const queue = box(document.querySelector('.app-board thead .board-col-queue .board-th')!);
      const cell = box(document.querySelector('.app-board thead .board-col-select')!);
      const store = box(document.querySelector('.app-board thead .board-col-store .board-th')!);
      const name = box(document.querySelector('.app-board tbody .board-store-name')!);
      const numbers = box(document.querySelector('.app-board tbody td.board-col-queue')!);
      const table = box(document.querySelector('.app-board')!);
      const scroll = box(document.querySelector('.app-orders .app-scroll')!);
      const hit = document.elementFromPoint(label.left + label.width / 2, label.top + label.height / 2);
      return {
        width: label.width,
        height: label.height,
        offCentre: Math.abs(input.left + input.width / 2 - (row.left + row.width / 2)),
        queueGap: queue.left - input.right,
        storeOff: Math.abs(store.left - name.left),
        storeGap: store.left - queue.right,
        queueOverNumbers: queue.left >= numbers.left - 1 && queue.right <= numbers.right + 1,
        headHeight: cell.height,
        tablePast: table.width - scroll.width,
        insideHead: label.top >= cell.top - 1 && label.bottom <= cell.bottom + 1,
        hitsBox: !!hit && !!hit.closest('.board-tick-shown'),
      };
    });
    expect(place.width, `the target's width, ${colorScheme}`).toBeGreaterThanOrEqual(24);
    expect(place.height, `the target's height, ${colorScheme}`).toBeGreaterThanOrEqual(24);
    expect(place.offCentre, `the box over the rows' boxes, ${colorScheme}`).toBeLessThanOrEqual(1);
    expect(place.queueGap, `the box clear of the word Queue, ${colorScheme}`).toBeGreaterThanOrEqual(2);
    expect(place.storeOff, `the Store heading starts where the first store name starts, ${colorScheme}`).toBeLessThanOrEqual(2);
    expect(place.storeGap, `the word Store clear of the word Queue, ${colorScheme}`).toBeGreaterThanOrEqual(4);
    expect(place.queueOverNumbers, `the word Queue inside the queue numbers' column, ${colorScheme}`).toBe(true);
    expect(place.headHeight, `the heading row's height, ${colorScheme}`).toBeLessThanOrEqual(26.5);
    expect(place.tablePast, `the table no wider than its box, ${colorScheme}`).toBeLessThanOrEqual(1);
    expect(place.insideHead, `the target inside the heading row, ${colorScheme}`).toBe(true);
    expect(place.hitsBox, `a press at the target's middle reaches the box, ${colorScheme}`).toBe(true);
    // With some ticked, so the mixed mark is drawn while the check runs.
    await page.getByTestId('select-order-1').check();
    await expect(head(page)).toBeChecked({ indeterminate: true });
    const axe = await new AxeBuilder({ page }).include('.app-board thead').withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa']).analyze();
    expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`), colorScheme).toEqual([]);
    await page.getByTestId('select-order-1').uncheck();
    await expect(bar(page)).toHaveCount(0);
  }
});

test('is not there on a phone, where each order is a card and the heading row is not drawn', async ({ page }, testInfo) => {
  test.skip(!isPhone(testInfo.project.name), 'A phone only.');
  await board(page);
  await expect(head(page)).toBeHidden();
  await expect(page.getByRole('checkbox', { name: /^Select the \d+ shown$|^No selectable orders shown$/ })).toHaveCount(0);
});
