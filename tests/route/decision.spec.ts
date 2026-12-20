import { test, expect, type APIRequestContext } from '@playwright/test';
import { candyCanesEpisode } from './shortages';
import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import {
  AFTER_DECISION,
  AFTER_DETAILS,
  DOCK_BRIEF,
  FIX_CONDITION,
  IF_RECEIVED_ALONE,
  RECEIPT_COLUMN,
  RECORD,
  RECORD_RECEIPT,
  SHOW_ON_BOARD,
  SIGN_IN,
  andMoreOrders,
  afterDecisionReceipt,
  decisionSaved,
  dockBrief,
  firstQuantity,
  fixEffectLine,
  listDate,
  lostListHeading,
  orderListRow,
  othersDueToday,
  receivedAloneCell,
  recordReceiptLabel,
  shortPart,
  showOnBoardName,
  type OrderList,
} from './page-words';

// The options' heading once the product has analysed the issue: its issue analysis keeps them.
const OPTIONS_IN_PRODUCT = "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis";

// AC-33: the candy-cane shortage raised, analysed, decided and recorded on one screen, in a real browser against a
// fresh warm F1 of its own. The test opens the shortage from the shortage list, waits for the rules' proposal, chooses
// "Ask the dock" and reloads. On a fixture where the shortage has been decided already, "Ask the dock" is never offered
// and the test fails, so it cannot pass on a decision that something else made. The screenshot of the decided screen
// and the decide call's correlation id are saved under fixed names in the run's output folder, so the harness can keep
// them with the check's evidence and find the call's log line by its id.
//
// This browser holds no product credential and never asks for one. The product's own record of the issue (closed,
// resolved by the analysis process, option A taken) is read on the instance by the harness. What the browser proves
// is the state the application records only after the product has reported the issue closed in exactly that way:
// "decided", read back through the application's own shortage route.

// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
// In Firefox and WebKit the test runs after Chromium's on the same start, which has decided the shortage: those two
// first put the workspace back to its first start, so each decides a shortage that nothing else has decided.
const AFTER_CHROMIUM = new Set(['after-decide-firefox', 'after-decide-webkit']);
test.beforeEach(async ({ request }, testInfo) => {
  if (AFTER_CHROMIUM.has(testInfo.project.name)) {
    const now = await request.get('api/v1/workspace');
    expect(now.status(), 'GET /workspace answers 200').toBe(200);
    const generation = (await now.json()).context.generation as number;
    const reset = await request.post('api/v1/workspace/reset', {
      headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
      data: {},
    });
    expect(reset.status(), 'the reset answers 200').toBe(200);
  }
  episodeId = await candyCanesEpisode(request);
});
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// The figures the shortage route gives for one shipment received alone.
interface Effect {
  computed: boolean;
  ordersGained: number | null;
  ordersLost: number | null;
  gainedDueNow?: number | null;
  netOrders: number | null;
  netBaskets: number | null;
  lostByPart?: { partId: string; partName: string | null }[] | null;
  lostOrders?: OrderList | null;
}
interface Inbound {
  shipmentId: string;
  supplierName: string;
  committed: string;
  eta: string;
  pastCommitted: boolean;
  lines: { partId: string; quantity: number; purchaseOrderId?: string | null }[];
  whatItFrees: Effect;
}
const hasEffect = (e: Effect) => e.computed && e.ordersGained !== null && e.ordersLost !== null;

// The lowest and highest of one figure over the shipments, or null when one of them does not give it.
function rangeOf(list: Inbound[], figure: (e: Effect) => number | null): [number, number] | null {
  const values = list.map((s) => (s.whatItFrees.computed ? figure(s.whatItFrees) : null));
  if (values.length === 0 || values.some((v) => v === null)) return null;
  const n = values as number[];
  return [Math.min(...n), Math.max(...n)];
}

// Every install stage is listed by the readiness route, whatever its answer; the decision loop needs the last stage,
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

// The marked row of the undelivered shipments before any receipt is recorded, as docs/JUDGES.md quotes it.
const MARKED_ROW_BEFORE_ANY_RECEIPT = 'Frees the 3 orders due now; none become short';

test('thin slice', async ({ page, browserName }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test decides the shortage once; a second browser would meet it already decided.');
  // The page's start, the analysis (the server gives it at most 120 seconds), the decision (at most 60 seconds) and a
  // reload fit well inside the 300 seconds this test allows.
  test.setTimeout(300_000);

  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  await page.goto('./');

  // The shortage list stands for Lakeview's panel on the plain page.
  const shortages = page.getByRole('region', { name: 'Shortages' });
  const open = shortages.getByTestId(`shortage-${episodeId}`).getByRole('link', { name: 'See the shortage' });
  // The list shows once the page has started its workspace and read the shortages.
  await expect(open).toBeVisible({ timeout: 30_000 });
  await open.click();

  // The view shows once the page has read the shortage.
  await expect(page.getByRole('heading', { level: 2, name: 'Evidence · issue' })).toBeVisible({ timeout: 30_000 });

  // The block under the heading weighs the first shipment past its promised date in two sentences: the shipment with
  // its quantity in packs where the ingredient's name gives a count, its promised date and how late it is, then what
  // receiving it would change, gain and cost together, with why the cost falls where it does. Its figures are the
  // shortage route's own.
  const read = await page.request.get(`api/v1/shortages/${episodeId}`);
  expect(read.status(), 'the shortage route answers').toBe(200);
  const shortage = await read.json();
  const partId: string = shortage.shortage.partId;
  const partName: string = shortage.shortage.partName;
  const planningDate: string = shortage.context.planningDate;
  const inbound: Inbound[] = shortage.evidence.inbound;
  const ship = inbound.find((s) => s.pastCommitted) ?? inbound[0];
  expect(ship, 'a shipment on the way for the block').toBeTruthy();
  const quantity = ship.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);
  const fix = page.getByTestId('shortage-fix');
  // The result leads the view; the paragraph that says how it comes about stands under "How the options were ranked",
  // closed until its heading is pressed.
  await expect(page.getByTestId('shortage-result')).toBeVisible();
  await expect(fix.getByTestId('fix-shipment')).toBeHidden();
  await page.getByTestId('fold-ranked-summary').click();
  await expect(fix.getByTestId('fix-shipment')).toBeVisible();
  await expect(fix.getByTestId('fix-shipment')).toHaveText(
    new RegExp(
      `^Shipment from ${escape(ship.supplierName)}: ${escape(firstQuantity(quantity, partName))}, promised \\w{3} \\d{1,2} \\w{3}( \\d{4})?, ` +
        `(\\d+ days? late|due today.*|expected today|past its expected date.*|not yet due.*)\\.$`,
    ),
  );
  const e = ship.whatItFrees;
  if (e.computed && e.ordersGained !== null && e.ordersLost !== null && e.netOrders !== null && e.netBaskets !== null) {
    await expect(fix.getByTestId('fix-effect-line')).toHaveText(
      fixEffectLine({ ...e, ordersGained: e.ordersGained, ordersLost: e.ordersLost, netOrders: e.netOrders, netBaskets: e.netBaskets }),
    );
    await expect(fix.getByTestId('fix-condition')).toHaveText(FIX_CONDITION);
    // The count of the orders it would make short opens the list of them in place, from the route's own list: each
    // order's store, queue position, ship date and baskets, with "Show on the board", and how many more past the limit.
    const lost = e.lostOrders;
    if (e.ordersLost > 0 && lost && lost.orders.length > 0) {
      const opener = fix.getByTestId('fix-lost-open');
      await expect(opener).toHaveAttribute('aria-expanded', 'false');
      await opener.click();
      await expect(opener).toHaveAttribute('aria-expanded', 'true');
      await expect(fix.getByTestId('fix-lost-heading')).toHaveText(lostListHeading(e.lostByPart));
      const rows = fix.getByTestId('fix-lost-list').locator(':scope > li.sh-orders-row');
      await expect(rows).toHaveCount(lost.orders.length);
      const named = (e.lostByPart?.length ?? 0) > 1;
      for (const o of lost.orders) {
        const row = fix.getByTestId(`fix-lost-list-${o.position}`);
        const text = orderListRow(o, listDate(o.committedShipDate, planningDate));
        await expect(row.locator('span').first()).toHaveText(named ? new RegExp(`^${escape(text)}, short of .+$`) : text);
        await expect(row.getByRole('button', { name: showOnBoardName(o.customerName, o.position), exact: true })).toHaveText(SHOW_ON_BOARD);
      }
      if (lost.more > 0) await expect(fix.getByTestId('fix-lost-list-more')).toHaveText(andMoreOrders(lost.more, false));
      else await expect(fix.getByTestId('fix-lost-list-more')).toHaveCount(0);
      // Where the route lists them all, they are the reference calculation's for this shipment's effect, by id.
      const effects: { shipmentId: string; lost: { orderId: string }[] }[] = JSON.parse(
        readFileSync(join(referenceDir, 'extras.json'), 'utf8'),
      ).effects;
      const ids = lost.orders.map((o) => o.orderId).sort();
      if (lost.more === 0) {
        expect(
          effects.some((x) => x.shipmentId === ship.shipmentId && x.lost.map((l) => l.orderId).sort().join() === ids.join()),
          "the listed orders are the reference effect's lost orders",
        ).toBe(true);
      }
      await fix.screenshot({ path: join(out, 'a-86-the-ten.png') });
      await opener.click();
      await expect(opener).toHaveAttribute('aria-expanded', 'false');
    }
  } else {
    await expect(fix.getByTestId('fix-effect-line')).toHaveText('If it is received: not calculated.');
  }

  // Every undelivered shipment stands under its own heading, closed until pressed.
  await page.getByTestId('fold-shipments-summary').click();
  // After it, the other shipments promised or expected on or before the planning date, each weighed as if it alone
  // were received: their count, then the lowest and highest of what they would make ready and leave short, from the
  // route's own effects; the count alone where one of them carries no effect, and no sentence where there are none.
  const others = inbound.filter(
    (s) => s.shipmentId !== ship.shipmentId && (s.committed.slice(0, 10) <= planningDate || s.eta.slice(0, 10) <= planningDate),
  );
  const othersLine = othersDueToday({
    partName,
    shipments: others.length,
    gained: rangeOf(others, (x) => x.ordersGained),
    lost: rangeOf(others, (x) => x.ordersLost),
    net: rangeOf(others, (x) => (x.ordersGained === null || x.ordersLost === null ? null : x.ordersGained - x.ordersLost)),
  });
  if (othersLine) await expect(page.getByTestId('fix-others')).toHaveText(othersLine);
  else await expect(page.getByTestId('fix-others')).toHaveCount(0);

  // The shipments table gives each shipment's own effect in its last column, "If received alone", in the route's
  // order: the orders it would make ready and the ready orders it would leave short, each read from the route's answer,
  // and an empty cell where the answer carries no effect. The shipment the rules ask about and at least one other
  // carry one. No row is ranked: the rows keep the route's order. One row is marked, the one that makes the most orders
  // ready while no ready order becomes short.
  const table = page.locator('table').filter({ has: page.getByRole('columnheader', { name: IF_RECEIVED_ALONE, exact: true }) });
  await expect(table).toHaveCount(1);
  const rows = table.locator('tbody tr');
  await expect(rows).toHaveCount(inbound.length);
  expect(
    await rows.evaluateAll((list) => list.map((r) => r.getAttribute('data-testid'))),
    "the table's rows in the route's order",
  ).toEqual(inbound.map((s) => `inbound-${s.shipmentId}`));
  // Where the workspace records receipts, each row ends with "Record receipt", named for a reader by its shipment, under
  // a column whose name is for a screen reader only; a read-only workspace draws none.
  const recording = !shortage.context.readOnly;
  await expect(table.getByRole('columnheader', { name: RECEIPT_COLUMN, exact: true })).toHaveCount(recording ? 1 : 0);
  for (const s of inbound) {
    const record = table.getByTestId(`record-receipt-${s.shipmentId}`);
    if (recording) {
      const qty = s.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);
      await expect(record).toHaveText(RECORD_RECEIPT);
      await expect(record).toHaveAttribute('aria-label', recordReceiptLabel(s.supplierName, firstQuantity(qty, partName)));
    } else await expect(record).toHaveCount(0);
  }
  // No two rows' buttons are named alike: each name says which shipment it records.
  if (recording) {
    const names = await table.locator('[data-testid^="record-receipt-"]').evaluateAll((list) =>
      list.map((b) => b.getAttribute('aria-label') ?? ''),
    );
    expect(new Set(names).size, 'each row names its own shipment').toBe(inbound.length);
  }
  await expect(table.getByTestId('suggested-shipment')).toHaveCount(1);
  await expect(table.getByTestId('suggested-shipment')).toHaveText(/^Frees .+; none become short$/);
  // Before any receipt the marked row reads as the judges' guide quotes it, word for word: the three orders due now
  // that the candy canes block are the ones it frees.
  if (shortage.evidence.receipts.length === 0)
    await expect(table.getByTestId('suggested-shipment')).toHaveText(MARKED_ROW_BEFORE_ANY_RECEIPT);
  // After the effect, for a reader of words, what the row frees of the orders due now that the candy canes block: the
  // signed figure beside it says the same to the eye only.
  const blocked = shortage.shortage.figures.blockedOrders;
  const dueNow: number = blocked.overdue + blocked.today;
  const freesDueNow = (freed: number) =>
    dueNow === 0 || freed === 0
      ? ''
      : freed === dueNow
        ? `; frees the ${dueNow} ${dueNow === 1 ? 'order' : 'orders'} due now`
        : `; frees ${freed} of the ${dueNow} orders due now`;
  // Gained, lost and net, never one alone: the net as the answer gives it, with its sign.
  const netWords = (net: number) => `; net ${net > 0 ? '+' : ''}${net}`;
  for (const s of inbound) {
    const cell = table.getByTestId(`received-alone-${s.shipmentId}`);
    const w = s.whatItFrees;
    if (hasEffect(w))
      await expect(cell, `the effect of ${s.shipmentId} alone`).toHaveText(
        receivedAloneCell(w.ordersGained!, w.ordersLost!) + netWords(w.netOrders!) + freesDueNow(w.gainedDueNow ?? 0),
      );
    else await expect(cell, `no effect given for ${s.shipmentId}`).toHaveText('');
  }
  expect(hasEffect(ship.whatItFrees), 'the route gives the effect of the shipment the rules ask about').toBe(true);
  expect(
    inbound.filter((s) => s.shipmentId !== ship.shipmentId && hasEffect(s.whatItFrees)).length,
    'the route gives the effect of at least one other shipment',
  ).toBeGreaterThan(0);
  const drawn = await rows.evaluateAll((list) =>
    list.map((r) => {
      const cell = r.querySelector('[data-testid^="received-alone-"]') as HTMLElement;
      const button = r.querySelector('[data-testid^="record-receipt-"]');
      const look = (el: Element) => {
        const css = getComputedStyle(el);
        return [el.className, css.fontWeight, css.fontStyle, css.color, css.backgroundColor, css.outlineStyle].join('|');
      };
      const plain = getComputedStyle(cell);
      return {
        marked: r.hasAttribute('data-suggested'),
        row: look(r),
        cell: look(cell),
        receipt: button ? [look(button.closest('td')!), look(button)].join('/') : '',
        marks: ['aria-current', 'aria-selected'].filter((a) => r.hasAttribute(a) || cell.hasAttribute(a)),
        // Inside the cell, only the plain spans that keep each figure on one line: nothing drawn apart from the text.
        inside: Array.from(cell.querySelectorAll('*')).filter((el) => {
          const css = getComputedStyle(el);
          return el.tagName !== 'SPAN' || css.fontWeight !== plain.fontWeight || css.color !== plain.color || css.backgroundColor !== 'rgba(0, 0, 0, 0)';
        }).length,
      };
    }),
  );
  // Every row is drawn as the first row that is not marked; the marked row differs only in its receipt cell, tinted in
  // the mark's colour, whose Record receipt keeps the outline of every other row's (the solid one is the next step's,
  // after a decision).
  const plainRow = drawn.find((d) => !d.marked)!;
  for (const [i, d] of drawn.entries()) {
    expect({ row: d.row, cell: d.cell, receipt: d.marked ? plainRow.receipt : d.receipt, marks: d.marks, inside: d.inside }, `row ${i + 1} drawn as the first row not marked`).toEqual({
      row: plainRow.row,
      cell: plainRow.cell,
      receipt: plainRow.receipt,
      marks: [],
      inside: 0,
    });
    if (d.marked && recording) expect(d.receipt, 'the marked row draws its receipt apart').not.toBe(plainRow.receipt);
  }
  // The marked row's Record receipt keeps the outline style of every other row's.
  if (recording) {
    const buttons = await rows.evaluateAll((list) =>
      list.map((r) => {
        const b = r.querySelector('[data-testid^="record-receipt-"]')!;
        const c = getComputedStyle(b);
        return { marked: r.hasAttribute('data-suggested'), look: [b.className, c.fontWeight, c.color, c.backgroundColor].join('|') };
      }),
    );
    const plainButton = buttons.find((b) => !b.marked)!.look;
    expect(buttons.find((b) => b.marked)!.look, "the marked row's Record receipt in the outline style").toBe(plainButton);
  }
  expect(drawn.filter((d) => d.marked)).toHaveLength(1);

  // Under it, the product's three steps on one line: the issue raised, analysed, and the decision task. The issue's id,
  // the process's name, each step's own page and the line that says those pages ask for the product's sign-in are in
  // the product's record, one press away.
  const steps = page.getByTestId('product-steps');
  await expect(steps).toContainText('In Supply Chain Orchestrator');
  for (const step of ['raise', 'analyse', 'task']) await expect(steps.getByTestId(`product-step-${step}`)).toBeVisible();
  await expect(steps.getByTestId('product-step-raise')).toContainText('Issue raised');
  await expect(steps.getByTestId('product-step-analyse')).toContainText('Analysed');
  await expect(steps.getByTestId('product-steps-sign-in')).toHaveCount(0);

  // The product's analysis must finish within 120 seconds of its first call, or the server ends it as failed; ten
  // seconds more cover the page's next read of the shortage. With no model key set the rules rank the options, and the
  // chip's tooltip says that a model may re-rank what the rules allow when a provider, a priced model and its key are
  // set.
  const analysisWait = 130_000;
  const rankingNote = 'A language model may re-rank the options the rules allow when a provider, a priced model and its key are set; they are not all set here.';
  await expect(page.getByTestId('proposal-source')).toHaveText('Ranked by rules', { timeout: analysisWait });
  await expect(page.getByTestId('proposal-source')).toHaveAccessibleDescription(rankingNote);
  // Beside the ranking, the options' heading names where the product keeps them; under the advice, the rule it follows.
  await expect(page.getByRole('heading', { level: 3, name: OPTIONS_IN_PRODUCT, exact: true })).toBeVisible();
  await expect(page.getByTestId('shortage-rule')).toHaveText(
    'The rules ask first about the delivery that makes the most orders due now ready without making a ready order short.',
    { timeout: 30_000 },
  );
  // How the options were ranked stands beside their heading, once, and the lower box that weighed the same shipment
  // again is gone.
  await expect(
    page.locator('[data-kit-tour="shortage-options"]').getByTestId('proposal-source'),
  ).toHaveText('Ranked by rules');
  await expect(page.getByTestId('fix-pick')).toHaveCount(1);
  await expect(page.locator('[data-kit-tour="shortage-options"]').getByTestId('fix-pick')).toHaveCount(1);
  await expect(page.getByRole('heading', { name: `If the ${shortPart(partName)} are received`, exact: true })).toHaveCount(0);
  // The option cards can be chosen only while the decision issue awaits a decision, so this also shows the analysis
  // reached that state on this screen. Choosing a card decides nothing: the one Decide button under the cards, which
  // then names the chosen option, makes the decision.
  const dockCard = page
    .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
    .getByRole('radio', { name: /^A Ask the dock/ });
  await expect(dockCard).toBeEnabled({ timeout: analysisWait });
  await dockCard.check();
  const askTheDock = page.getByTestId('decide-button');
  await expect(askTheDock).toHaveAccessibleName('Decide: ask the dock');
  await expect(askTheDock).toBeEnabled();

  // In the product's record, the analysis is named by the product's process once that process has called Contrast, as
  // the shortage route says; a link to each step's own page is offered only where the route gives its address, with
  // the line that says it asks for the product's sign-in.
  const analysed = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
  const issue = analysed.shortage.decisionIssue;
  const processName: string | null = issue?.productSteps?.analyse?.processName ?? null;
  await steps.getByTestId('product-record-open').click();
  const places = steps.getByTestId('product-places');
  await expect(places.getByTestId('product-place-analyse')).toContainText(
    processName ? `Analysed by ${processName}` : 'Analysed by its analysis process',
  );
  for (const [field, id] of [['issueUrl', 'open-issue'], ['analysisUrl', 'open-analysis']] as const) {
    const address: string | null | undefined = issue?.[field];
    if (address) await expect(places.getByTestId(id)).toHaveAttribute('href', address);
    else await expect(places.getByTestId(id)).toHaveCount(0);
  }
  const linked = (await places.locator('[data-testid="open-issue"], [data-testid="open-analysis"], [data-testid="open-worklist"]').count()) > 0;
  if (linked) await expect(places.getByTestId('product-steps-sign-in')).toHaveText(SIGN_IN.administrator);
  else await expect(places.getByTestId('product-steps-sign-in')).toHaveCount(0);
  await steps.getByTestId('product-record-open').click();
  // Beside the Decide button, before the press: what the press records, that Contrast contacts nobody, that it is
  // final, and that on this practice data Reset this workspace puts everything back.
  await expect(page.getByTestId('decide-note')).toHaveText(
    'This records your choice in Supply Chain Orchestrator. Contrast contacts nobody: the call to the dock is yours. A decision cannot be taken back. This is practice: Reset this workspace puts everything back.',
  );

  // Under the Decide button, the call the chosen option leaves to the reader: one button copies a short message for
  // the dock, built from the shortage's answer and the workspace's rules, and the page shows what it copied. Copying
  // sends nothing and records nothing: the decision is still to make.
  const dockOption = issue.options.find((o: { optionId: string }) => o.optionId === 'ask_dock');
  const dockShip: Inbound = analysed.evidence.inbound.find((s: Inbound) => s.shipmentId === dockOption.shipmentId);
  const rules = (await (await page.request.get('api/v1/workspace')).json()).rules;
  const briefDueNow = analysed.shortage.figures.blockedOrders.overdue + analysed.shortage.figures.blockedOrders.today;
  // Each line names the purchase order the product's data puts it on: the reference calculation's, line by line.
  const refShip = JSON.parse(readFileSync(join(referenceDir, 'board.json'), 'utf8')).inbound.find(
    (s: { shipment: string }) => s.shipment === dockShip.shipmentId,
  );
  const refOrder = (l: { partId: string; quantity: number }) =>
    refShip.lines.find((r: { part: string; qty: number }) => r.part === l.partId && r.qty === l.quantity)?.purchaseOrder;
  for (const l of dockShip.lines) {
    expect(l.purchaseOrderId, `the purchase order of the line of ${l.partId}`).toBe(refOrder(l));
  }
  const purchaseOrders = [...new Set(dockShip.lines.map((l) => l.purchaseOrderId).filter((o): o is string => !!o))];
  expect(purchaseOrders.length, 'the shipment names its purchase order').toBeGreaterThan(0);
  const wantedBrief = dockBrief({
    optionId: 'ask_dock',
    shipmentId: dockShip.shipmentId,
    purchaseOrders,
    supplierName: dockShip.supplierName,
    quantity: dockShip.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0),
    partName,
    committed: dockShip.committed,
    eta: dockShip.eta,
    pastCommitted: dockShip.pastCommitted,
    shelfLife:
      briefDueNow > 0
        ? { days: rules.shelfLifeDays, lastDay: rules.shelfLifeLastDay, keepTo: rules.boundaryForPlanningDate }
        : null,
  });
  // Only Chromium lets a test grant the clipboard's permissions and read it back; Firefox and WebKit copy on the press
  // as a visitor's browser does, and the page's own words and the message shown are held in all three.
  const readsClipboard = browserName === 'chromium';
  if (readsClipboard) await page.context().grantPermissions(['clipboard-read', 'clipboard-write']);
  const brief = page.getByTestId('dock-brief');
  const posts = { count: 0 };
  const countPost = (r: { method: () => string }) => void (r.method() === 'POST' && (posts.count += 1));
  page.on('request', countPost);
  await brief.getByRole('button', { name: DOCK_BRIEF.copyForDock, exact: true }).click();
  await expect(brief.getByTestId('dock-brief-status')).toHaveText(DOCK_BRIEF.copied);
  await expect(brief.getByRole('textbox', { name: 'The message' })).toHaveValue(wantedBrief);
  expect(wantedBrief, 'the message names the purchase order').toContain(
    `(purchase order ${purchaseOrders[0].slice(0, 8)}`,
  );
  const copied = readsClipboard ? await page.evaluate(() => navigator.clipboard.readText()) : wantedBrief;
  expect(copied, 'the clipboard holds the message shown').toBe(wantedBrief);
  page.off('request', countPost);
  expect(posts.count, 'copying the message sends nothing').toBe(0);
  await expect(askTheDock).toBeEnabled();
  writeFileSync(join(out, 'dock-brief.txt'), `${copied}\n`);
  await brief.screenshot({ path: join(out, 'dock-brief.png') });

  const decideAnswer = page.waitForResponse(
    (r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith(`/shortages/${episodeId}/decide`),
    // The decide call answers at once with an operation; the product is told afterwards.
    { timeout: 30_000 },
  );
  await askTheDock.click();
  const answer = await decideAnswer;
  expect(answer.status(), 'Decide answers 202 with an operation').toBe(202);
  const body = await answer.json();
  expect(body.operation.kind).toBe('decision');
  const correlationId = answer.headers()['x-correlation-id'];
  expect(correlationId).toMatch(/^c-[0-9a-f]{24}$/);
  expect(body.operation.correlationId).toBe(correlationId);
  writeFileSync(join(out, 'a-33-decide-correlation-id.txt'), `${correlationId}\n`);

  // The product must record the choice within 60 seconds of the first attempt, or the server ends the decision as
  // failed; ten seconds more cover the page's next read.
  const decisionArea = page.getByTestId('decision-area');
  await expect(decisionArea).toContainText(/Decided \d\d:\d\d \S+: ask the dock/, { timeout: 70_000 });
  // The result and the next step come into view together, below the sticky header, without a scroll by the reader.
  await expect
    .poll(
      () =>
        page.evaluate(() => {
          const header = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
          const line = document.querySelector('[data-testid="decided-line"]')?.getBoundingClientRect();
          const step = document.querySelector('[data-testid="next-step"]')?.getBoundingClientRect();
          return !!line && !!step && line.top >= header && step.bottom <= window.innerHeight;
        }),
      { timeout: 5_000 },
    )
    .toBe(true);
  await page.screenshot({ path: join(out, 'after-decide-in-view.png') });
  // The decision is said once: the title goes on saying what is still short, as before the decision, and the decided
  // line under the cards is the one line that says "Decided".
  await expect(page.getByTestId('shortage-title').getByTestId('shortage-state-line')).toHaveText(/^[\d,]+ orders? due now blocked\.$/);
  expect((await page.locator('.sh-panel').innerText()).match(/Decided \d\d:\d\d/g) ?? [], 'one line says Decided').toHaveLength(1);
  // The decided text states the decision once, in the product's own sentence from the shortage route; under it, that the
  // decision is saved and frees no order by itself, with the product's issue id behind "Details"; then that Contrast
  // contacted nobody, and what asks for the next decision.
  const decided = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
  const sentence: string = decided.shortage.actionOutstanding?.sentence ?? '';
  expect(sentence, "the product's sentence for the decision").toMatch(/^Decided \d\d:\d\d: ask the dock( about .+, promised [^.]+)?\.$/);
  // The page puts the zone's short name after the sentence's time, as after every time it shows.
  await expect(decisionArea.getByTestId('decided-line')).toHaveText(
    new RegExp(`^${escape(sentence).replace(/^Decided (\d\d:\d\d)/, 'Decided $1 \\S+')}$`),
  );
  await expect(decisionArea.getByTestId('decided-saved')).toHaveText(
    decisionSaved(decided.shortage.figures.blockedOrders, decided.shortage.partName),
  );
  const uid: string | null = decided.shortage.decisionIssue.productIssueUid ?? null;
  if (uid) {
    const ids = decisionArea.getByTestId('decided-issue');
    await expect(ids.locator('summary')).toHaveText(AFTER_DETAILS.word);
    await expect(ids.locator('li')).toHaveText([AFTER_DETAILS.issue(uid)]);
    await expect(decisionArea.getByTestId('decided-saved')).not.toContainText(uid.slice(0, 8));
  }
  // One line says the act the decision leaves to the reader, then that Contrast sent nothing; what asks for a new
  // decision is in the Decided line's explanation, so no paragraph about the call stands under it.
  await expect(decisionArea.getByTestId('next-line')).toHaveText(`${AFTER_DECISION.askDock} ${AFTER_DECISION.nothingSent}`);
  await expect(decisionArea.getByTestId('next-line-act')).toHaveText(AFTER_DECISION.askDock);
  // Two beats: the act in weight 600, the rest of the line in the regular weight.
  await expect(decisionArea.getByTestId('next-line-act')).toHaveCSS('font-weight', '600');
  await expect(decisionArea.getByTestId('next-line')).toHaveCSS('font-weight', '400');
  await expect(decisionArea.getByTestId('decided-after')).toHaveCount(0);
  // The chosen card says it is the decision (its time is the decided line's); the others are greyed; one next step is
  // named: the receipt, from the shipment's own row.
  await expect(page.getByTestId('option-ask_dock').getByTestId('your-decision')).toHaveText(/^Your decision$/);
  for (const r of await page.getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true }).getByRole('radio').all())
    await expect(r).toBeDisabled();
  // The shipment asked about is the table's marked row, the one that frees orders with none becoming short, so the step
  // names it and points at its row.
  const next = decisionArea.getByTestId('next-step');
  const markedRow = page.locator('tr').filter({ has: page.getByTestId('suggested-shipment') });
  await expect(markedRow).toHaveCount(1);
  const markedShipment = (await markedRow.getAttribute('data-testid'))!.replace(/^inbound-/, '');
  const marked = decided.evidence.inbound.find((s: { shipmentId: string }) => s.shipmentId === markedShipment);
  // The next step is the one solid button, named as the packs control names the shipment: "Record receipt of today's
  // 117 packs". Its description is the line above it.
  await expect(next).toHaveText(/^Record receipt of (today's|the late|.+'s?) [\d,]+ \S+$/);
  const markedQuantity = marked.lines
    .filter((l: { partId: string }) => l.partId === decided.shortage.partId)
    .reduce((n: number, l: { quantity: number }) => n + l.quantity, 0);
  await expect(next).toHaveText(
    afterDecisionReceipt(marked, markedQuantity, decided.shortage.partName, decided.context.planningDate),
  );
  await expect(next).toHaveAttribute('data-variant', 'filled');
  await expect(next).toHaveAccessibleDescription(`${AFTER_DECISION.askDock} ${AFTER_DECISION.nothingSent}`);
  // Beside it, in the same row, the message to copy.
  await expect(decisionArea.getByTestId('after-row').getByTestId('dock-brief-copy')).toHaveText(DOCK_BRIEF.copyForDock);
  // Measured, not held: how many filled buttons share the screen with it (the shipments' marked row has its own).
  const filled = await page.evaluate(() =>
    [...document.querySelectorAll<HTMLElement>('.mantine-Button-root')]
      .filter((b) => (b.dataset.variant ?? 'filled') === 'filled')
      .filter((b) => {
        const r = b.getBoundingClientRect();
        return r.width > 0 && r.height > 0 && r.bottom > 0 && r.top < window.innerHeight;
      })
      .map((b) => b.textContent?.trim() ?? ''),
  );
  writeFileSync(
    join(out, 'a-33-filled-in-view.txt'),
    `${page.viewportSize()?.width}x${page.viewportSize()?.height}: ${filled.length}\n${filled.join('\n')}\n`,
  );
  // The step names the shipment asked about, so no sentence says why it names another.
  await expect(decisionArea.getByTestId('next-why')).toHaveCount(0);
  // The step opens that shipment's receipt at once, the same dialog its row's own button opens, and marks its row.
  await expect(next).toHaveAttribute('aria-haspopup', 'dialog');
  await next.click();
  const receipt = page.getByRole('dialog');
  await expect(receipt).toBeVisible();
  await expect(receipt.getByTestId('receipt-shipment-id')).toHaveText(`shipment ${markedShipment.slice(0, 8)}`);
  await expect(markedRow).toHaveAttribute('data-pointed', 'true');
  await page.screenshot({ path: join(out, 'a-33-receipt-from-step.png') });
  // Closed without a receipt (the cross in its title bar), the focus is back on the step.
  await receipt.getByRole('button', { name: 'Close', exact: true }).first().click();
  await expect(receipt).toHaveCount(0);
  await expect(next).toBeFocused();
  // While the call is outstanding the message stays one press away, the same message as before the decision.
  await expect(decisionArea.getByTestId('dock-brief-copy')).toHaveText(DOCK_BRIEF.copyForDock);
  // Once decided, the block no longer offers to decide.
  await expect(page.getByTestId('fix-decide')).toHaveCount(0);
  await page.screenshot({ path: join(out, 'a-33-decided.png'), fullPage: true });

  // The product's own record of the issue, read only, opened beside "In Supply Chain Orchestrator": the rows the
  // record route answers, each under its name, and the line that says decisions are made on this page.
  const recordRead = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith(`/shortages/${episodeId}/product-record`),
    { timeout: 30_000 },
  );
  const showRecord = steps.getByTestId('product-record-open');
  await expect(showRecord).toHaveText(RECORD.show);
  await showRecord.click();
  await expect(showRecord).toHaveAttribute('aria-expanded', 'true');
  const recordAnswer = await recordRead;
  expect(recordAnswer.status(), 'the record route answers 200').toBe(200);
  const productRecord = await recordAnswer.json();
  const panel = page.getByTestId('product-record');
  await expect(panel.getByTestId('product-record-heading')).toHaveText(
    productRecord.readAt ? new RegExp(`^${escape(RECORD.heading)}, read \\d\\d:\\d\\d:\\d\\d \\S+$`) : RECORD.heading,
  );
  await expect(panel.getByTestId('product-record-read-only')).toHaveText(RECORD.readOnly);
  await expect(panel.getByRole('button', { name: RECORD.readAgain, exact: true })).toBeVisible();
  const expectedRows = [
    productRecord.issue ? RECORD.rows.issue : null,
    productRecord.analysis?.status ? RECORD.rows.analysis : null,
    productRecord.analysis?.options?.length ? RECORD.rows.options : null,
    productRecord.task ? RECORD.rows.task : null,
    productRecord.analysis?.actionTaken ?? productRecord.task?.action ? RECORD.rows.action : null,
  ].filter((r): r is NonNullable<typeof r> => r !== null);
  if (expectedRows.length > 0) {
    expect(await panel.getByTestId('product-record-rows').locator('dt').allTextContents(), "the record's rows").toEqual(expectedRows);
    if (productRecord.issue) await expect(panel.getByTestId('product-record-rows')).toContainText(productRecord.issue.uid);
  } else await expect(panel.getByTestId('product-record-rows')).toHaveCount(0);
  await panel.screenshot({ path: join(out, 'a-86-product-record.png') });

  await page.reload();
  // After the reload the page reads the shortage again; the time is shown in the warehouse's time zone.
  await expect(decisionArea).toContainText(/Decided \d\d:\d\d \S+: ask the dock/, { timeout: 30_000 });

  const reread = await page.request.get(`api/v1/shortages/${episodeId}`);
  expect(reread.status(), 'the shortage route answers after the reload').toBe(200);
  const detail = await reread.json();
  expect(detail.shortage.state).toBe('action_outstanding');
  expect(detail.shortage.decisionIssue.state, 'recorded only once the product reports the issue closed by option A').toBe('decided');
  expect(detail.shortage.decisionIssue.chosen.optionId).toBe('ask_dock');
});
