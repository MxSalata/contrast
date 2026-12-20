import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type Page, type TestInfo } from '@playwright/test';
import { randomUUID } from 'node:crypto';

// The header's words and behaviour on a real start. "header facts as one grey line": in light and in dark, the four
// facts of the rules line are buttons of one grey with no fill or edge, each led by one small grey mark, each opening its explanation by the
// pointer and by Enter, and at 1280 the word "Workflow" is seen beside its count. "header words": the plain line under the rules, the home link's
// name, the shelf-life chip's sentence in the page's tooltip, and the reset's confirmation, at 1280 by 800, pressing
// nothing that changes the workspace. "header released row": once today's orders due now are released (the page's own
// two calls), the shelf life's last day panel has a Released row and each reading's column adds up to the open orders
// of its own answer. "header more": on a phone, "More" closes when a confirmed reset has given the workspace its new start
// and when the tour is opened from it. Every figure is read from the instance's answers; the words are the page's own,
// held here.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

const PRACTICE = 'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.';
const CHIP_SENTENCE = {
  counts:
    'A lot is used for an order only if it expires this many days or more after the order ships; a lot that expires on the last of those days still counts.',
  too_soon:
    'A lot is used for an order only if it expires more than this many days after the order ships; a lot that expires on the last of those days is too close to expiry.',
} as const;
const RESET_BODY =
  'Releases, reservations, receipts and decisions made here are removed: the workspace goes back to the snapshot, and its plan is calculated again.';
const RESET_PRODUCT = 'Supply Chain Orchestrator keeps the earlier issues and tasks, closed.';

async function lastDayInForce(page: Page): Promise<'counts' | 'too_soon'> {
  const answer = await page.request.get('api/v1/workspace');
  expect(answer.ok()).toBe(true);
  return (await answer.json()).rules.shelfLifeLastDay;
}

test('header words', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop width here.');
  test.setTimeout(90_000);
  await page.goto(pagePath);
  const header = page.getByRole('banner').filter({ has: page.getByTestId('header-practice') });
  await expect(header.getByTestId('header-practice')).toHaveText(PRACTICE, { timeout: 60_000 });

  // The home link's name begins with the words it shows, then says where it goes; axe finds no name that leaves them out.
  const home = page.getByTestId('header-home');
  await expect(home).toHaveAccessibleName(/^Contrast\s*CrunchCo\s*, back to the board$/);
  await expect(home).not.toHaveAttribute('aria-label');
  const axe = await new AxeBuilder({ page }).include('header.app-header').withRules(['label-content-name-mismatch']).analyze();
  expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`)).toEqual([]);

  // The shelf-life chip's sentence, the reading in force, shows in the page's tooltip on hover and on keyboard focus.
  const reading = await lastDayInForce(page);
  const chip = page.getByTestId('header-last-day-open');
  await chip.hover();
  const tooltip = page.getByRole('tooltip');
  await expect(tooltip).toHaveText(CHIP_SENTENCE[reading]);
  await page.mouse.move(0, 400);
  await expect(tooltip).toBeHidden();
  await chip.focus();
  await expect(tooltip).toHaveText(CHIP_SENTENCE[reading]);
  // Opened, the panel stands alone: the tooltip shuts.
  await chip.press('Enter');
  await expect(page.getByRole('dialog', { name: "The shelf life's last day, read both ways" })).toBeVisible();
  await expect(tooltip).toBeHidden();
  await page.keyboard.press('Escape');
  await expect(page.getByTestId('header-last-day')).toBeHidden();

  // The reset's confirmation names receipts and says what the product keeps; "Keep working" leaves everything as it was.
  await header.getByRole('button', { name: 'Reset this workspace' }).click();
  const dialog = page.getByRole('dialog', { name: 'Reset this workspace?' });
  await expect(dialog.getByTestId('header-reset-body')).toHaveText(RESET_BODY);
  await expect(dialog.getByTestId('header-reset-product')).toHaveText(RESET_PRODUCT);
  await dialog.getByRole('button', { name: 'Keep working' }).click();
  await expect(dialog).toBeHidden();
});

test('header released row', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width here.');
  test.setTimeout(120_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('header-practice')).toHaveText(PRACTICE, { timeout: 60_000 });
  const chip = page.getByTestId('header-last-day-open');
  const panel = page.getByTestId('header-last-day');

  // Nothing released yet: no Released row.
  await chip.click();
  await expect(panel.getByTestId('header-last-day-table')).toBeVisible({ timeout: 60_000 });
  await expect(panel.getByTestId('header-last-day-row-released')).toHaveCount(0);
  await page.keyboard.press('Escape');

  // Today's orders due now are released as the page's Release region does it.
  const preview = await page.request.post('api/v1/releases/preview', {
    headers: { 'X-Contrast-Request': '1' },
    data: { selection: 'due_now' },
  });
  expect(preview.status(), 'the preview of the release').toBe(200);
  const approved = await page.request.post('api/v1/releases', {
    headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
    data: { previewToken: (await preview.json()).previewToken },
  });
  expect(approved.status(), 'the release is approved').toBe(201);

  const answer = await page.request.get('api/v1/rules/last-day');
  expect(answer.ok()).toBe(true);
  const readings = (await answer.json()).readings as {
    openOrders: number;
    released: { orders: number; baskets: number };
  }[];
  expect(readings[0].released.orders).toBeGreaterThan(0);

  await chip.click();
  const table = panel.getByTestId('header-last-day-table');
  await expect(table).toBeVisible({ timeout: 60_000 });
  const released = table.getByTestId('header-last-day-row-released');
  await expect(released.getByRole('rowheader')).toHaveText('Released');
  const shown = (r: { orders: number; baskets: number }) =>
    `${r.orders.toLocaleString('en-US')} ${r.orders === 1 ? 'order' : 'orders'} · ${r.baskets.toLocaleString('en-US')} ${r.baskets === 1 ? 'basket' : 'baskets'}`;
  await expect(released.getByRole('cell')).toHaveText(readings.map((r) => shown(r.released)));
  // Each column adds up to the open orders of its reading.
  for (const [col, reading] of readings.entries()) {
    let sum = 0;
    for (const row of ['ready', 'short', 'noLastingStock', 'released']) {
      const text = await table.getByTestId(`header-last-day-row-${row}`).getByRole('cell').nth(col).innerText();
      sum += Number(text.match(/^([\d,]+) order/)![1].replace(/,/g, ''));
    }
    expect(sum, `column ${col + 1}`).toBe(reading.openOrders);
  }
  await page.keyboard.press('Escape');
});

test('header more', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', '"More" is the header of a phone.');
  test.setTimeout(150_000);
  await page.goto(pagePath);
  const more = page.getByTestId('header-more');
  const header = page.locator('header.app-header');
  await expect(more).toBeVisible({ timeout: 60_000 });

  // A confirmed reset: once the workspace has its new start, "More" is closed and the board is under it.
  await more.click();
  await expect(header).toHaveAttribute('data-folded', 'open');
  await header.getByRole('button', { name: 'Reset this workspace' }).click();
  const dialog = page.getByRole('dialog', { name: 'Reset this workspace?' });
  await dialog.getByRole('button', { name: 'Reset this workspace' }).click();
  await expect(dialog).toBeHidden({ timeout: 90_000 });
  await expect(header).toHaveAttribute('data-folded', 'closed');
  await expect(more).toHaveAttribute('aria-expanded', 'false');
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });

  // The tour, opened from "More", has the screen: "More" closes.
  await more.click();
  await expect(header).toHaveAttribute('data-folded', 'open');
  await header.getByTestId('header-tour').click();
  await expect(header).toHaveAttribute('data-folded', 'closed');
  await expect(more).toHaveAttribute('aria-expanded', 'false');
});

// The rules in force as one quiet line: each of the four facts is a button with no fill, no edge and the line's one
// grey, in light and in dark; pressed by the pointer or by Enter from the keyboard, each opens its explanation in the
// page's tooltip (the shelf life's press opens both readings instead, its explanation on hover). At 1280 by 800 the
// word "Workflow" stands beside its count.
const FACT_SENTENCE: Record<string, string> = {
  snapshot: 'The plan is calculated from the supplied data as it stood on this day; nothing after it is known.',
  priority: 'Orders take the stock one after another, in this order of priority.',
  mode: "Shortage options are ranked by Contrast's own rules; no language model is asked.",
};
const PRIORITY_SENTENCE =
  'Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead.';

/** The body of "header facts as one grey line", in one colour scheme. */
async function headerFacts(
  scheme: 'light' | 'dark',
  browser: Browser,
  baseURL: string | undefined,
  testInfo: TestInfo,
) {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop width here.');
  test.setTimeout(120_000);
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme: scheme });
  const page = await context.newPage();
  await page.goto(pagePath);
  const header = page.locator('header.app-header');
  const facts = header.getByTestId('header-rules').locator('.header-rule');
  await expect(facts).toHaveCount(4, { timeout: 60_000 });
  const answer = await (await page.request.get('api/v1/workspace')).json();
  const reading = answer.rules.shelfLifeLastDay as 'counts' | 'too_soon';
  const looks = await facts.evaluateAll((all) =>
    all.map((li) => {
      const button = li.querySelector('button');
      const l = getComputedStyle(li);
      const b = button ? getComputedStyle(button) : null;
      return {
        id: li.getAttribute('data-testid'),
        button: !!button && li.querySelectorAll('button').length === 1,
        fills: [l.backgroundColor, b?.backgroundColor],
        edge: l.borderTopWidth,
        colour: b?.color,
        line: b ? b.textDecorationLine : '',
        icons: li.querySelectorAll('svg').length,
        icon: (() => {
          const svg = li.querySelector('svg');
          if (!svg || !button) return null;
          const r = svg.getBoundingClientRect();
          return {
            hidden: svg.getAttribute('aria-hidden'),
            inButton: button.contains(svg),
            sameGrey: getComputedStyle(svg).color === getComputedStyle(button).color,
            height: r.height,
            lineHeight: button.getBoundingClientRect().height,
          };
        })(),
      };
    }),
  );
  for (const look of looks) {
    expect(look.button, `${look.id} is one button`).toBe(true);
    expect(look.fills, `${look.id} has no fill`).toEqual(['rgba(0, 0, 0, 0)', 'rgba(0, 0, 0, 0)']);
    expect(look.edge, `${look.id} has no edge`).toBe('0px');
    expect(look.icons, `${look.id} has one mark`).toBe(1);
    expect(look.icon, `${look.id}'s mark: hidden from screen readers, inside its button, in the line's grey, no taller than the line`).toEqual(
      expect.objectContaining({ hidden: 'true', inButton: true, sameGrey: true }),
    );
    expect(look.icon!.height, `${look.id}'s mark no taller than its line`).toBeLessThanOrEqual(look.icon!.lineHeight);
    expect(look.line, `${look.id} has no line under it at rest`).toBe('none');
  }
  expect(new Set(looks.map((l) => l.colour)).size, `one grey for all four: ${looks.map((l) => l.colour).join(', ')}`).toBe(1);

  // Each press opens its explanation: by the pointer, then by Enter from the keyboard on a fresh focus.
  const tooltip = page.getByRole('tooltip');
  for (const id of ['snapshot', 'priority', 'mode']) {
    const sentence =
      id === 'priority' && answer.rules.priorityRule === 'committed_placed_id' ? PRIORITY_SENTENCE : FACT_SENTENCE[id];
    const button = header.getByTestId(`header-rule-${id}`).getByRole('button');
    await button.click();
    await expect(tooltip).toHaveText(sentence);
    // While its explanation is open, the fact takes a dotted line under it.
    expect(
      await button.evaluate((el) => `${getComputedStyle(el).textDecorationLine} ${getComputedStyle(el).textDecorationStyle}`),
      `${id} is underlined with dots while open`,
    ).toBe('underline dotted');
    await page.mouse.move(0, 400);
    await expect(tooltip).toBeHidden();
    await page.keyboard.press('Escape');
  }
  for (const id of ['snapshot', 'priority', 'mode']) {
    const sentence =
      id === 'priority' && answer.rules.priorityRule === 'committed_placed_id' ? PRIORITY_SENTENCE : FACT_SENTENCE[id];
    const fresh = await context.newPage();
    await fresh.goto(pagePath);
    const button = fresh.locator('header.app-header').getByTestId(`header-rule-${id}`).getByRole('button');
    await expect(button).toBeVisible({ timeout: 60_000 });
    await button.focus();
    await fresh.keyboard.press('Enter');
    await expect(fresh.getByRole('tooltip')).toHaveText(sentence);
    await fresh.close();
  }
  // The shelf life's explanation on hover; its press opens both readings.
  const shelf = header.getByTestId('header-last-day-open');
  await shelf.hover();
  await expect(tooltip).toHaveText(CHIP_SENTENCE[reading]);
  await shelf.click();
  await expect(page.getByRole('dialog', { name: "The shelf life's last day, read both ways" })).toBeVisible();
  await page.keyboard.press('Escape');

  // At 1280 the Workflow entry shows its word beside its count.
  const word = header.getByTestId('workflow-entry').getByText('Workflow', { exact: true });
  await expect(word).toBeVisible();
  // Seen, not only kept for a screen reader in a box of one pixel.
  expect((await word.boundingBox())!.width).toBeGreaterThan(20);
  await context.close();
}

test('header facts as one grey line in light', async ({ browser, baseURL }, testInfo) => {
  await headerFacts('light', browser, baseURL, testInfo);
});

test('header facts as one grey line in dark', async ({ browser, baseURL }, testInfo) => {
  await headerFacts('dark', browser, baseURL, testInfo);
});
