import { expect, test, type Page, type Request } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

// The shelf life's last day both ways, on a fresh start of either value of CONTRAST_SHELF_LIFE_LAST_DAY: the header's
// shelf-life chip opens both readings side by side, worked out only when it is opened and recording nothing, on a desk
// and at 390 px; the next lot of gingerbread cookies gives the other reading's lot on its own answer; the priority
// rule's explanation says what the start can choose; "Next lot to use", opened with no ingredient named, opens on the
// instance's own next-lot example, gingerbread cookies, with each reading's lot on a row of its own, and the mark of
// the 21st day follows the lot that expires on it. Every figure and lot is read by key from the reference calculation's
// outputs in tests/reference/ or from the instance's own answer; the words are the page's own, held here.

const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const reference = (name: string) => JSON.parse(readFileSync(join(referenceDir, name), 'utf8'));

type Reading = 'counts' | 'too_soon';
type StateCounts = { orders: number; baskets: number };
interface LotExample {
  label: string;
  example: {
    partId: string;
    quantity: number;
    requestedShipDate: string | null;
    boundary: string;
    candidates: { lotId: string; expiry: string }[];
    skipped: { lotId: string; expiry: string }[];
  };
}

/** The reading the workspace was started with, from its own answer. */
async function inForce(page: Page): Promise<Reading> {
  const answer = await page.request.get('./api/v1/workspace');
  expect(answer.ok()).toBe(true);
  return (await answer.json()).rules.shelfLifeLastDay;
}

/** The reference's open orders by state under each reading: ready in orders and baskets, short and too soon in orders. */
function referenceCounts(): Record<Reading, { ready: StateCounts; short: number; noLastingStock: number }> {
  // The reference is worked out under one reading (the start's default) and names the other, whose plan it also holds.
  const all = reference('extras.json').fridayStatesByDueGroup.all;
  const cross = reference('board.json').crossChecks;
  const other = cross.otherReadingV2;
  const own = { ready: all.ready, short: all.short.orders, noLastingStock: all.no_lasting_stock.orders };
  const others = {
    ready: { orders: other.ready, baskets: other.readyBaskets },
    short: other.blockedByCause.onlyTakenByEarlierOrders,
    noLastingStock: other.blockedByCause.onlyShelfLife + other.blockedByCause.both,
  };
  return cross.otherReading === 'counts' ? { counts: others, too_soon: own } : { counts: own, too_soon: others };
}

/**
 * The gingerbread cookies' lot that expires on the last day for one unit shipping on the planning date, and the next
 * lot after it: the first a lot when the last day counts takes, the second when it does not. Read from the reference's
 * example of that request, under whichever reading the reference follows.
 */
function gingerbreadLots() {
  const found = (reference('extras.json').lotExamples as LotExample[]).find(
    (e) =>
      e.label === 'friday' &&
      e.example.partId === 'PART004' &&
      e.example.quantity === 1 &&
      e.example.requestedShipDate === null,
  );
  expect(found, 'the reference works the guide request').toBeTruthy();
  const e = found!.example;
  const all = [...e.candidates, ...e.skipped].sort((a, b) => a.expiry.localeCompare(b.expiry));
  const onTheDay = all.find((l) => l.expiry.slice(0, 10) === e.boundary)!;
  const next = e.candidates.find((l) => l.lotId !== onTheDay.lotId)!;
  expect(onTheDay, 'a lot of the example expires on its boundary day').toBeTruthy();
  return [onTheDay, next] as const;
}

const orders = (n: number) => `${n.toLocaleString('en-US')} orders`;

/** Presses the shelf-life chip and holds both readings against the reference, then closes them; width 390 for a phone's. */
async function bothReadings(page: Page, width?: number) {
  if (width) await page.setViewportSize({ width, height: 844 });
  const reads: string[] = [];
  const changes: Request[] = [];
  page.on('request', (r) => {
    const path = new URL(r.url()).pathname;
    if (path.endsWith('/rules/last-day')) reads.push(path);
    if (r.method() !== 'GET' && !path.endsWith('/workspace')) changes.push(r);
  });
  await page.goto('./');
  const reading = await inForce(page);
  const more = page.getByTestId('header-more');
  const chip = page.getByTestId('header-last-day-open');
  await chip.waitFor({ state: 'attached', timeout: 60_000 });
  if (await more.isVisible()) await more.click();
  await expect(chip).toHaveText(`Shelf life: 21 days, last day ${reading === 'counts' ? 'counts' : 'does not count'}`);
  expect(reads, 'nothing is worked out before the chip is pressed').toEqual([]);

  await chip.click();
  const panel = page.getByTestId('header-last-day');
  await expect(panel).toBeVisible();
  const table = panel.getByTestId('header-last-day-table');
  await expect(table).toBeVisible({ timeout: 60_000 });
  expect(reads).toHaveLength(1);

  const want = referenceCounts();
  for (const column of ['counts', 'too_soon'] as const) {
    const heading = table.getByTestId(`header-last-day-${column}`);
    await expect(heading).toContainText(column === 'counts' ? 'Last day counts' : 'Last day does not count');
    if (column === reading) await expect(heading).toContainText('In force');
    else await expect(heading).not.toContainText('In force');
  }
  const cells = async (row: string) => table.getByTestId(`header-last-day-row-${row}`).getByRole('cell').allInnerTexts();
  const ready = await cells('ready');
  expect(ready).toEqual(
    (['counts', 'too_soon'] as const).map(
      (c) => `${orders(want[c].ready.orders)} · ${want[c].ready.baskets.toLocaleString('en-US')} baskets`,
    ),
  );
  const short = await cells('short');
  const tooSoon = await cells('noLastingStock');
  (['counts', 'too_soon'] as const).forEach((c, i) => {
    expect(short[i]).toContain(orders(want[c].short));
    expect(tooSoon[i]).toContain(orders(want[c].noLastingStock));
  });
  // The gingerbread lot on the last day: its own id when the last day counts, the next candidate when it does not.
  const [onTheDay, next] = gingerbreadLots();
  const lot = table.getByTestId('header-last-day-lot-PART004');
  await expect(lot).toContainText('Next lot of Gingerbread Cookies (10 ct)');
  expect(await lot.getByRole('cell').allInnerTexts()).toEqual([onTheDay.lotId.slice(0, 8), next.lotId.slice(0, 8)]);
  await expect(panel.getByTestId('header-last-day-setting')).toHaveText(
    `This workspace: last day ${reading === 'counts' ? 'counts' : 'does not count'}. The start chooses with CONTRAST_SHELF_LIFE_LAST_DAY=counts or too_soon.`,
  );
  // The panel fits the window, on a phone too.
  const box = (await panel.boundingBox())!;
  const viewport = page.viewportSize()!;
  expect(box.x).toBeGreaterThanOrEqual(0);
  expect(box.x + box.width).toBeLessThanOrEqual(viewport.width);

  await page.keyboard.press('Escape');
  await expect(panel).toBeHidden();
  expect(changes.map((r) => `${r.method()} ${r.url()}`)).toEqual([]);
}

test('the shelf-life chip opens both readings side by side, worked out when opened, recording nothing', async ({ page }) => {
  test.setTimeout(120_000);
  await bothReadings(page);
});

test('the shelf-life chip opens both readings at 390 px, inside the window', async ({ page }) => {
  test.setTimeout(120_000);
  await bothReadings(page, 390);
});

test('the next lot of gingerbread cookies gives the other reading of the last day on its answer', async ({ page }) => {
  test.setTimeout(120_000);
  await page.goto('./#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
  const reading = await inForce(page);
  const [onTheDay, next] = gingerbreadLots();
  const [mine, theirs] = reading === 'counts' ? [onTheDay, next] : [next, onTheDay];
  const day = (expiry: string) =>
    new Date(`${expiry.slice(0, 10)}T12:00:00Z`).toLocaleDateString('en-GB', {
      day: 'numeric',
      month: 'short',
      year: 'numeric',
      timeZone: 'UTC',
    });
  await expect(page.getByTestId('next-lot-line')).toContainText(`Use lot ${mine.lotId.slice(0, 8)} next`, {
    timeout: 60_000,
  });
  // The other reading's lot on its own row of the table of both readings, the reading in force marked on the answer's.
  const row = page.getByTestId(`next-lot-reading-${reading === 'counts' ? 'too_soon' : 'counts'}`);
  await expect(row.getByRole('cell').first()).toHaveText(
    new RegExp(`^${theirs.lotId.slice(0, 8)}( expires on the 21st day)?$`),
  );
  await expect(row.getByRole('cell').last()).toHaveText(day(theirs.expiry));
  await expect(row).toHaveAttribute('data-in-force', 'false');
  await expect(page.getByTestId(`next-lot-reading-${reading}`)).toHaveAttribute('data-in-force', 'true');
});

test("the priority rule's explanation says what the start can choose", async ({ page, isMobile }) => {
  test.skip(isMobile, 'the explanation opens on hover; a phone folds the rules behind More');
  await page.goto('./');
  const chip = page.getByTestId('header-rule-priority');
  await expect(chip).toBeVisible({ timeout: 60_000 });
  await chip.hover();
  await expect(page.getByRole('tooltip')).toHaveText(
    'Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead.',
  );
});

test('"Next lot to use" opens on the instance\'s own next-lot example, gingerbread cookies, with a row for each reading', async ({
  page,
}) => {
  test.setTimeout(120_000);
  await page.goto('./#/next-lot');
  const reading = await inForce(page);
  // The ingredient the workspace's own example names, and its name in the reference.
  const workspace = await (await page.request.get('./api/v1/workspace')).json();
  const part = new URLSearchParams(String(workspace.links.lotApiExample).split('?')[1]).get('part');
  const name = (reference('board.json').parts as { part: string; name: string }[]).find((p) => p.part === part)!.name;
  expect(name).toMatch(/^Gingerbread Cookies/);
  const view = page.getByRole('dialog', { name: 'Next lot to use' });
  await expect(view.getByTestId('next-lot-request')).toHaveText(new RegExp(`^${name.replace(/[()]/g, '\\$&')} · 1 unit · ship `), {
    timeout: 60_000,
  });
  // Both readings, a row each in a fixed order, the reading in force marked, the lot on the 21st day marked.
  const [onTheDay, next] = gingerbreadLots();
  const table = view.getByTestId('next-lot-readings');
  await expect(table).toBeVisible();
  await expect(view.getByRole('heading', { name: 'Each reading of the 21st day' })).toBeVisible();
  const counts = table.getByTestId('next-lot-reading-counts');
  const tooSoon = table.getByTestId('next-lot-reading-too_soon');
  await expect(counts.getByRole('rowheader')).toHaveText(`Last day counts${reading === 'counts' ? ' in force' : ''}`);
  await expect(tooSoon.getByRole('rowheader')).toHaveText(
    `Last day does not count${reading === 'too_soon' ? ' in force' : ''}`,
  );
  await expect(counts.getByRole('cell').first()).toHaveText(`${onTheDay.lotId.slice(0, 8)} expires on the 21st day`);
  await expect(tooSoon.getByRole('cell').first()).toHaveText(next.lotId.slice(0, 8));
  await expect(view.getByTestId('next-lot-in-force')).toHaveCount(1);
  // The table fits the view, on a phone too.
  const box = (await table.boundingBox())!;
  expect(box.x).toBeGreaterThanOrEqual(0);
  expect(box.x + box.width).toBeLessThanOrEqual(page.viewportSize()!.width);
});

test('"Next lot to use" marks the lot that expires on the 21st day, not the last lot, where a reading takes several', async ({
  page,
}) => {
  test.setTimeout(120_000);
  // The workspace's own example ingredient; the lot of it that expires on the last day itself, read from the answer.
  const workspace = await (await page.request.get('./api/v1/workspace')).json();
  const part = new URLSearchParams(String(workspace.links.lotApiExample).split('?')[1]).get('part')!;
  const one = await (await page.request.get(`./api/v1/lots/next?part=${part}&quantity=1`)).json();
  type Lot = { lotId: string; expiry: string | null; freeQuantity: number };
  const onTheDay = ([...one.candidates, ...one.skipped] as Lot[]).find(
    (l) => l.expiry?.slice(0, 10) === String(one.boundary).slice(0, 10),
  );
  expect(onTheDay, 'a lot expires on the 21st day').toBeTruthy();
  expect(onTheDay!.freeQuantity).toBeGreaterThan(0);
  // One unit more than that lot holds free, so the reading that lets that day ship takes it and a later lot.
  await page.goto(`./#/next-lot?part=${part}&quantity=${onTheDay!.freeQuantity + 1}&shipDate=${one.shipDate}`);
  const view = page.getByRole('dialog', { name: 'Next lot to use' });
  const counts = view.getByTestId('next-lot-reading-counts');
  await expect(counts.getByRole('cell').first()).toHaveText(
    new RegExp(`^${onTheDay!.lotId.slice(0, 8)} expires on the 21st day(, [0-9a-f]{8})+$`),
    { timeout: 60_000 },
  );
  await expect(view.getByTestId('next-lot-on-the-day')).toHaveCount(1);
});
