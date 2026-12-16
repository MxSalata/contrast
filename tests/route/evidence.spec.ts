import { test, expect, type APIRequestContext, type Locator, type Page, type Response } from '@playwright/test';
import { candyCanesEpisode } from './shortages';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { unitsName } from './page-words';

// The evidence panel, through the real gateway. "lakeview": "Why not?" on the demonstration order's row opens the panel
// headed "Why not?" with every reason of the order's evidence bundle, each fact carrying its fact id (AC-19).
// "no lasting stock": an order whose state is "Stock expires too soon" carries "Why not?", its panel names the
// parts with no lot lasting to its boundary, and the shortage list still holds the one part that is short (AC-20). Both
// tests only read: nothing is decided or released here.
//
// Every expected figure is read by key from the reference calculation's outputs in tests/reference/, never written
// into this file. The folder is found beside this one, or where CONTRAST_REFERENCE_DIR names it.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

// The candy-cane shortage of the Friday snapshot, as the shortage list and the panel's link name it, read from the
// shortages route before each test (./shortages.ts says why).
let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});
// The order of AC-20, by the short id the list of acceptance checks gives it.
const noLastingStockOrder = '908585fa';

interface ReferenceLot { lotId: string; status: string }
interface Reference {
  board: {
    parts: { part: string; name: string }[];
    orders: { id: string; position: number; expiryBoundary: string; blockers: { part: string; cause: string }[] }[];
    suppliers: { supplierId: string; supplier: string; delivered: number; onTimeVsRequested: number; pctVsRequested: number; onTimeVsCommitted: number; pctVsCommitted: number }[];
  };
  extras: {
    fridayStatesByDueGroup: Record<'overdue' | 'today', Record<'short' | 'no_lasting_stock', { orders: number }>>;
    demonstrationOrder: {
      orderId: string;
      position: number;
      openOrders: number;
      boundary: string;
      primaryBlocker: string;
      need: Record<string, number>;
      lines: { lineNumber: number; product: string; productName: string; ordered: number }[];
      blockers: { part: string; needed: number; availableAtTurn: number; shortfall: number; cause: string }[];
      parts: { part: string; eligibleFreeAtStart: number; lots: ReferenceLot[] }[];
      inboundForBlockers: { shipment: string; supplierId: string; committed: string; pastCommitted: boolean; lines: { part: string; qty: number }[] }[];
    };
    effects: { shipmentId: string; ordersGained: number; ordersLost: number }[];
    shortageFriday: { part: string }[];
    caneRunOut: { partId: string; runOutPosition: number };
  };
}

let loaded: Reference | undefined;
function reference(): Reference {
  if (!loaded) {
    const read = (name: string) => {
      const file = join(referenceDir, name);
      if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
      return JSON.parse(readFileSync(file, 'utf8'));
    };
    loaded = { board: read('board.json'), extras: read('extras.json') };
  }
  return loaded;
}

// A calendar date as the page prints it outside the planning week: "Fri 5 Feb 2027".
function longDate(isoDate: string): string {
  const [y, m, d] = isoDate.slice(0, 10).split('-').map(Number);
  const day = new Date(Date.UTC(y, m - 1, d));
  const weekday = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][day.getUTCDay()];
  const month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1];
  return `${weekday} ${d} ${month} ${y}`;
}
// A part's name without its trailing pack size, as the panel may shorten it: "Peppermint Bark (8 oz)" gives
// "Peppermint Bark". Matched without regard to case.
const shortName = (name: string) => name.replace(/\s*\([^)]*\)\s*$/, '');
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const words = (s: string) => new RegExp(escape(s), 'i');
const count = (n: number) => n.toLocaleString('en-GB');

// A lot's status in the panel's words.
const lotWords: Record<string, RegExp> = {
  taken_by_earlier_orders: /taken by earlier orders/i,
  empty: /empty/i,
};

// Every install stage is listed by the readiness route, whatever its answer; the panel needs the last stage,
// product_loop, done. The fixture has already waited for readiness, so this is a short, bounded check.
async function expectProductLoopDone(request: APIRequestContext) {
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/health/ready').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        const stage = body?.stages?.find((s: { stage: string; state: string }) => s.stage === 'product_loop');
        return stage?.state ?? 'not listed';
      },
      { message: 'install stage product_loop is done', timeout: 30_000 },
    )
    .toBe('done');
}

// The order's evidence route, as the page asks for it once "Why not?" is pressed.
function evidenceAnswer(page: Page, orderId: string): Promise<Response> {
  return page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith(`/api/v1/orders/${orderId}/evidence`),
    { timeout: 30_000 },
  );
}

// Every fact id of an order's evidence answer: the ids it carries, and the ids of the lots, supplier records and
// effects, which are their type and key.
function factIdsOf(body: any): Set<string> {
  const ids = new Set<string>();
  const walk = (v: unknown) => {
    if (Array.isArray(v)) v.forEach(walk);
    else if (v && typeof v === 'object') {
      for (const [k, x] of Object.entries(v)) {
        if (k === 'factId' && typeof x === 'string') ids.add(x);
        else if (k === 'factIds' && Array.isArray(x)) x.forEach((id) => typeof id === 'string' && ids.add(id));
        else walk(x);
      }
    }
  };
  walk(body);
  for (const part of body.parts ?? []) {
    for (const lot of part.lots ?? []) {
      ids.add(`lot:${lot.lotId}`);
      ids.add(`skip:${body.order.orderId}/${lot.lotId}`);
    }
  }
  for (const inbound of body.inbound ?? []) {
    ids.add(`effect:${inbound.shipmentId}`);
    ids.add(`supplier:${inbound.supplierId}/requested`);
    ids.add(`supplier:${inbound.supplierId}/committed`);
  }
  for (const s of body.shortages ?? []) ids.add(`shortage:${s.episodeId}`);
  return ids;
}

// Every element of the panel that carries a fact id names a fact of the answer, and there is at least one.
async function expectFactIdsFromBundle(panel: Locator, body: any) {
  const shown = await panel.locator('[data-fact-id]').evaluateAll((els) => els.map((e) => e.getAttribute('data-fact-id') ?? ''));
  expect(shown.length, 'facts on screen that carry a fact id').toBeGreaterThan(0);
  const known = factIdsOf(body);
  expect(shown.filter((id) => !known.has(id)), 'fact ids on screen that are not in the evidence bundle').toEqual([]);
}

// One fact on screen, by its fact id (a lot may be cited as a lot or as a lot passed over for this order).
const fact = (panel: Locator, ...ids: string[]) => panel.locator(ids.map((id) => `[data-fact-id="${id}"]`).join(', ')).first();

test('lakeview', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width.');
  test.setTimeout(90_000);
  const ref = reference();
  const demo = ref.extras.demonstrationOrder;
  const partName = (id: string) => ref.board.parts.find((p) => p.part === id)!.name;

  await expectProductLoopDone(page.request);
  // A later visit: this browser already holds another order's selection, so the page selects nothing by itself and
  // the press of "Why not?" below is what asks for Lakeview's evidence and opens the panel.
  const otherOrder = ref.board.orders.find((o) => o.id.startsWith(noLastingStockOrder))!.id;
  expect(otherOrder, 'the stored selection is another order').not.toBe(demo.orderId);
  await page.addInitScript((id) => {
    try {
      window.localStorage.setItem('contrast.board.selectedOrder', id);
    } catch {
      // A browser that keeps nothing makes this a first visit, and the request check below then fails.
    }
  }, otherOrder);
  await page.goto(pagePath);

  const orders = page.getByRole('table', { name: 'Orders' });
  const row = orders.getByTestId(`order-row-${demo.position}`);
  await expect(row).toBeVisible({ timeout: 30_000 });
  await expect(row).not.toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('region', { name: 'Why not?' }), 'no panel before the press').toHaveCount(0);

  // "Why not?" is on every row of the Due now tab that is not ready, and on no ready row.
  const dueNow = ref.extras.fridayStatesByDueGroup;
  const notReady = (['overdue', 'today'] as const).reduce((n, g) => n + dueNow[g].short.orders + dueNow[g].no_lasting_stock.orders, 0);
  await expect(orders.getByRole('button', { name: 'Why not?' })).toHaveCount(notReady);
  await expect(
    orders.getByRole('row').filter({ has: page.getByRole('cell', { name: 'Ready', exact: true }) }).getByRole('button', { name: 'Why not?' }),
  ).toHaveCount(0);

  const answered = evidenceAnswer(page, demo.orderId);
  await row.getByRole('button', { name: 'Why not?' }).click();
  const answer = await answered;
  expect(answer.status(), 'the evidence route answers 200').toBe(200);
  const body = await answer.json();
  await expect(row).toHaveAttribute('aria-selected', 'true');

  // The README's next step, "See the shortage", is on the window's first screen: as the window opened, with nothing
  // scrolled inside it, the link is whole in view.
  const frame = page.locator('.evidence-window');
  await expect(frame.getByRole('link', { name: 'See the shortage' })).toBeInViewport({ ratio: 1, timeout: 30_000 });
  expect(
    await frame.locator('.evidence-window-content').evaluate((el) => el.scrollTop),
    'the window as it opened, nothing scrolled',
  ).toBe(0);

  // Under the reason, what to do first, from the shortage route's own answer while it waits for a decision: the rules'
  // question about the shipment they ask the dock about, then one sentence of what it frees where it makes no ready
  // order short; Lakeview is due now and short of the canes alone, so where the shipment frees every order due now the
  // sentence says this order is one of them.
  const episode = body.shortages[0].episodeId as string;
  const shortage = await (await page.request.get(`api/v1/shortages/${episode}`)).json();
  const action = frame.getByTestId('evidence-action');
  if (shortage.shortage.state === 'decision_required' && !shortage.shortage.actionOutstanding) {
    const pick = shortage.shortage.decisionIssue.options.find(
      (o: { optionId: string }) => o.optionId === shortage.evidence.rulesPick,
    );
    const ship = shortage.evidence.inbound.find((x: { shipmentId: string }) => x.shipmentId === pick.shipmentId);
    const e = ship.whatItFrees;
    const b = shortage.shortage.figures.blockedOrders;
    const dueNow = b.overdue + b.today;
    await expect(action).toBeInViewport({ ratio: 1 });
    await expect(action).not.toContainText('What to do first');
    if (pick.optionId === 'ask_dock') {
      const qty = ship.lines
        .filter((l: { partId: string }) => l.partId === shortage.shortage.partId)
        .reduce((n: number, l: { quantity: number }) => n + l.quantity, 0);
      await expect(action.getByTestId('evidence-action-question')).toHaveText(
        new RegExp(`^Ask the dock first: have ${escape(ship.supplierName)}'s? ${qty} packs of candy canes, .+, arrived\\?$`),
      );
      if (e.ordersLost === 0 && e.gainedDueNow === dueNow) {
        const later = e.ordersGained - dueNow;
        const others = dueNow - 1;
        await expect(action.getByTestId('evidence-action-frees')).toHaveText(
          `They free this order, ${others === 1 ? 'the other order due now' : `the ${others} others due now`} and ${later} later ${later === 1 ? 'one' : 'ones'}, with no ready order lost.`,
        );
      }
    }
  } else await expect(action).toHaveCount(0);

  // The answer is the reference's demonstration order.
  expect(body.order.position, 'queue position').toBe(demo.position);
  expect(body.order.boundary, 'lots must last to').toBe(demo.boundary);
  expect(Object.fromEntries(body.parts.map((p: { partId: string; needed: number }) => [p.partId, p.needed])), 'needs').toEqual(demo.need);
  expect(
    body.lines.map((l: { lineNumber: number; basketId: string; ordered: number }) => [l.lineNumber, l.basketId, l.ordered]),
    'lines',
  ).toEqual(demo.lines.map((l) => [l.lineNumber, l.product, l.ordered]));
  expect(
    body.inbound.map((i: { shipmentId: string }) => i.shipmentId).sort(),
    'the shipments in transit for its blocking part',
  ).toEqual(demo.inboundForBlockers.map((i) => i.shipment).sort());

  const panel = page.getByRole('region', { name: 'Why not?' });
  await expect(panel.getByRole('heading', { name: 'Why not?', exact: true })).toBeVisible();
  await expect(panel).toContainText(`${demo.position} of ${count(demo.openOrders)}`);
  await expect(panel).toContainText(longDate(demo.boundary));
  // The first line: the usable units of the short part that earlier orders took, and where they run out.
  const shortPart = demo.parts.find((p) => p.part === demo.primaryBlocker)!;
  expect(ref.extras.caneRunOut.partId, 'the run-out is of the short part').toBe(demo.primaryBlocker);
  const units = unitsName(partName(demo.primaryBlocker));
  await expect(panel).toContainText(`${count(shortPart.eligibleFreeAtStart)} usable ${units}`);
  // Its one reason, said once: what it needs, none left at its place, and where earlier orders took the usable units.
  const first = panel.getByTestId('evidence-first-line');
  await expect(first).toHaveText(
    new RegExp(
      `^Needs [\\d,]+ ${units === 'packs' ? 'packs? of ' : ''}${shortName(partName(demo.primaryBlocker)).toLowerCase()}, and none are left at position ${demo.position}: earlier orders took all ${count(shortPart.eligibleFreeAtStart)} usable ${units} by position ${ref.extras.caneRunOut.runOutPosition}\\.$`,
    ),
  );
  // No row of chips, and no caption drawn beside the heading.
  await expect(panel.getByTestId('evidence-chips')).toHaveCount(0);
  await expect(panel.getByText('Here is why it cannot be packed today.')).toBeHidden();

  // Its lines.
  for (const line of body.lines) {
    await expect(fact(panel, line.factId), `line ${line.lineNumber}`).toContainText(line.basketName);
  }

  // Its needs, and the short part with what it needed, what was available at its turn and the shortfall.
  for (const part of body.parts) {
    const shown = fact(panel, part.factId);
    await expect(shown, `need of ${part.partId}`).toContainText(words(shortName(partName(part.partId))));
    await expect(shown, `need of ${part.partId}`).toContainText(String(part.needed));
  }
  const blocker = demo.blockers.find((b) => b.part === demo.primaryBlocker)!;
  const blockerPart = body.parts.find((p: { partId: string }) => p.partId === blocker.part);
  expect(
    { needed: blockerPart.needed, availableAtTurn: blockerPart.availableAtTurn, shortfall: blockerPart.blocker?.shortfall },
    'the short part',
  ).toEqual({ needed: blocker.needed, availableAtTurn: blocker.availableAtTurn, shortfall: blocker.shortfall });
  await expect(fact(panel, blockerPart.factId)).toContainText(new RegExp(`\\b${blocker.shortfall}\\b`));

  // Each shipment in transit: expected, not stock, with its effect if it were received, the orders it would make ready
  // and the orders it would leave short side by side; a shipment past its promised date says so.
  for (const inbound of body.inbound) {
    const shipment = demo.inboundForBlockers.find((i) => i.shipment === inbound.shipmentId)!;
    const effect = ref.extras.effects.find((e) => e.shipmentId === inbound.shipmentId)!;
    const shown = fact(panel, inbound.factId);
    await expect(shown, `shipment ${inbound.shipmentId}`).toContainText(/expected, not stock/i);
    await expect(shown, `shipment ${inbound.shipmentId}`).toContainText(String(shipment.lines.find((l) => l.part === blocker.part)!.qty));
    await expect(shown, `effect of ${inbound.shipmentId}`).toContainText(`${count(effect.ordersGained)} more orders ready`);
    // The supplier's date is named as the date it promised; a date inside the planning week is given without its year.
    const promised = longDate(shipment.committed);
    await expect(shown, `promised date of ${inbound.shipmentId}`).toContainText(
      new RegExp(`promised ${escape(promised.replace(/ \d{4}$/, ''))}( \\d{4})?\\b`),
    );
    await expect(shown, `effect of ${inbound.shipmentId}`).toContainText(new RegExp(`\\b${count(effect.ordersLost)}\\b`));
    if (shipment.pastCommitted) await expect(shown, `shipment ${inbound.shipmentId}`).toContainText(/past (its )?promised date/i);
  }

  // The supplier record of the first shipment listed (the one past its promised date), with its counts beside the
  // percentage, against the date asked and the date promised.
  const firstListed = demo.inboundForBlockers.find((i) => i.pastCommitted)!;
  expect(body.inbound[0].shipmentId, 'the shipment past its promised date is listed first').toBe(firstListed.shipment);
  for (const supplierId of [firstListed.supplierId]) {
    const s = ref.board.suppliers.find((x) => x.supplierId === supplierId)!;
    await expect(fact(panel, `supplier:${supplierId}/requested`), `${s.supplier} against requested`).toContainText(
      new RegExp(`${s.onTimeVsRequested} of ${s.delivered}\\D+${escape(s.pctVsRequested.toFixed(1))}%`),
    );
    await expect(fact(panel, `supplier:${supplierId}/committed`), `${s.supplier} against committed`).toContainText(
      new RegExp(`${s.onTimeVsCommitted} of ${s.delivered}\\D+${escape(s.pctVsCommitted.toFixed(1))}%`),
    );
  }

  // The link to the candy-cane shortage.
  expect(body.shortages.map((s: { episodeId: string }) => s.episodeId), 'the shortage of its blocking part').toEqual([episodeId]);
  await expect(panel.getByRole('link', { name: 'See the shortage' })).toHaveAttribute('href', `#/shortages/${episodeId}`);
  // It sits directly under the reason's sentence, above the order's facts, not at the panel's foot.
  const reasonBox = (await panel.getByTestId('evidence-first-line').boundingBox())!;
  const shortageBox = (await panel.getByTestId('evidence-shortages').boundingBox())!;
  expect(shortageBox.y, 'the shortage under the reason').toBeGreaterThan(reasonBox.y);
  // The order's other dates and its id are behind "Details", under the shortage.
  await expect(panel.getByTestId('order-fact-queue')).toBeHidden();
  await panel.getByTestId('evidence-details').locator('summary').click();
  expect(shortageBox.y, 'the shortage above the facts').toBeLessThan((await panel.getByTestId('order-fact-queue').boundingBox())!.y);

  await expectFactIdsFromBundle(panel, body);

  // The panel's foot, under its shipments: only what is recorded as received here counts as stock.
  await expect(panel.getByTestId('receipts-sentence')).toHaveText(
    "Only the quantities recorded as received here count as stock in this plan; Supply Chain Orchestrator's lots are unchanged.",
  );
  await expect(panel, 'no sentence about questions in a later version').not.toContainText('Questions about this evidence');

  // The lots of the short part, each with why it was passed over.
  await panel.getByRole('link', { name: 'Lots passed over' }).or(panel.getByRole('button', { name: 'Lots passed over' })).first().click();
  const lots = page.getByTestId('lots-passed-over');
  await expect(lots).toBeVisible();
  const shortLots = demo.parts.find((p) => p.part === blocker.part)!.lots;
  expect(
    blockerPart.lots.map((l: { lotId: string; status: string }) => [l.lotId, l.status]),
    'the lots of the short part, first to expire first',
  ).toEqual(shortLots.map((l) => [l.lotId, l.status]));
  for (const lot of shortLots) {
    const status = lotWords[lot.status] ?? words(lot.status.replace(/_/g, ' '));
    await expect(fact(lots, `lot:${lot.lotId}`, `skip:${demo.orderId}/${lot.lotId}`), `lot ${lot.lotId}`).toContainText(status);
  }
  await expectFactIdsFromBundle(lots, body);
});

test('no lasting stock', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width.');
  test.setTimeout(90_000);
  const ref = reference();
  const order = ref.board.orders.find((o) => o.id.startsWith(noLastingStockOrder))!;
  const noLotLasts = order.blockers.filter((b) => b.cause === 'shelfLife').map((b) => b.part);
  expect(noLotLasts.length, 'parts with no lot lasting to its boundary in the reference').toBeGreaterThan(0);

  await expectProductLoopDone(page.request);
  await page.goto(pagePath);

  // The order is in the Later tab; the board reads it a page at a time.
  const orders = page.getByRole('region', { name: 'Orders' });
  await orders.getByRole('tablist', { name: 'Board tabs' }).getByRole('tab', { name: 'Later' }).click();
  const row = orders.getByRole('table', { name: 'Orders' }).getByTestId(`order-row-${order.position}`);
  // Under a tab not read whole, "Show the other N" reads the rest of it in one press.
  const more = orders.getByRole('button', { name: /^Show the other [\d,]+$/ });
  // At most one press per page of the 504 open orders.
  for (let i = 0; i < 6 && !(await row.isVisible()); i++) {
    await expect(more.or(row).first()).toBeVisible({ timeout: 30_000 });
    if (await row.isVisible()) break;
    await more.click();
  }
  await expect(row).toBeVisible();
  await expect(row.getByRole('cell', { name: /^Stock expires too soon/ })).toBeVisible();

  const answered = evidenceAnswer(page, order.id);
  await row.getByRole('button', { name: 'Why not?' }).click();
  const answer = await answered;
  expect(answer.status(), 'the evidence route answers 200').toBe(200);
  const body = await answer.json();
  expect(body.order.boundary, 'lots must last to').toBe(order.expiryBoundary);
  expect(body.order.state, 'its state').toBe('no_lasting_stock');

  const panel = page.getByRole('region', { name: 'Why not?' });
  await expect(panel.getByRole('heading', { name: 'Why not?', exact: true })).toBeVisible();
  await expect(panel).toContainText(longDate(order.expiryBoundary));
  for (const partId of noLotLasts) {
    const name = ref.board.parts.find((p) => p.part === partId)!.name;
    await expect(panel, `part ${partId}`).toContainText(words(shortName(name)));
  }
  await expectFactIdsFromBundle(panel, body);

  // The shortage list holds exactly the parts that are short, the candy canes alone: no lasting stock is not a shortage.
  const shortages = await (await page.request.get('api/v1/shortages')).json();
  expect(shortages.items.map((s: { partId: string }) => s.partId), 'parts with a shortage').toEqual(ref.extras.shortageFriday.map((s) => s.part));
  const list = page.getByRole('region', { name: 'Shortages' });
  // One entry per shortage, each with its one "See the shortage" (an entry also holds its line, its trade and that link,
  // each with a test id of its own, so the entries are counted by their links).
  await expect(list.getByRole('link', { name: 'See the shortage', exact: true })).toHaveCount(ref.extras.shortageFriday.length);
  await expect(list.getByTestId(`shortage-${episodeId}`)).toBeVisible();
});

// "effect limit": an order whose blocking part has more undelivered shipments than the effects worked out for one
// bundle (AC-71). The shipments past their promised date come first and the effects are worked out in that order; every
// shipment past the limit is listed with "not calculated" and no figures, and the reason is said once under the list.
// Only reads.

// The order of AC-71, by the short id the list of acceptance checks gives it.
const effectLimitOrder = '63101d9c';

interface InboundReference {
  board: {
    orders: { id: string; blockers: { part: string; cause: string }[] }[];
    inbound: { shipment: string; committed: string; pastCommitted: boolean; lines: { part: string }[] }[];
  };
  extras: { effects: { shipmentId: string; ordersGained: number; ordersLost: number }[] };
}

test('effect limit', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width.');
  test.setTimeout(90_000);
  const ref = reference() as unknown as InboundReference;
  const out = testInfo.project.outputDir;
  const order = ref.board.orders.find((o) => o.id.startsWith(effectLimitOrder))!;
  expect(order, `the order ${effectLimitOrder} in the reference`).toBeTruthy();
  const id = order.id;
  const blockerParts = new Set(order.blockers.map((b) => b.part));

  await expectProductLoopDone(page.request);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.emulateMedia({ colorScheme: 'dark' });
  const answered = evidenceAnswer(page, id);
  await page.goto(pagePath + '#/orders/' + id);
  expect((await answered).status(), 'the evidence route answers 200').toBe(200);
  const answer = await page.request.get('api/v1/orders/' + id + '/evidence');
  expect(answer.status(), 'the evidence route answers 200').toBe(200);
  const body = await answer.json();
  const inbound: { shipmentId: string; pastCommitted: boolean; whatItFrees: Record<string, number | boolean | null> }[] = body.inbound;

  // Every undelivered shipment of the reference that carries a blocking part is listed, none left out.
  const carrying = ref.board.inbound.filter((s) => s.lines.some((l) => blockerParts.has(l.part)));
  expect(inbound.map((s) => s.shipmentId).sort(), 'the shipments listed').toEqual(carrying.map((s) => s.shipment).sort());

  // The effects worked out are the first of the order: past the promised date first, then by promised date, then by id.
  const computed = inbound.filter((s) => s.whatItFrees.computed === true);
  const notComputed = inbound.filter((s) => s.whatItFrees.computed === false);
  expect(notComputed.length, 'shipments past the limit').toBeGreaterThan(0);
  expect(computed.length + notComputed.length, 'every shipment is one or the other').toBe(inbound.length);
  const order96 = [...carrying].sort(
    (a, b) => Number(b.pastCommitted) - Number(a.pastCommitted) || a.committed.localeCompare(b.committed) || a.shipment.localeCompare(b.shipment),
  );
  expect(computed.map((s) => s.shipmentId).sort(), 'the shipments worked out').toEqual(
    order96.slice(0, computed.length).map((s) => s.shipment).sort(),
  );
  for (const s of computed) {
    const effect = ref.extras.effects.find((e) => e.shipmentId === s.shipmentId)!;
    expect([s.whatItFrees.ordersGained, s.whatItFrees.ordersLost], `effect of ${s.shipmentId}`).toEqual([effect.ordersGained, effect.ordersLost]);
  }
  for (const s of notComputed) {
    const counts = ['ordersGained', 'basketsGained', 'ordersLost', 'basketsLost', 'netOrders', 'netBaskets'].map((k) => s.whatItFrees[k]);
    expect(counts, `no figures for ${s.shipmentId}`).toEqual(counts.map(() => null));
  }

  // On the panel: the shipments past their promised date in full, the others under one row until asked for.
  const panel = page.getByTestId('evidence-panel');
  const list = panel.getByTestId('evidence-inbound');
  await expect(list).toBeVisible({ timeout: 30_000 });
  const past = inbound.filter((s) => s.pastCommitted).length;
  const others = inbound.length - past;
  await expect(list.getByTestId('ships-more')).toContainText(`${count(others)} more expected shipment${others === 1 ? '' : 's'}`);
  await list.getByTestId('ships-more').getByRole('button', { name: 'Show them' }).click();
  await expect(list.locator('[data-testid^="shipment-"]:not([data-testid^="shipment-status-"])')).toHaveCount(inbound.length);

  for (const s of notComputed) {
    const effect = list.getByTestId(`effect-${s.shipmentId}`);
    await expect(effect, `effect of ${s.shipmentId}`).toHaveAttribute('data-fact-id', `effect:${s.shipmentId}`);
    await expect(effect, `effect of ${s.shipmentId}`).toContainText(/not calculated/i);
    await expect(effect.locator('.ev-gain, .ev-cost'), `no figures for ${s.shipmentId}`).toHaveCount(0);
  }
  for (const s of computed) {
    const effect = list.getByTestId(`effect-${s.shipmentId}`);
    await expect(effect.locator('.ev-gain'), `gain of ${s.shipmentId}`).toContainText(`${count(s.whatItFrees.ordersGained as number)} more orders ready`);
    await expect(effect.locator('.ev-cost'), `cost of ${s.shipmentId}`).toContainText(new RegExp(`\\b${count(s.whatItFrees.ordersLost as number)}\\b`));
  }

  // The reason, once, under the list, after the basis in force.
  const basis = body.rulesInForce.overdueBasis === 'past_eta' ? 'expected' : 'promised';
  const reason = `Effects are calculated for up to ${computed.length} shipments: those past their ${basis} date first, then the rest by promised date, earliest first.`;
  const text = await list.innerText();
  expect(text.split(reason).length - 1, 'the reason, said once').toBe(1);
  await expect(list).toContainText(`Not calculated for ${notComputed.length} of these ${inbound.length} shipments.`);

  await list.scrollIntoViewIfNeeded();
  await page.screenshot({ path: join(out, 'a-71-effect-limit-dark.png') });
  await page.emulateMedia({ colorScheme: 'light' });
  await page.screenshot({ path: join(out, 'a-71-effect-limit-light.png') });
});

// "Why not?" on a phone: the window's first sheet, nothing scrolled inside it, holds the one reason and "What if this
// order went first?", above what to do first.
test('puts "What if this order went first?" on the first sheet of a phone', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The first sheet is a phone\'s.');
  test.setTimeout(120_000);
  await expectProductLoopDone(page.request);
  await page.goto('./#/orders/ee05a91c-f442-4a86-847b-0d0cd7c277d9');
  const first = page.getByTestId('evidence-first-line');
  await expect(first).toBeVisible({ timeout: 60_000 });
  const button = page.getByRole('button', { name: 'What if this order went first?' });
  await expect(button).toBeInViewport({ ratio: 1 });
  expect(
    await page.locator('.evidence-window-content').evaluate((el) => el.scrollTop),
    'the sheet as it opened, nothing scrolled',
  ).toBe(0);
  const [why, what] = [await first.boundingBox(), await button.boundingBox()];
  expect(what!.y, 'under the reason').toBeGreaterThan(why!.y + why!.height - 1);
  const action = page.getByTestId('evidence-action');
  if (await action.count()) expect((await action.boundingBox())!.y, 'above what to do first').toBeGreaterThan(what!.y);
});
