import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test, type APIRequestContext } from '@playwright/test';
import {
  EXPIRY_DAY,
  EXPIRY_MONTH,
  EXPIRY_YEAR,
  RECEIPT_IN_PRODUCT,
  cellDate,
  recordedLinePattern,
  type ReceiptChange,
  type ReceiptView,
} from './page-words';

// The receipt written into Supply Chain Orchestrator's own inventory, on a real start of the warehouse's own workspace:
// after the release of the orders due now, the guide's receipt of the 117 packs says in its preview and its confirmation
// that the packs are added as a lot; one press opens the product's own records at "Lots received at the dock", where
// within a minute the lot reads "In its inventory" with the receipt's quantity and expiry; the release of the last
// orders due now writes their packs as its reserved quantity; a reset takes the lot out again within a minute. The
// board's headline reads the supplied Friday's after the reset, and every figure is the answers' own. Where the
// installation writes no lot (the switch off), the receipt's words are today's and no link is drawn.
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const headers = { 'X-Contrast-Request': '1' };

interface Receipts {
  shipments: Record<string, { id: string }>;
  scenarios: Record<string, { shipment: string; preview: { lines: { partId: string; quantity: number; expiryDate: string }[] } }>;
}
function receipts(): Receipts {
  const file = join(referenceDir, 'receipts.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}

async function generation(request: APIRequestContext): Promise<number> {
  return (await (await request.get('api/v1/workspace')).json()).context.generation as number;
}
async function reset(request: APIRequestContext) {
  const answer = await request.post('api/v1/workspace/reset', {
    headers: { ...headers, 'X-Contrast-Generation': String(await generation(request)), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(answer.status(), 'the reset answers 200').toBe(200);
}
/** Releases the ready orders due now, as the Release region does; the answer's release. */
async function releaseDueNow(request: APIRequestContext) {
  const preview = await request.post('api/v1/releases/preview', { headers, data: { selection: 'due_now' } });
  expect(preview.status(), 'the release preview answers 200').toBe(200);
  const approved = await request.post('api/v1/releases', {
    headers: { ...headers, 'Idempotency-Key': randomUUID() },
    data: { previewToken: (await preview.json()).previewToken },
  });
  expect(approved.status(), 'the release answers 201').toBe(201);
  return (await approved.json()).release as { releaseId: string; totals: { orders: number } };
}
/** The board's headline counts of the orders due now. */
async function dueNow(request: APIRequestContext) {
  const body = await (await request.get('api/v1/board?tab=due_now')).json();
  const d = body.summary.dueNow;
  return { orders: d.orders, ready: d.ready.orders, short: d.short.orders, released: d.released.orders };
}
/** The receipts group as the product's own route reads it now. */
async function receiptsGroup(request: APIRequestContext) {
  const answer = await request.get('api/v1/product-held/receipts');
  expect(answer.status(), 'the receipts group answers 200').toBe(200);
  return (await answer.json()).receipts as {
    mirrored: boolean;
    lots: number;
    units: number;
    items: { uid: string; quantity: number; expiryDate: string; reserved: number; state: string }[];
  };
}

test('the receipt is a lot of the product until a reset', async ({ page }, testInfo) => {
  test.setTimeout(420_000);
  const ref = receipts();
  const scenario = ref.scenarios.after_release_a91;
  const shipmentId = ref.shipments[scenario.shipment].id;
  const entered = scenario.preview.lines[0];
  await reset(page.request);
  const fresh = await dueNow(page.request);
  await releaseDueNow(page.request);

  // The shortage of the receipt's ingredient, and the receipt from its row of the shipments table.
  const list = await (await page.request.get('api/v1/shortages')).json();
  const episodeId = (list.items as { episodeId: string; partId: string }[]).find((s) => s.partId === entered.partId)!.episodeId;
  await page.goto(`${pagePath}#/shortages/${episodeId}`);
  await page.getByTestId(`record-receipt-${shipmentId}`).click({ timeout: 60_000 });
  const dialog = page.getByRole('dialog');
  const form = dialog.getByTestId(`receipt-line-${entered.partId}`);
  const [y, m, d] = entered.expiryDate.split('-');
  const month = new Date(Date.UTC(+y, +m - 1, +d)).toLocaleString('en-GB', { month: 'short', timeZone: 'UTC' });
  await form.getByRole('combobox', { name: EXPIRY_DAY }).selectOption(String(+d));
  await form.getByRole('combobox', { name: EXPIRY_MONTH }).selectOption(month);
  await form.getByRole('combobox', { name: EXPIRY_YEAR }).selectOption(y);
  const previewAnswer = page.waitForResponse((r) => r.request().method() === 'POST' && r.url().endsWith('/api/v1/receipts/preview'));
  await dialog.getByTestId('receipt-see').click();
  const preview = await (await previewAnswer).json();
  const writes: boolean = preview.productWrite.writes;
  const adds = dialog.getByTestId('receipt-adds-to-product');
  if (writes) await expect(adds).toHaveText(RECEIPT_IN_PRODUCT.addsOneLot);
  else await expect(adds).toHaveCount(0);

  const recordAnswer = page.waitForResponse((r) => r.request().method() === 'POST' && r.url().endsWith('/api/v1/receipts'));
  await dialog.getByTestId('receipt-record').click();
  const recorded: { receipt: ReceiptView; change: ReceiptChange; productWrite: { writes: boolean } } = await (await recordAnswer).json();
  expect(recorded.productWrite.writes, 'the record says what the preview said').toBe(writes);
  const confirmation = page.getByTestId('receipt-recorded');
  await expect(confirmation.getByTestId('receipt-recorded-line')).toHaveText(
    recordedLinePattern(recorded.receipt, recorded.change, writes),
    { timeout: 30_000 },
  );
  const see = confirmation.getByTestId('receipt-see-in-product');
  const line = recorded.receipt.lines[0];
  try {
    if (!writes) {
      await expect(see).toHaveCount(0);
      return;
    }
    await expect(see).toHaveText(RECEIPT_IN_PRODUCT.seeIt);
    await see.click();
    const window = page.getByTestId('product-held');
    const heading = window.getByRole('heading', { name: RECEIPT_IN_PRODUCT.heading, exact: true });
    await expect(heading).toBeFocused();
    // Within a minute the lot is in the product's inventory, with the receipt's own quantity and expiry.
    const row = window.getByTestId('product-held-receipts-rows').locator('li');
    await expect(row).toHaveCount(1, { timeout: 30_000 });
    await expect(row.getByTestId('product-held-receipt-state')).toHaveText(RECEIPT_IN_PRODUCT.inItsInventory, { timeout: 60_000 });
    await expect(row).toContainText(`${line.partId} · ${line.quantity.toLocaleString('en-GB')} ${line.quantity === 1 ? 'unit' : 'units'}`);
    await expect(row).toContainText(`expires ${cellDate(line.expiryDate)}`);
    const held = await receiptsGroup(page.request);
    expect({ lots: held.lots, units: held.units, quantity: held.items[0]?.quantity }, 'the product holds one lot of the receipt').toEqual({
      lots: 1,
      units: line.quantity,
      quantity: line.quantity,
    });
    await expect(heading).toBeInViewport();
    await page.keyboard.press('Escape');
    await expect(see).toBeFocused();

    // The release of the last orders due now takes its packs from the received lot: they are its reserved quantity.
    const last = await releaseDueNow(page.request);
    const detail = await (await page.request.get(`api/v1/releases/${last.releaseId}`)).json();
    const orders = (detail.release?.orders ?? []) as { picks: { lotId: string; quantity: number }[] }[];
    const taken = orders.flatMap((o) => o.picks).filter((p) => p.lotId === line.lotId).reduce((n, p) => n + p.quantity, 0);
    expect(taken, 'the release takes packs from the received lot').toBeGreaterThan(0);
    await expect
      .poll(async () => (await receiptsGroup(page.request)).items[0]?.reserved, { message: "the lot's reserved quantity", timeout: 60_000 })
      .toBe(taken);
    await see.click();
    await expect(row).toContainText(`${taken.toLocaleString('en-GB')} reserved`, { timeout: 30_000 });
    await page.keyboard.press('Escape');
  } finally {
    // A reset takes the receipt out of the plan at once, and the lot out of the product within a minute.
    await reset(page.request);
  }
  expect(await dueNow(page.request), "the board's headline is the supplied Friday's").toEqual(fresh);
  await expect
    .poll(async () => (await receiptsGroup(page.request)).items.length, { message: 'no received lot left', timeout: 60_000 })
    .toBe(0);
  await page.goto(pagePath);
  await page.getByTestId('product-held-open').click({ timeout: 60_000 });
  await expect(page.getByTestId('product-held-receipts-line')).toHaveText(RECEIPT_IN_PRODUCT.noLot, { timeout: 30_000 });
  expect(await dueNow(page.request), "the board's headline is still the supplied Friday's").toEqual(fresh);
});
