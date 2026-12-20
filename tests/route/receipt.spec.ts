import { test, expect, type APIRequestContext, type Page } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import {
  releaseThese,
  EXPIRY_DAY,
  EXPIRY_MONTH,
  EXPIRY_YEAR,
  NONE_BECOMES_SHORT,
  RECEIPTS_COUNT_HERE,
  RECEIVED_HERE,
  RECEIPT_COLUMN,
  RECORD_RECEIPT,
  REVIEW_AGAIN_RECEIPT,
  SEE_WHAT_THIS_CHANGES,
  andMoreOrders,
  comparisonSentence,
  costSentence,
  decidedBeforeReceiptPattern,
  dialogTitle,
  dueNowLine,
  headlineLine,
  releasedBox,
  gainSentence,
  gainedListLabel,
  guideLines,
  lineName,
  listDate,
  orderListRow,
  previewSentences,
  quantityWithUnit,
  readsAs,
  receivedLine,
  receivedOn,
  recordLabel,
  recordReceiptLabel,
  recordedLinePattern,
  stillShortLater,
  noneShortDueNowHeading,
  AFTER_DETAILS,
  reviewToday,
  shipmentLine,
  shortFirst,
  type ReceiptGuide,
  type ReceiptPreview,
  type ReceiptChange,
  type ReceiptView,
} from './page-words';

// The dock receipt, as the judges' route ends: after today's release, the manager records the shipment expected today
// with the date its label gives, sees before he confirms what it changes, records it, and releases the orders it made
// ready, so that every order due now is released (AC-80, AC-85). It changes stock, so it runs on a fixture of its own
// made after the release of the orders due now (F2).
//
// The shipment, its quantity and its date are the reference's (tests/reference/receipts.json, the scenario after the
// release); every sentence on the screen is built from the page's own words (page-words.ts) and the figures the instance
// answers, read from the page's own calls; the answers are then held to the reference's figures.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

interface Scenario {
  shipment: string;
  preview: { lines: { partId: string; quantity: number; expiryDate: string }[] };
  lines: { partId: string; waitingOrders: number; waitingDueNow: number; suitedOrders: number; suitedDueNow: number; gainedUsingLot: number }[];
  change: { ordersGained: number; basketsGained: number; ordersLost: number; gainedDueNow: number; gained: { orderId: string }[] };
  after: { dueNow: { orders: number; ready: number; released: number } };
  shortBefore: { partId: string; ordersBlocked: number; dueNowBlocked: number }[];
  shortAfter: { partId: string; ordersBlocked: number; dueNowBlocked: number }[];
}
interface Receipts {
  shipments: Record<string, { id: string; lines: Record<string, number> }>;
  scenarios: Record<string, Scenario>;
  afterReleaseOfDueNow: { after: { dueNow: { orders: number; ready: number; released: number } } };
}

function receipts(): Receipts {
  const file = join(referenceDir, 'receipts.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8'));
}

type Counts = { orders: number; baskets: number };
interface DueNow {
  orders: number;
  ready: Counts;
  short: Counts;
  no_lasting_stock: Counts;
  released: Counts;
}
const dueNowOf = (d: DueNow) => ({
  orders: d.orders,
  ready: d.ready.orders,
  released: d.released.orders,
  short: d.short.orders,
  noLastingStock: d.no_lasting_stock.orders,
});

async function boardNow(request: APIRequestContext) {
  const answer = await request.get('api/v1/board?tab=due_now');
  expect(answer.status(), 'the board route answers 200').toBe(200);
  const body = await answer.json();
  return {
    dueNow: dueNowOf(body.summary.dueNow as DueNow),
    todaysRelease: body.summary.todaysRelease.orders as number,
    planId: body.context.planId as string,
  };
}

/** The shortage list's items once it is read on the plan given, as the board's headline counts them. */
async function shortagesOn(request: APIRequestContext, planId: string) {
  let items: { state: string; figures: { blockedOrders: { overdue: number; today: number } } }[] = [];
  await expect
    .poll(
      async () => {
        const body = await (await request.get('api/v1/shortages')).json();
        items = body.items;
        return body.context.planId;
      },
      { message: `the shortage list is read on plan ${planId}`, timeout: 30_000 },
    )
    .toBe(planId);
  return items;
}

async function shortageOf(request: APIRequestContext, episodeId: string) {
  const answer = await request.get(`api/v1/shortages/${episodeId}`);
  expect(answer.status(), `the shortage route answers for ${episodeId}`).toBe(200);
  return answer.json();
}

const waitFor = (page: Page, method: string, path: RegExp) =>
  page.waitForResponse((r) => r.request().method() === method && path.test(new URL(r.url()).pathname), { timeout: 60_000 });

test('seventh step', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The receipt is recorded once; a second browser would meet it recorded.');
  // Two reads of the board, the shipment's read, a preview and a record under the workspace's lock (five seconds on the
  // contest's data), a release and the reads after each fit well inside four minutes.
  test.setTimeout(240_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  const ref = receipts();
  const scenario = ref.scenarios.after_release_a91;
  const shipmentId = ref.shipments[scenario.shipment].id;
  const entered = scenario.preview.lines[0];
  const partId = entered.partId;

  // The fixture starts after the release of the orders due now, with nothing received: the reference's figures then.
  const before = await boardNow(page.request);
  const start = ref.afterReleaseOfDueNow.after.dueNow;
  expect(
    { orders: before.dueNow.orders, ready: before.dueNow.ready, released: before.dueNow.released },
    'this title starts after the release of the orders due now',
  ).toEqual(start);

  const list = await page.request.get('api/v1/shortages');
  expect(list.status(), 'the shortage list answers 200').toBe(200);
  const items: { episodeId: string; partId: string }[] = (await list.json()).items;
  const episodeId = items.find((s) => s.partId === partId)?.episodeId;
  expect(episodeId, `a shortage of ${partId} is open`).toBeTruthy();

  await page.goto(pagePath);
  const orders = page.getByRole('region', { name: 'Orders' });
  const shortages = page.getByRole('region', { name: 'Shortages' });
  await expect(page.getByRole('region', { name: 'Shortages' }).getByTestId('board-due-now')).toHaveText(dueNowLine(before.dueNow), { timeout: 30_000 });
  // After today's release the box of the orders due now leads with the released orders and says what is still short.
  const dueBox = releasedBox(before.dueNow);
  await expect(orders.getByTestId('due-card-due_now-headline')).toHaveText(dueBox.figure);
  await expect(orders.getByTestId('due-card-due_now').locator('.board-card-states')).toHaveText(dueBox.caption);

  // Open the shortage, then the receipt of the shipment expected today from its row of the shipments table.
  await shortages.getByTestId(`shortage-${episodeId}`).getByRole('link', { name: 'See the shortage' }).click();
  await expect(page.getByRole('heading', { level: 2, name: 'Evidence · issue' })).toBeVisible({ timeout: 30_000 });
  const shortage = await shortageOf(page.request, episodeId!);
  const partName: string = shortage.shortage.partName;
  const planningDate: string = shortage.context.planningDate;
  const inbound: { shipmentId: string; supplierName: string; lines: { partId: string; quantity: number }[] }[] = shortage.evidence.inbound;
  const row = inbound.find((s) => s.shipmentId === shipmentId);
  expect(row, 'the shipment expected today is in the shortage route').toBeTruthy();
  expect(shortage.context.readOnly, 'a workspace of its own records receipts').toBe(false);
  const rowQuantity = row!.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);

  const table = page.locator('table').filter({ has: page.getByRole('columnheader', { name: RECEIPT_COLUMN, exact: true }) });
  await expect(table).toHaveCount(1);
  // Every row offers the receipt alike; its name for a reader says which shipment it is.
  await expect(table.getByRole('button', { name: RECORD_RECEIPT, exact: false })).toHaveCount(inbound.length);
  const button = table.getByTestId(`record-receipt-${shipmentId}`);
  await expect(button).toHaveText(RECORD_RECEIPT);
  await expect(button).toHaveAttribute('aria-label', recordReceiptLabel(row!.supplierName, quantityWithUnit(rowQuantity, partName)));

  const shipmentRead = waitFor(page, 'GET', new RegExp(`/api/v1/shipments/${shipmentId}$`));
  await button.click();
  const shipmentAnswer = await shipmentRead;
  expect(shipmentAnswer.status(), 'the shipment route answers 200').toBe(200);
  const detail = await shipmentAnswer.json();
  expect(detail.canRecord, 'the shipment can be recorded').toBe(true);
  const line: { partId: string; partName: string; quantity: number; guide: ReceiptGuide } = detail.lines.find(
    (l: { partId: string }) => l.partId === partId,
  );
  expect(line.quantity, "the shipment's quantity, as the reference gives it").toBe(ref.shipments[scenario.shipment].lines[partId]);

  // The dialog: the shipment, the day it is received, the line with its quantity filled in, the date empty, the guide.
  const dialog = page.getByRole('dialog');
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText(dialogTitle(detail.shipment.supplierName, detail.lines, detail.shipment.eta));
  await expect(dialog.getByTestId('receipt-shipment-id')).toHaveText(shipmentLine(shipmentId));
  await expect(dialog.getByText(receivedOn(detail.context.planningDate), { exact: true })).toBeVisible();
  await expect(dialog.getByRole('button', { name: 'Read a delivery note', exact: true })).toBeVisible();
  const form = dialog.getByTestId(`receipt-line-${partId}`);
  await expect(form).toContainText(lineName(line.partName));
  await expect(form.getByRole('textbox', { name: 'Quantity' })).toHaveValue(String(line.quantity));
  const day = form.getByRole('combobox', { name: EXPIRY_DAY });
  const month = form.getByRole('combobox', { name: EXPIRY_MONTH });
  const year = form.getByRole('combobox', { name: EXPIRY_YEAR });
  // The page suggests no date: the three lists start empty, and nothing can be previewed or recorded yet.
  for (const list of [day, month, year]) await expect(list).toHaveValue('');
  await expect(dialog.getByTestId('receipt-see')).toBeDisabled();
  await expect(dialog.getByTestId('receipt-record')).toHaveCount(0);
  // It opens on the first of its three steps; under the button that cannot be pressed yet, what is still needed.
  await expect(dialog.getByTestId('receipt-step-count')).toHaveText('Step 1 of 3 · nothing is recorded yet');
  await expect(dialog.getByTestId('receipt-needed')).toHaveText('1 line still needs an expiry date: Candy canes.');
  // The guide under the date, from the shipment route: the stock, the orders' dates and the earliest label beside the
  // dates' ruler, and the rule for how long stock must keep on its information mark.
  const [stockLine, ordersLine, rule, earliest] = guideLines(line.partName, line.guide, detail.context.planningDate);
  const guide = form.getByTestId(`receipt-guide-${partId}`);
  for (const sentence of [earliest, stockLine, ordersLine]) {
    await expect(guide.getByText(sentence, { exact: true }), 'the guide under the date').toBeVisible();
  }
  await expect(guide.getByRole('button', { name: 'How long stock must keep' })).toHaveAccessibleDescription(rule);

  // The date on the shipment's label, as the judges' guide gives it.
  const [y, m, d] = entered.expiryDate.split('-').map(Number);
  await day.selectOption(String(d));
  await month.selectOption(String(m));
  await year.selectOption(String(y));
  await expect(form.getByTestId('receipt-reads')).toHaveText(readsAs(entered.expiryDate));
  await dialog.screenshot({ path: join(out, 'a-85-receipt-date.png') });

  // See what this changes: the preview the instance answers, word for word, before anything is recorded.
  const previewCall = waitFor(page, 'POST', /\/api\/v1\/receipts\/preview$/);
  await dialog.getByRole('button', { name: SEE_WHAT_THIS_CHANGES, exact: true }).click();
  const previewAnswer = await previewCall;
  expect(previewAnswer.status(), 'the preview answers 200').toBe(200);
  expect(previewAnswer.request().postDataJSON(), 'the preview asks for the lines entered').toEqual({ shipmentId, lines: scenario.preview.lines });
  const preview: ReceiptPreview = await previewAnswer.json();
  const c = preview.change;
  const box = dialog.getByTestId('receipt-preview');
  await expect(box).toBeVisible();
  // On the step where Record receipt is shown, the foot says that pressing it records it.
  await expect(dialog.getByTestId('receipt-step-count')).toHaveText('Step 2 of 3 · pressing Record receipt records it');
  const comparison = comparisonSentence(preview);
  expect(await box.locator(':scope > p').allTextContents(), "the preview's sentences, in their order").toEqual([
    ...previewSentences(preview, planningDate),
    ...(comparison ? [comparison] : []),
  ]);
  // The judge's sentences among them: the date suits every waiting order, the 3 due now are named first, none of the
  // orders ready now becomes short, and the other ingredient's new shortage is named.
  expect(gainSentence(preview), 'the gain names the orders due now').toContain(`the ${c.gainedDueNow} due now first`);
  expect(costSentence(c)).toBe(NONE_BECOMES_SHORT);
  // The gains, folded under their count, each order as the list gives it.
  const gained = dialog.getByTestId('receipt-gained-list');
  await expect(gained.locator('summary')).toHaveText(gainedListLabel(c.gained.total));
  await gained.locator('summary').click();
  for (const o of c.gained.orders) {
    await expect(gained.getByTestId(`receipt-gained-${o.position}`)).toHaveText(orderListRow(o, listDate(o.committedShipDate, planningDate)));
  }
  if (c.gained.more > 0) {
    const allDueLater = c.gained.orders.filter((o) => ['overdue', 'today'].includes(o.dueGroup)).length >= c.gainedDueNow;
    await expect(gained.getByTestId('receipt-gained-more')).toHaveText(andMoreOrders(c.gained.more, allDueLater));
  }
  await dialog.screenshot({ path: join(out, 'a-85-receipt-preview.png') });

  // The preview's figures are the reference's for this shipment and date after the release.
  expect(
    { ordersGained: c.ordersGained, basketsGained: c.basketsGained, ordersLost: c.ordersLost, gainedDueNow: c.gainedDueNow },
    "the preview's change",
  ).toEqual({
    ordersGained: scenario.change.ordersGained,
    basketsGained: scenario.change.basketsGained,
    ordersLost: scenario.change.ordersLost,
    gainedDueNow: scenario.change.gainedDueNow,
  });
  expect(c.gained.orders.slice(0, c.gainedDueNow).map((o) => o.orderId), 'the orders due now made ready').toEqual(
    scenario.change.gained.slice(0, scenario.change.gainedDueNow).map((o) => o.orderId),
  );
  const [want] = scenario.lines;
  const [got] = preview.lines;
  expect(
    { waitingOrders: got.waitingOrders, waitingDueNow: got.waitingDueNow, suitedOrders: got.suitedOrders, suitedDueNow: got.suitedDueNow, gainedUsingLot: got.gainedUsingLot },
    'what the date suits',
  ).toEqual({ waitingOrders: want.waitingOrders, waitingDueNow: want.waitingDueNow, suitedOrders: want.suitedOrders, suitedDueNow: want.suitedDueNow, gainedUsingLot: want.gainedUsingLot });
  const opened = scenario.shortAfter.filter((a) => !scenario.shortBefore.some((b) => b.partId === a.partId));
  expect(
    c.shortages.opened.map((x) => ({ partId: x.partId, ordersBlocked: x.ordersBlocked, dueNowBlocked: x.dueNowBlocked })),
    'the shortage the receipt opens',
  ).toEqual(opened);

  // Record receipt: the previewed lines, on the plan the preview was made on, under a key of its own.
  const record = dialog.getByTestId('receipt-record');
  await expect(record).toHaveText(recordLabel(preview));
  await expect(record).toBeEnabled();
  const recordCall = waitFor(page, 'POST', /\/api\/v1\/receipts$/);
  await record.click();
  const recordAnswer = await recordCall;
  expect(recordAnswer.status(), 'the record answers 201').toBe(201);
  const sent = recordAnswer.request();
  expect(sent.headers()['idempotency-key'], 'the record is sent with a key').toBeTruthy();
  expect(sent.postDataJSON(), 'the record sends what was previewed, on the plan it was previewed on').toEqual({
    shipmentId,
    basedOnPlanId: preview.basis.planId,
    lines: scenario.preview.lines,
  });
  const recorded: { receipt: ReceiptView; planId: string; change: ReceiptChange; productWrite: { writes: boolean } } =
    await recordAnswer.json();
  writeFileSync(join(out, 'a-85-receipt-correlation-id.txt'), `${recordAnswer.headers()['x-correlation-id'] ?? ''}\n`);
  expect(
    { ordersGained: recorded.change.ordersGained, ordersLost: recorded.change.ordersLost, gainedDueNow: recorded.change.gainedDueNow },
    'the record makes the plan the preview showed',
  ).toEqual({ ordersGained: c.ordersGained, ordersLost: c.ordersLost, gainedDueNow: c.gainedDueNow });
  expect(recorded.change.after.dueNow, 'due now after the receipt').toMatchObject(scenario.after.dueNow);

  // The dialog closes; the confirmation stands at the view's top with the focus on it.
  await expect(dialog).toHaveCount(0, { timeout: 30_000 });
  const confirmation = page.getByTestId('receipt-recorded');
  await expect(confirmation.getByTestId('receipt-recorded-line')).toHaveText(
    recordedLinePattern(recorded.receipt, recorded.change, recorded.productWrite.writes),
    { timeout: 30_000 },
  );
  // The receipt's and the plan's ids are under it, behind "Details", unchanged.
  const ids = confirmation.getByTestId('receipt-recorded-ids');
  await expect(ids.locator('summary')).toHaveText(AFTER_DETAILS.word);
  await expect(ids.locator('li')).toHaveText([AFTER_DETAILS.receipt(recorded.receipt.receiptId), AFTER_DETAILS.plan(recorded.planId)]);
  await expect(confirmation).toBeFocused();
  // One way back to the board, named by what can be released there now.
  const ready = recorded.change.after.dueNow.ready;
  await expect(confirmation.getByTestId('receipt-back-to-board')).toHaveText(
    ready > 0 ? `Back to the board to release ${ready} ${ready === 1 ? 'order' : 'orders'} due now` : 'Back to the board',
  );
  // Until the shortage is read again after the receipt, the view says "Planning again." in place of the state before it.
  await expect(page.getByTestId('shortage-planning')).toHaveCount(0, { timeout: 30_000 });

  // The shipment leaves the table and is listed as received here; the shortage reads its new figures.
  await expect(page.getByTestId(`inbound-${shipmentId}`)).toHaveCount(0, { timeout: 30_000 });
  const received = page.getByTestId('received-here');
  await expect(received).toContainText(RECEIVED_HERE);
  expect(await received.locator('.sh-received > li').allTextContents(), 'the lines received in this workspace').toEqual(
    recorded.receipt.lines.filter((l) => l.partId === partId).map((l) => receivedLine(recorded.receipt, l)),
  );
  const after = await shortageOf(page.request, episodeId!);
  const blocked = after.shortage.figures.blockedOrders;
  const still = scenario.shortAfter.find((s) => s.partId === partId)!;
  expect({ ordersBlocked: blocked.total, dueNowBlocked: blocked.overdue + blocked.today }, 'the shortage after the receipt').toEqual({
    ordersBlocked: still.ordersBlocked,
    dueNowBlocked: still.dueNowBlocked,
  });
  const first = shortFirst(partName, blocked);
  // Where the receipt left no order due now short, the line under the green result says the shortage is left for later
  // orders only, and asks for no decision.
  const laterOnly = blocked.overdue + blocked.today === 0 && blocked.total > 0;
  await expect(page.getByTestId('shortage-state-line')).toHaveText(
    laterOnly ? stillShortLater(partName, blocked.total) : new RegExp(`^${escape(first)}`),
  );
  if (laterOnly) {
    await expect(page.getByTestId('shortage-state-line')).not.toContainText('Decision needed');
    // The title follows the receipt, and the way back to release the orders it made ready is the filled button.
    await expect(page.getByTestId('shortage-title')).toHaveText(noneShortDueNowHeading(partName));
    if (ready > 0) await expect(confirmation.getByTestId('receipt-back-to-board')).toHaveAttribute('data-variant', 'filled');
  }
  await expect(received.getByTestId('received-here-ids').locator('li')).toContainText([AFTER_DETAILS.receipt(recorded.receipt.receiptId)]);
  // Where the shortage asks again because of the receipt, it says so, with the decision in force before it.
  if (after.shortage.lastTrigger === 'receipt') {
    await expect(page.getByTestId('re-review-line')).toHaveText(REVIEW_AGAIN_RECEIPT);
    const previous = after.shortage.previousAction;
    if (previous) await expect(page.getByTestId('previous-action')).toHaveText(decidedBeforeReceiptPattern(previous.optionId));
  }
  await expect(page.getByTestId('receipts-sentence')).toHaveText(RECEIPTS_COUNT_HERE);
  await page.screenshot({ path: join(out, 'a-85-receipt-recorded.png'), fullPage: true });

  // Back on the board: the orders the receipt made ready wait for their release; nothing was released by the receipt.
  await page.getByTestId('back-to-board').click();
  const afterReceipt = await boardNow(page.request);
  expect(afterReceipt.dueNow, 'the board after the receipt, as the record answered it').toMatchObject(recorded.change.after.dueNow);
  // Nothing due now is blocked: the headline says so calmly and counts the shortages left for later dates, on the plan
  // the board shows.
  const openAfterReceipt = await shortagesOn(page.request, afterReceipt.planId);
  await expect(page.getByRole('region', { name: 'Shortages' }).getByTestId('board-due-now')).toHaveText(headlineLine(afterReceipt.dueNow, openAfterReceipt), { timeout: 30_000 });
  const boxAfterReceipt = releasedBox(afterReceipt.dueNow);
  await expect(orders.getByTestId('due-card-due_now-headline')).toHaveText(boxAfterReceipt.figure);
  await expect(orders.getByTestId('due-card-due_now').locator('.board-card-states')).toHaveText(boxAfterReceipt.caption);
  await expect(shortages.getByTestId(`shortage-line-${episodeId}`)).toHaveText(new RegExp(`^${escape(first)}`), { timeout: 30_000 });
  // The other ingredient's new shortage is on the list.
  for (const o of opened) {
    await expect
      .poll(async () => ((await (await page.request.get('api/v1/shortages')).json()).items as { partId: string }[]).some((s) => s.partId === o.partId), {
        message: `a shortage of ${o.partId} is open after the receipt`,
        timeout: 30_000,
      })
      .toBe(true);
  }

  // Release the orders the receipt made ready.
  expect(afterReceipt.todaysRelease, "today's release holds the orders the receipt made ready").toBe(recorded.change.after.dueNow.ready);
  const release = page.getByRole('region', { name: 'Release' });
  await release.getByRole('button', { name: reviewToday(afterReceipt.todaysRelease), exact: true }).click();
  const review = page.getByTestId('release-preview');
  await expect(review).toBeVisible({ timeout: 30_000 });
  const approve = review.getByTestId('release-approve');
  await expect(approve).toHaveText(releaseThese(afterReceipt.todaysRelease));
  await expect(approve).toBeEnabled({ timeout: 30_000 });
  await approve.click();
  await expect(page.getByTestId('todays-release-approved')).toBeVisible({ timeout: 30_000 });

  // Every order due now is released, and none is short.
  await expect
    .poll(async () => (await boardNow(page.request)).dueNow.released, { message: 'the release is on the board', timeout: 30_000 })
    .toBe(recorded.change.after.dueNow.orders);
  const finished = await boardNow(page.request);
  expect({ released: finished.dueNow.released, short: finished.dueNow.short }, 'every order due now released, none short').toEqual({
    released: finished.dueNow.orders,
    short: 0,
  });
  // The route's end: today's release is done, and the decisions for later dates that stay open are counted.
  const openAtEnd = await shortagesOn(page.request, finished.planId);
  await expect(page.getByRole('region', { name: 'Shortages' }).getByTestId('board-due-now')).toHaveText(headlineLine(finished.dueNow, openAtEnd), { timeout: 30_000 });
  // The box of the orders due now leads with them all released, and says none is left, with nothing after it.
  await expect(page.getByTestId('due-card-due_now-headline')).toHaveText(releasedBox(finished.dueNow).figure);
  await expect(page.getByTestId('due-card-due_now').locator('.board-card-states')).toHaveText(releasedBox(finished.dueNow).caption);
  await page.screenshot({ path: join(out, 'a-85-all-released.png') });
});
