import { expect, test } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

test('keeps the open picture compact and its balance numbers separate', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(`./#/shortages/${episodeId}`);
  // The picture stands under its closed heading, opened by its summary.
  const toggle = page.getByTestId('fold-stock-summary');
  await expect(toggle).toBeVisible();
  await toggle.click();
  const picture = page.locator('.sh-picture');
  await expect(picture.locator('.sh-stock-bar')).toBeVisible();
  expect((await picture.boundingBox())!.height).toBeLessThanOrEqual(230);
  for (const chip of await picture.locator('.sh-shipment-chips button').all()) {
    expect((await chip.boundingBox())!.height).toBeLessThanOrEqual(36);
  }
  const cost = picture.locator('.sh-cost-number');
  const gain = picture.locator('.sh-balance .sh-picture-ready');
  if (await cost.count()) {
    const label = (await cost.boundingBox())!;
    const positive = (await gain.boundingBox())!;
    expect(positive.x - label.x - label.width).toBeGreaterThanOrEqual(4);
  }
  await page.getByRole('button', { name: /^\+\d+ more$/ }).click();
  await picture.locator('.sh-shipment-chips button[aria-pressed]').nth(5).click();
  await page.getByRole('button', { name: 'Fewer shipments' }).click();
  expect((await picture.boundingBox())!.height).toBeLessThanOrEqual(230);
  const bar = picture.locator('.sh-balance-cost > span');
  await bar.evaluate((el) => { el.style.width = '1px'; });
  if (await cost.count()) {
    const label = (await cost.boundingBox())!;
    expect(label.x + label.width).toBeLessThan((await bar.boundingBox())!.x);
  }
  await page.setViewportSize({ width: 800, height: 800 });
  expect((await picture.locator('.sh-stock-bar').boundingBox())!.height).toBe(36);
  for (const segment of await picture.locator('.sh-stock-bar > span').all()) {
    expect((await segment.boundingBox())!.height).toBe(16);
  }
});

// The advice, read from the shortage route's own answer: while the shortage waits for a decision, a question at the top
// of the view names the option the rules put first and its shipment, and where that shipment makes no ready order short
// the sentence under it says so; the tiles show that shipment's figures first, gained, lost and net together, then
// those of the shipment the picture has picked (the first one past its promised date), each under a line that names
// it, and the option cards follow the tiles directly. Nothing is decided here.
test('says what to do first and leads the tiles with the shipment the rules recommend', async ({ page }) => {
  // The ranking may take up to two minutes on a start under a minute old: the test's own time covers that wait.
  test.setTimeout(180_000);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(`./#/shortages/${episodeId}`);
  await expect(page.getByTestId('option-cards')).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('proposal-source')).toBeVisible({ timeout: 120_000 });
  const read = await page.request.get(`api/v1/shortages/${episodeId}`);
  expect(read.status(), 'the shortage route answers').toBe(200);
  const d = await read.json();
  type Ship = {
    shipmentId: string;
    supplierName: string;
    pastCommitted: boolean;
    lines: { partId: string; quantity: number }[];
    whatItFrees: { computed: boolean; ordersGained: number | null; ordersLost: number | null; gainedDueNow?: number | null };
  };
  const inbound: Ship[] = d.evidence.inbound;
  const options: { optionId: string; shipmentId: string | null; legal: boolean }[] = d.shortage.decisionIssue.options;
  const decided: string | null = d.shortage.actionOutstanding?.optionId ?? null;
  const lead = options.find((o) => o.optionId === (decided ?? d.evidence.rulesPick))!;
  const ship = inbound.find((s) => s.shipmentId === lead.shipmentId)!;
  const late = inbound.find((s) => s.pastCommitted) ?? inbound[0];
  const qty = (s: Ship) => s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);
  const count = (n: number) => n.toLocaleString('en-GB');
  const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');
  const e = ship.whatItFrees;
  const action = page.getByTestId('shortage-action');
  if (d.shortage.state === 'decision_required' && !decided) {
    // The question's names are the answer's: the shipment's supplier and quantity; the sentence under it says that
    // the shipment loses no ready order, where its effect says so.
    await expect(action).toBeVisible();
    await expect(page.getByTestId('shortage-question')).toHaveText(
      new RegExp(`^Ask the dock first: have ${ship.supplierName}' ${count(qty(ship))} packs of candy canes, .+, arrived\\?$`),
    );
    if (e.ordersLost === 0) await expect(page.getByTestId('shortage-aim')).toContainText('with none lost');
    // Under it, the rule in words, only where the answer shows the asked shipment is the one the rules ask about first:
    // every effect worked out, none of its own lost, and the most orders due now of the shipments that lose none.
    const dueNow = (s: Ship) => s.whatItFrees.gainedDueNow ?? null;
    const firstRule =
      lead.optionId === 'ask_dock' &&
      inbound.every((s) => s.whatItFrees.computed && s.whatItFrees.ordersLost !== null) &&
      e.ordersLost === 0 &&
      (dueNow(ship) ?? 0) > 0 &&
      inbound
        .filter((s) => s.whatItFrees.ordersLost === 0)
        .every((s) => dueNow(s) !== null && dueNow(s)! <= dueNow(ship)!);
    const rule = page.getByTestId('shortage-rule');
    if (firstRule)
      await expect(rule).toHaveText(
        'The rules ask first about the delivery that makes the most orders due now ready without making a ready order short.',
      );
    else await expect(rule).toHaveCount(0);
    await expect(action).not.toContainText('What to do first');
  } else await expect(action).toHaveCount(0);
  const tiles = page.getByTestId('shortage-result');
  if (ship.shipmentId !== late.shipmentId) {
    await expect(tiles.getByTestId('result-lead-caption')).toContainText(`${count(qty(ship))} packs ${ship.supplierName}, `);
    await expect(tiles.getByTestId('result-lead-caption')).toContainText(' · recommended by the rules');
    await expect(tiles.getByTestId('lead-gained')).toHaveText(`+${count(e.ordersGained!)}`);
    await expect(tiles.getByTestId('lead-net')).toHaveText(signed(e.ordersGained! - e.ordersLost!));
    await expect(tiles.getByTestId('result-shown-caption')).toContainText(`${count(qty(late))} packs ${late.supplierName}, `);
    const l = late.whatItFrees;
    await expect(tiles.getByTestId('result-net')).toHaveText(signed(l.ordersGained! - l.ordersLost!));
  }
  // The option cards follow the tiles directly: nothing stands between them but their own heading.
  const gap = await page.evaluate(() => {
    const t = document.querySelector('[data-testid="shortage-result"]')!.getBoundingClientRect();
    const c = document.querySelector('[data-testid="option-cards"]')!.getBoundingClientRect();
    return c.top - t.bottom;
  });
  expect(gap, 'the options directly under the tiles').toBeLessThanOrEqual(80);
  expect(gap).toBeGreaterThanOrEqual(0);
});
