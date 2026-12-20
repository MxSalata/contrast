import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Page, type Request } from '@playwright/test';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// "See Monday" on a fresh start: the quiet link in the right column, under the contest's tasks, opens a sheet with the
// next working day previewed, worked out only when it is opened and recording nothing. Its two rows are the orders due
// on Friday 11 December and on Monday 14 December with nothing received, ready and short, and its sentence says what
// waiting costs: the orders ready today that are short on Monday, and the ingredient that stops them. Escape closes it
// and the focus goes back to the link; the board keeps its day. On a desk in both colour schemes, and at the phone's
// width. Every figure is read by key from the reference calculation's outputs in tests/reference/ or from the instance's
// own answer; the words are the page's own, held here.

const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const reference = (name: string) => JSON.parse(readFileSync(join(referenceDir, name), 'utf8'));
const KEY = 'mantine-color-scheme-value';

type Groups = Record<string, Record<string, { orders: number }>>;

/** The orders overdue or due on the day of a reference table, as "due ready short". */
function dueOn(groups: Groups): string[] {
  const sum = (state: string) => groups.overdue[state].orders + groups.today[state].orders;
  const due = ['ready', 'short', 'no_lasting_stock', 'released'].reduce((n, s) => n + sum(s), 0);
  return [due, sum('ready'), sum('short')].map((n) => n.toLocaleString('en-US'));
}

/** The reference's Friday and Monday, and the orders ready on Friday and short on Monday. */
function referenceDays() {
  const extras = reference('extras.json');
  const monday = extras.mondayNothingReceived;
  const lost = (monday.againstFriday.orders as { from: string; to: string; blockingParts: string[] }[]).filter(
    (o) => o.from === 'ready' && o.to === 'short',
  );
  const parts = [...new Set(lost.flatMap((o) => o.blockingParts))];
  return {
    friday: dueOn(extras.fridayStatesByDueGroup),
    monday: dueOn(monday.statesByDueGroup),
    lost: lost.length,
    parts,
    planningDate: extras.meta.planningDate as string,
    mondayDate: extras.meta.mondayPlanningDate as string,
  };
}

/** Writes a picture of the page into the run's output folder. */
async function picture(page: Page, name: string) {
  const dir = join(process.env.CONTRAST_ROUTE_OUTPUT || test.info().outputDir, 'day-ahead');
  mkdirSync(dir, { recursive: true });
  await page.screenshot({ path: join(dir, `${name}.png`) });
}

/**
 * Opens the page and the sheet, holding the reads and changes it makes; returns the link and the board as it was just
 * before the link was pressed.
 */
async function openSheet(page: Page, reads: string[], changes: Request[]) {
  page.on('request', (r) => {
    const path = new URL(r.url()).pathname;
    if (path.endsWith('/days/next')) reads.push(path);
    if (r.method() !== 'GET' && !path.endsWith('/workspace')) changes.push(r);
  });
  await page.goto('./');
  const link = page.getByTestId('day-ahead-open');
  await link.waitFor({ state: 'attached', timeout: 60_000 });
  await link.scrollIntoViewIfNeeded();
  await expect(link).toContainText('See Monday');
  await expect(link).toContainText('What waiting a day costs. Nothing is recorded.');
  expect(await link.evaluate((el) => !!el.closest('.app-tasks-cell')), 'the link is in the right column').toBe(true);
  expect(reads, 'nothing is worked out before the link is pressed').toEqual([]);
  const before = await (await page.request.get('./api/v1/board')).json();
  await link.click();
  return { link, before };
}

for (const scheme of ['dark', 'light'] as const) {
  test(`"See Monday" opens the next working day with the reference's figures, recording nothing, in the ${scheme} scheme`, async ({
    page,
    isMobile,
  }) => {
    test.skip(isMobile, 'the phone has its own test');
    await page.addInitScript(([key, value]) => localStorage.setItem(key, value), [KEY, scheme]);
    const reads: string[] = [];
    const changes: Request[] = [];
    const { link, before } = await openSheet(page, reads, changes);
    const want = referenceDays();
    const sheet = page.getByTestId('day-ahead');
    const table = sheet.getByTestId('day-ahead-table');
    await expect(table).toBeVisible({ timeout: 60_000 });
    expect(reads).toHaveLength(1);
    await expect(page.getByRole('dialog')).toHaveAccessibleName('Monday 14 December, before anything arrives');
    await expect(table.getByRole('columnheader')).toHaveText(['Day', 'Due', 'Ready', 'Short']);
    const today = table.getByTestId('day-ahead-row-today');
    const next = table.getByTestId('day-ahead-row-next');
    await expect(today.getByRole('rowheader')).toHaveText('Friday 11 December (today)');
    await expect(next.getByRole('rowheader')).toHaveText('Monday 14 December, nothing received');
    expect(await today.getByRole('cell').allInnerTexts()).toEqual(want.friday);
    expect(await next.getByRole('cell').allInnerTexts()).toEqual(want.monday);
    expect(want.friday).toEqual(['97', '94', '3']);
    expect(want.monday).toEqual(['140', '117', '23']);
    expect(want.lost).toBe(11);
    expect(want.parts).toEqual(['PART004']);
    // The sentence names the orders that fall due by Monday, which is why Monday's Ready can be higher than today's.
    const more = Number(want.monday[0]) - Number(want.friday[0]);
    expect(more).toBe(43);
    await expect(sheet.getByTestId('day-ahead-cost')).toHaveText(
      `Waiting until Monday costs ${want.lost} of today's ready orders their gingerbread cookies; Monday's row also counts the ${more} more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.`,
    );
    // The answer the sheet drew is the instance's own.
    const answer = await (await page.request.get('./api/v1/days/next')).json();
    expect([answer.today.date, answer.next.date]).toEqual([want.planningDate, want.mondayDate]);
    expect(answer.becomeShort.orders).toBe(want.lost);
    expect(answer.recorded).toBe(false);
    const axe = await new AxeBuilder({ page }).include('[data-testid="day-ahead"]').analyze();
    expect(axe.violations.map((v) => `${v.id}: ${v.help}`)).toEqual([]);
    await picture(page, `sheet-${scheme}`);

    await page.keyboard.press('Escape');
    await expect(table).toBeHidden();
    await expect(link).toBeFocused();
    expect(changes.map((r) => `${r.method()} ${new URL(r.url()).pathname}`), 'nothing is sent but reads').toEqual([]);
    const after = await (await page.request.get('./api/v1/board')).json();
    expect(after.context.planningDate).toBe(before.context.planningDate);
    expect(after.context.planId).toBe(before.context.planId);
    expect(JSON.stringify(after.summary)).toBe(JSON.stringify(before.summary));
    await picture(page, `closed-${scheme}`);
  });
}

test('"See Monday" opens at the phone\'s width, inside the window', async ({ page, isMobile }) => {
  test.skip(!isMobile, 'the desk has its own tests');
  const reads: string[] = [];
  const changes: Request[] = [];
  await openSheet(page, reads, changes);
  const table = page.getByTestId('day-ahead-table');
  await expect(table).toBeVisible({ timeout: 60_000 });
  const width = page.viewportSize()!.width;
  const box = (await page.getByTestId('day-ahead').boundingBox())!;
  expect(box.x).toBeGreaterThanOrEqual(0);
  expect(box.x + box.width).toBeLessThanOrEqual(width + 1);
  const scrolls = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
  expect(scrolls, 'nothing runs past the window sideways').toBe(false);
  const inside = await table.evaluate((el) => {
    const body = el.closest('.mantine-Drawer-body') as HTMLElement;
    const right = body.getBoundingClientRect().right + 1;
    return body.scrollWidth <= body.clientWidth && el.getBoundingClientRect().right <= right;
  });
  expect(inside, 'the table stays inside the sheet, which does not scroll sideways').toBe(true);
  expect(await table.getByTestId('day-ahead-row-next').getByRole('cell').allInnerTexts()).toEqual(referenceDays().monday);
  await picture(page, 'sheet-phone');
});
