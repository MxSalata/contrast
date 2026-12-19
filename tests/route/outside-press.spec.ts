import { test, expect, type Browser, type Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// A press outside what is open, on a real instance through the real gateway, in Chromium, Firefox and WebKit at 1280 by
// 800. The views that are only read ("Late deliveries by supplier", "Next lot to use", and the dashboard's picture where
// the start serves one) close on a press on the dimmed page around them: the address goes back to the board and the
// focus to the row of the Contest tasks that opened them. The release review, the reset's confirmation and the humidity
// alerts close on the same press as their Cancel does, and nothing is released or reset.
// Nothing is released, reset or decided.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const isPhone = (name: string) => /phone/.test(name);

function readJson(name: string) {
  const file = join(referenceDir, name);
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}
const demoPosition = () => (readJson('extras.json') as { demonstrationOrder: { position: number } }).demonstrationOrder.position;

/** The page open, the start row drawn and the board's first reads over, so nothing is still "Checking.". */
async function openBoard(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId(`order-row-${demoPosition()}`)).toBeAttached({ timeout: 120_000 });
  await expect
    .poll(() => page.evaluate(() => document.body.innerText.includes('Checking.')), { timeout: 240_000, intervals: [1_000] })
    .toBe(false);
}

async function deskPage(browser: Browser, baseURL: string | undefined) {
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  const page = await context.newPage();
  await openBoard(page);
  return { context, page };
}

/** A press on the dimmed page beside the open dialog: left of its box, halfway down the screen. */
async function pressBeside(page: Page, dialog: ReturnType<Page['getByRole']>) {
  const box = (await dialog.boundingBox())!;
  expect(box.x, 'room beside the dialog').toBeGreaterThan(12);
  await page.mouse.click(Math.max(4, box.x / 2), 400);
}

const tail = (page: Page) => new URL(page.url()).hash;

test('read-only views close on a press outside, back to the board, the focus on the row that opened them', async ({ browser, baseURL }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'At the desk size only.');
  test.setTimeout(300_000);
  const { context, page } = await deskPage(browser, baseURL);
  try {
    for (const [task, name] of [
      ['contest-task-suppliers', 'Late deliveries by supplier'],
      ['contest-task-next-lot', 'Next lot to use'],
    ] as const) {
      const opener = page.getByTestId(task);
      await opener.click();
      const dialog = page.getByRole('dialog', { name });
      await expect(dialog).toBeVisible({ timeout: 30_000 });
      expect(tail(page)).toMatch(/suppliers|next-lot/);
      await page.waitForTimeout(400);
      await pressBeside(page, dialog);
      await expect(dialog).toBeHidden({ timeout: 10_000 });
      await expect.poll(() => tail(page), { message: `the address back to the board after ${name}` }).not.toMatch(/suppliers|next-lot/);
      await expect(opener, `the focus back on "${name}"`).toBeFocused({ timeout: 5_000 });
    }
    // The dashboard's picture, where the start serves one (else the row opens the product's own dashboard).
    const dashboard = page.getByTestId('contest-task-dashboard');
    if ((await dashboard.getAttribute('href'))?.includes('#/dashboard')) {
      await dashboard.click();
      const dialog = page.getByRole('dialog', { name: 'Picture of the IRIS BI dashboard' });
      await expect(dialog).toBeVisible({ timeout: 30_000 });
      await page.waitForTimeout(400);
      await pressBeside(page, dialog);
      await expect(dialog).toBeHidden({ timeout: 10_000 });
      await expect(dashboard).toBeFocused({ timeout: 5_000 });
    }
  } finally {
    await context.close();
  }
});

test('the release review, the reset and the humidity alerts close on a press outside as their Cancel does, recording nothing', async ({ browser, baseURL }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'At the desk size only.');
  test.setTimeout(300_000);
  const { context, page } = await deskPage(browser, baseURL);
  try {
    const state = async () => {
      const answer = await (await page.request.get(`${pagePath}api/v1/workspace`)).json();
      const board = await (await page.request.get(`${pagePath}api/v1/board?tab=released`)).json();
      return { generation: answer.context.generation as number, released: board.tabs.released as number };
    };
    const before = await state();

    await page.getByTestId('review-today').click();
    const review = page.getByTestId('release-preview');
    await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 60_000 });
    await page.waitForTimeout(400);
    await pressBeside(page, review);
    await expect(review, 'the release review closes as its Discard does').toBeHidden({ timeout: 10_000 });

    await page.getByTestId('header-reset').click();
    const reset = page.getByRole('dialog', { name: 'Reset this workspace?' });
    await expect(reset).toBeVisible({ timeout: 10_000 });
    await page.waitForTimeout(400);
    await pressBeside(page, reset);
    await expect(reset, 'the reset closes as its Keep working does').toBeHidden({ timeout: 10_000 });

    await page.getByTestId('contest-task-humidity').click();
    const humidity = page.getByTestId('humidity-panel');
    await expect(humidity).toBeVisible({ timeout: 30_000 });
    await page.waitForTimeout(400);
    await pressBeside(page, humidity);
    await expect(humidity, 'the humidity alerts close as their Close does').toBeHidden({ timeout: 10_000 });
    expect(await state(), 'nothing released and no reset').toEqual(before);
  } finally {
    await context.close();
  }
});
