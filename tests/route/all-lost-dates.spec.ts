import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// Above the list "All 9" opens, on a real start: the day the first of the ready orders the late shipment makes short
// ships, and the deliveries of the ingredient they lack that the calendar expects before that day, said as expected,
// not stock. The first line is held to the list's own first row; the second to the shortage's and the calendar's
// answers, read here from the API. No figure or date is written in this file. Pictures of the open list, light and
// dark, at 1280 by 800, and the figures read, go to the run's output folder.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

type Order = { committedShipDate: string; shortOf: { partId: string; partName: string }[] };
type Inbound = { whatItFrees: { lostOrders: { total: number; more: number; orders: Order[] } | null } };
type OnTheWay = { day: string | null; pastCommitted: boolean; lines: { partId: string; quantity: number }[] };

test('above "All 9": when the first of them ships, and what of the ingredient they lack is expected before then', async ({
  page,
  request,
}, info) => {
  test.skip(info.project.name !== 'desktop', 'one size is enough for two lines of words');
  const episodeId = await candyCanesEpisode(request);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(pagePath);
  await page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' })
    .click();
  await expect(page.getByTestId('compare-table')).toBeVisible({ timeout: 120_000 });
  const cell = page.getByTestId('result-lost');
  const open = cell.getByTestId('all-lost-open');
  await expect(open).toBeVisible({ timeout: 60_000 });
  const lost = Number(await cell.locator('.cmp-fig').textContent());
  await open.click();
  const region = page.getByTestId('all-lost');
  await expect(region).toBeVisible();

  // The first line: the ship date of the list's first row, which is in ship-date order.
  const firstRow = page.getByTestId('all-lost-table').locator('tbody tr').first();
  const firstRowDate = (await firstRow.locator('td').nth(1).textContent())!;
  await expect(region.getByTestId('all-lost-first')).toHaveText(
    `The first of these ${lost} ships on ${firstRowDate}.`,
  );

  // The second line, from the answers: the shipment whose list holds that many orders, the one ingredient they lack, and
  // the calendar's shipments of it expected before the earliest ship date.
  const detail = await (await request.get(`api/v1/shortages/${episodeId}`)).json();
  const ship = (detail.evidence.inbound as Inbound[]).find(
    (s) => s.whatItFrees.lostOrders?.total === lost && s.whatItFrees.lostOrders.more === 0,
  )!;
  expect(ship, 'a shipment on the shortage lists every order the cell counts').toBeTruthy();
  const orders = ship.whatItFrees.lostOrders!.orders;
  const part = orders[0].shortOf[0];
  expect(orders.every((o) => o.shortOf.length === 1 && o.shortOf[0].partId === part.partId)).toBe(true);
  const first = orders.map((o) => o.committedShipDate).sort()[0];
  const calendar = await request.get(`api/v1/calendar?part=${encodeURIComponent(part.partId)}`);
  expect(calendar.status(), 'GET /calendar answers 200').toBe(200);
  const carrying = ((await calendar.json()).shipments as OnTheWay[]).filter((s) =>
    s.lines.some((l) => l.partId === part.partId),
  );
  expect(carrying.every((s) => !!s.day), 'every shipment of it has an expected day').toBe(true);
  const early = carrying.filter((s) => s.day! < first);
  const quantity = early.reduce(
    (n, s) => n + s.lines.filter((l) => l.partId === part.partId).reduce((m, l) => m + l.quantity, 0),
    0,
  );
  const pastPromised = early.filter((s) => s.pastCommitted).length;
  const line = region.getByTestId('all-lost-before');
  await expect(line).toBeVisible({ timeout: 30_000 });
  const text = (await line.textContent())!;
  if (early.length === 0) {
    expect(text).toMatch(/^No delivery of .+ is expected before then\.$/);
  } else {
    const said =
      /^Before then, ([\d,]+) deliver(?:y|ies) of .+ (?:is|are) expected, ([\d,]+) packs?: expected, not stock\./;
    const late = /(?: ([\d,]+) of them (?:is past its|are past their) promised date\.| It is past its promised date\.)?$/;
    const m = new RegExp(said.source + late.source).exec(text);
    expect(m, text).not.toBeNull();
    const num = (s: string | undefined) => Number((s ?? '0').replace(/,/g, ''));
    expect(num(m![1])).toBe(early.length);
    expect(num(m![2])).toBe(quantity);
    expect(m![3] !== undefined ? num(m![3]) : text.endsWith('It is past its promised date.') ? 1 : 0).toBe(
      pastPromised,
    );
  }
  // Nothing in it says the deliveries make the orders whole.
  expect(text).not.toMatch(/sav|cover|enough|in time|whole|solve/i);

  const dir = join(process.env.CONTRAST_ROUTE_OUTPUT || info.outputDir, 'all-lost-dates');
  mkdirSync(dir, { recursive: true });
  writeFileSync(
    join(dir, 'figures.json'),
    JSON.stringify(
      {
        lost,
        firstShipDate: first,
        part: part.partName,
        expectedBefore: { shipments: early.length, quantity, pastPromised, days: early.map((s) => s.day) },
        lines: [await region.getByTestId('all-lost-first').textContent(), text],
      },
      null,
      2,
    ),
  );
  await region.scrollIntoViewIfNeeded();
  for (const scheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme: scheme });
    await page.screenshot({ path: join(dir, `open-list-${scheme}.png`) });
  }
});
