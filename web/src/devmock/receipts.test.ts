import { describe, expect, it } from 'vitest';
import { createMockApi, type MockOptions } from './api';
import { dayAfter } from './nextLot';
import { receiptReference } from './receipts';

type Api = ReturnType<typeof createMockApi>;
const get = async (api: Api, path: string) => {
  const r = await api.handle(new Request(`http://localhost/contrast/api/v1${path}`));
  return { status: r.status, body: await r.json() };
};
const post = async (api: Api, path: string, body: unknown, key: string | null = null) => {
  const headers: Record<string, string> = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
  if (key) headers['Idempotency-Key'] = key;
  const r = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
    }),
  );
  return { status: r.status, body: await r.json(), headers: r.headers };
};

const ref = receiptReference();
const A91 = ref.shipments.a91f55ee.id;
const D988 = ref.shipments.d9882c88.id;
const sc = ref.scenarios;
const packs = (expiryDate: string, quantity = 117) => ({
  shipmentId: A91,
  lines: [{ partId: 'PART001', quantity, expiryDate }],
});
const late = { shipmentId: D988, lines: sc.d988_three_lines.preview.lines };
let keys = 0;
const key = () => `6b0c9e1a-1f2d-4c3b-9a8e-${String(++keys).padStart(12, '0')}`;

async function record(api: Api, body: object, k = key()) {
  const preview = await post(api, '/receipts/preview', body);
  if (preview.status !== 200) return preview;
  return post(api, '/receipts', { ...body, basedOnPlanId: preview.body.basis.planId }, k);
}

describe("the development data's receipts", () => {
  it("reads a shipment's lines with the guide's facts from the reference", async () => {
    const api = createMockApi();
    const a91 = (await get(api, `/shipments/${A91}`)).body;
    expect(a91.canRecord).toBe(true);
    expect(a91.whyNot).toBeNull();
    expect(a91.shipment.received).toBeNull();
    expect(a91.lines).toHaveLength(1);
    expect(a91.lines[0]).toMatchObject({ partId: 'PART001', quantity: 117 });
    expect(a91.lines[0].guide).toEqual({
      stockLots: 7,
      stockExpiredLots: 0,
      stockEarliestExpiry: '2028-01-14',
      stockLatestExpiry: '2028-12-05',
      dueNowFrom: ref.boundaries.dueNow,
      everyOrderFrom: ref.boundaries.latest,
      waitingOrders: sc.a91_suits_every_order.lines[0].waitingOrders,
      waitingDueNow: sc.a91_suits_every_order.lines[0].waitingDueNow,
    });
    const d988 = (await get(api, `/shipments/${D988}`)).body;
    const guide = (part: string) => d988.lines.find((l: { partId: string }) => l.partId === part).guide;
    expect(d988.lines.map((l: { quantity: number }) => l.quantity)).toEqual(
      Object.values(ref.shipments.d9882c88.lines),
    );
    expect(guide('PART002')).toMatchObject({ stockLots: 6, stockEarliestExpiry: '2026-12-15' });
    // The reference lists no lot of PART015, so its guide counts none.
    expect(guide('PART015')).toMatchObject({ stockLots: 0, stockEarliestExpiry: null, waitingOrders: 61 });
    expect((await get(api, '/shipments/00000000-0000-4000-8000-000000000000')).status).toBe(404);
    const shared = createMockApi({ workspace: 'shared' });
    expect((await get(shared, `/shipments/${A91}`)).body).toMatchObject({
      canRecord: false,
      whyNot: 'read_only',
    });
  });

  it('previews the 117 packs as the reference works them out, and stores nothing', async () => {
    const api = createMockApi();
    const before = (await get(api, '/board')).body.context;
    const { status, body } = await post(api, '/receipts/preview', packs('2028-12-31'));
    expect(status).toBe(200);
    const want = sc.a91_suits_every_order;
    expect(body.basis).toEqual({
      planId: before.planId,
      planRevision: before.planRevision,
      workspaceRevision: 0,
    });
    expect(body.change).toMatchObject({
      ordersGained: want.change.ordersGained,
      basketsGained: want.change.basketsGained,
      ordersLost: 0,
      gainedDueNow: want.change.gainedDueNow,
    });
    expect(body.change.gained.orders.slice(0, 3).map((o: { position: number }) => o.position)).toEqual([
      92, 93, 95,
    ]);
    expect(
      body.change.gained.orders.slice(0, 3).map((o: { customerName: string }) => o.customerName),
    ).toEqual(['Main Street Market', 'Lakeview Supermarket', 'Riverbend Pharmacy']);
    expect(body.change.gained.total).toBe(want.change.ordersGained);
    expect(body.change.after.ready).toEqual(want.after.ready);
    expect(body.change.after.dueNow).toMatchObject({ ...want.after.dueNow, short: 0 });
    expect(body.change.shortages.continuing).toEqual([
      { partId: 'PART001', partName: 'Candy Canes (12 ct)', ordersBlocked: 193, dueNowBlocked: 0 },
    ]);
    expect(body.change.shortages.opened.map((x: { partId: string }) => x.partId)).toEqual([]);
    expect(body.lines[0]).toMatchObject({
      suitedOrders: 249,
      waitingOrders: 249,
      unitsPicked: 117,
      shipped: 117,
    });
    expect(body.conditionalEffect).toMatchObject({ computed: true, ordersGained: 56, ordersLost: 0 });
    // Nothing was stored: the board's plan and figures are those of before.
    const after = (await get(api, '/board')).body;
    expect(after.context.planId).toBe(before.planId);
    expect(after.summary.byState.ready.orders).toBe(173);
  });

  it('maps a date through the scan to the case that gives the same figures, and holds no others', async () => {
    const api = createMockApi();
    const short = (await post(api, '/receipts/preview', packs('2026-12-20'))).body;
    expect(short.change.ordersGained).toBe(0);
    expect(short.lines[0]).toMatchObject({
      suitedOrders: 0,
      expiryDate: '2026-12-20',
      expiredOnArrival: false,
    });
    const expired = (await post(api, '/receipts/preview', packs('2026-12-01'))).body;
    expect(expired.lines[0].expiredOnArrival).toBe(true);
    // The date that suits the orders due now only: their boundary, or the day after when the last day is too soon.
    const dueNowOnly = sc.a91_due_now_only.lines[0].expiryDate;
    const few = (await post(api, '/receipts/preview', packs(dueNowOnly))).body;
    expect(few.change.ordersGained).toBe(sc.a91_due_now_only.change.ordersGained);
    expect(few.lines[0]).toMatchObject({ suitedOrders: 3, gainedUsingLot: 3, unitsPicked: 78 });
    const later = (await post(api, '/receipts/preview', packs('2027-06-30'))).body;
    expect(later.change.ordersGained).toBe(56);
    const between = await post(api, '/receipts/preview', packs(dayAfter(dueNowOnly, 1)));
    expect(between.status).toBe(422);
    expect(between.body.message).toMatch(/development data/);
    const partial = (await post(api, '/receipts/preview', packs('2028-12-31', 100))).body;
    expect(partial.change.ordersGained).toBe(sc.a91_partial_100.change.ordersGained);
  });

  it('previews the late shipment with its gains, its losses and the ingredient they become short of', async () => {
    const api = createMockApi();
    const { body } = await post(api, '/receipts/preview', late);
    const want = sc.d988_three_lines.change;
    expect(body.change).toMatchObject({
      ordersGained: want.ordersGained,
      basketsGained: want.basketsGained,
      ordersLost: want.ordersLost,
      basketsLost: want.basketsLost,
      netOrders: want.netOrders,
    });
    expect(body.change.lost.orders.map((o: { position: number }) => o.position)).toEqual(
      want.lost.map((o) => o.position),
    );
    expect(body.change.lost.orders[0].shortOf).toEqual([{ partId: 'PART004', partName: expect.any(String) }]);
    expect(body.change.lostByPart).toEqual([
      {
        partId: 'PART004',
        partName: expect.any(String),
        orders: want.lost.length,
        baskets: want.basketsLost,
      },
    ]);
    expect(body.change.lostByDueGroup.total).toBe(want.lost.length);
    expect(body.change.lostByDueGroup.later + body.change.lostByDueGroup.next_7_days).toBe(want.lost.length);
    expect(body.lines.map((l: { partId: string }) => l.partId)).toEqual(['PART001', 'PART002', 'PART015']);
  });

  it('refuses what the routes refuse, before anything is recorded', async () => {
    const api = createMockApi();
    expect((await post(api, '/receipts/preview', { ...packs('2028-12-31'), extra: 1 })).status).toBe(400);
    const over = await post(api, '/receipts/preview', packs('2028-12-31', 118));
    expect(over.status).toBe(422);
    expect(over.body.details.errors[0]).toMatchObject({ code: 'bad_receipt_quantity', id: `${A91}/PART001` });
    const other = await post(api, '/receipts/preview', {
      shipmentId: A91,
      lines: [{ partId: 'PART002', quantity: 1, expiryDate: '2028-12-31' }],
    });
    expect(other.body.details.errors[0].code).toBe('unknown_reference');
    expect((await post(api, '/receipts', packs('2028-12-31'))).status).toBe(400);
    const stale = await post(api, '/receipts', { ...packs('2028-12-31'), basedOnPlanId: 'pl-1-9' }, key());
    expect(stale.status).toBe(409);
    expect(stale.body).toMatchObject({ code: 'plan_changed', details: { currentPlanId: 'pl-1-1' } });
    const shared = createMockApi({ workspace: 'shared' });
    expect((await post(shared, '/receipts/preview', packs('2028-12-31'))).status).toBe(403);
    expect((await get(api, '/board')).body.context.revision).toBe(0);
  });

  it('records the 117 packs after the release: the plan the preview showed, the shortage asked again, nothing released', async () => {
    const api = createMockApi({ startState: 'decided', startReleased: true });
    const before = (await get(api, '/board')).body;
    expect(before.summary.byState.released.orders).toBe(94);
    const k = key();
    const { status, body } = await record(api, packs('2028-12-31'), k);
    expect(status).toBe(201);
    const want = sc.after_release_a91;
    expect(body.receipt).toMatchObject({
      receiptId: 'rc-1-1',
      kind: 'dock',
      receivedDate: '2026-12-11',
      label: null,
    });
    expect(body.receipt.lines).toEqual([
      {
        lotId: 'rc-1-1.PART001',
        partId: 'PART001',
        partName: 'Candy Canes (12 ct)',
        quantity: 117,
        expiryDate: '2028-12-31',
      },
    ]);
    expect(body.previousPlanId).toBe(before.context.planId);
    expect(body.planId).toBe(body.context.planId);
    expect(body.change.ordersGained).toBe(want.change.ordersGained);
    const board = (await get(api, '/board')).body;
    expect(board.summary.byState.ready).toEqual(want.after.ready);
    expect(board.summary.byState.short).toEqual(want.after.short);
    expect(board.summary.byState.no_lasting_stock).toEqual(want.after.noLastingStock);
    expect(board.summary.byState.released).toEqual(want.after.released);
    expect(board.summary.dueNow.ready.orders).toBe(3);
    expect(board.summary.dueNow.short.orders).toBe(0);
    const shortage = (await get(api, '/shortages/se-1-PART001-1')).body;
    expect(shortage.shortage).toMatchObject({ state: 'decision_required', lastTrigger: 'receipt' });
    expect(shortage.shortage.previousAction.optionId).toBe('ask_dock');
    expect(shortage.shortage.figures.blockedOrders).toEqual({
      overdue: 0,
      today: 0,
      next_7_days: 0,
      later: 193,
      total: 193,
    });
    expect(shortage.shortage.figures.unitsShort).toBe(415);
    expect(shortage.shortage.decisionIssue).toMatchObject({
      state: 'raising',
      decisionIssueId: 'di-1-PART001-1-r2',
    });
    expect(shortage.evidence.inbound.some((s: { shipmentId: string }) => s.shipmentId === A91)).toBe(false);
    expect(shortage.evidence.receipts.map((r: { receiptId: string }) => r.receiptId)).toEqual(['rc-1-1']);
    expect((await get(api, `/shipments/${A91}`)).body).toMatchObject({
      canRecord: false,
      whyNot: 'received',
    });
    // The same key and body answer the same receipt again; the shipment is received once.
    const again = await post(
      api,
      '/receipts',
      { ...packs('2028-12-31'), basedOnPlanId: before.context.planId },
      k,
    );
    expect(again.status).toBe(201);
    expect(again.headers.get('Idempotency-Replayed')).toBe('true');
    expect(again.body.receipt.receiptId).toBe('rc-1-1');
    const twice = await record(api, packs('2028-12-31'));
    expect(twice.status).toBe(409);
    expect(twice.body.details).toMatchObject({ state: 'received', receiptId: 'rc-1-1' });
    // The three orders it makes ready due now are released next, with the 8 packs they take of the receipt's lot.
    const preview = (await post(api, '/releases/preview', { selection: 'due_now' })).body;
    expect(preview.orders.map((o: { position: number }) => o.position)).toEqual([92, 93, 95]);
    expect(preview.totals).toMatchObject({ orders: 3, baskets: 4, units: 8, lots: 1 });
    expect(preview.orders[0].picks[0]).toMatchObject({ lotId: 'rc-1-1.PART001', lotKind: 'receipt' });
    await post(api, '/releases', { previewToken: preview.previewToken }, key());
    const last = (await get(api, '/board')).body.summary;
    expect(last.byState.released).toEqual({ orders: 97, baskets: 120 });
    expect(last.byState.ready).toEqual({ orders: 132, baskets: 232 });
    expect(last.dueNow.short.orders).toBe(0);
  });

  it('resolves the shortage a date too short leaves no order short of, after the release', async () => {
    const api = createMockApi({ startState: 'decided', startReleased: true });
    const preview = (await post(api, '/receipts/preview', packs('2026-12-31'))).body;
    expect(preview.change.otherChanges.shortToNoLastingStock).toBe(139);
    expect(preview.change.shortages.closed).toEqual([{ partId: 'PART001', partName: 'Candy Canes (12 ct)' }]);
    const { status } = await record(api, packs('2026-12-31'));
    expect(status).toBe(201);
    const board = (await get(api, '/board')).body.summary;
    expect(board.byState.no_lasting_stock.orders).toBe(
      sc.after_release_a91_too_short.after.noLastingStock.orders,
    );
    expect(board.byState.short.orders).toBe(0);
    const s = (await get(api, '/shortages/se-1-PART001-1')).body.shortage;
    expect(s.state).toBe('resolved');
    expect(s.resolvedPlanId).toBe('pl-1-3');
  });

  it('gives the late shipment after the 117 packs its effect on the new plan, and previews only what the reference holds', async () => {
    const api = createMockApi();
    await record(api, packs('2028-12-31'));
    const table = (await get(api, '/shortages/se-1-PART001-1')).body.evidence.inbound.find(
      (s: { shipmentId: string }) => s.shipmentId === D988,
    );
    expect(table.whatItFrees).toMatchObject({
      computed: true,
      ordersGained: sc.second_after_first.change.ordersGained,
      ordersLost: sc.second_after_first.change.ordersLost,
    });
    // The reference gives that case's change without its lines' figures: the development data says so.
    const second = await post(api, '/receipts/preview', late);
    expect(second.status).toBe(422);
    const fresh = createMockApi();
    expect((await record(fresh, late)).status).toBe(422);
  });

  it.each<[MockOptions['receipt'], number, string]>([
    ['plan-changed', 409, 'plan_changed'],
    ['received', 409, 'invalid_state'],
    ['quota', 429, 'quota_exceeded'],
    ['reset', 409, 'generation_ended'],
    ['plan-failed', 422, 'data_error'],
  ])('answers a record that meets %s once, then records', async (receipt, status, code) => {
    const api = createMockApi({ receipt });
    const generation = (await get(api, '/board')).body.context.generation;
    const preview = await post(api, '/receipts/preview', packs('2028-12-31'));
    const r = await api.handle(
      new Request('http://localhost/contrast/api/v1/receipts', {
        method: 'POST',
        headers: {
          'X-Contrast-Request': '1',
          'X-Contrast-Generation': String(generation),
          'Idempotency-Key': key(),
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ ...packs('2028-12-31'), basedOnPlanId: preview.body.basis.planId }),
      }),
    );
    expect(r.status).toBe(status);
    expect((await r.json()).code).toBe(code);
    if (receipt !== 'received') expect((await record(api, packs('2028-12-31'))).status).toBe(201);
  });

  it('answers busy twice, then records; and loses the answer of a recorded receipt once', async () => {
    const busy = createMockApi({ receipt: 'busy' });
    expect((await record(busy, packs('2028-12-31'))).status).toBe(503);
    expect((await record(busy, packs('2028-12-31'))).status).toBe(503);
    expect((await record(busy, packs('2028-12-31'))).status).toBe(201);
    const lost = createMockApi({ receipt: 'lost' });
    const k = key();
    await expect(record(lost, packs('2028-12-31'), k)).rejects.toThrow();
    const again = await post(lost, '/receipts', { ...packs('2028-12-31'), basedOnPlanId: 'pl-1-1' }, k);
    expect(again.status).toBe(201);
    expect(again.headers.get('Idempotency-Replayed')).toBe('true');
    expect((await get(lost, '/board')).body.summary.byState.ready.orders).toBe(229);
  });

  it("counts a received shipment out of the supplier list's shipments still on the way", async () => {
    type Row = { supplierId: string | null; inTransit: number; overdueShipments: number };
    const counts = async (api: Api) => {
      const { body } = await get(api, '/board');
      const list = body.figures.find((f: { id: string }) => f.id === 'supplier_on_time').bySupplier;
      return Object.fromEntries(
        [...list.rows, list.all].map((r: Row) => [r.supplierId ?? 'all', [r.inTransit, r.overdueShipments]]),
      );
    };
    // The Friday, as an instance sends it: Cocoa Ridge Chocolatiers, ranked last, has the most overdue.
    const friday = {
      'SUP-0001': [13, 3],
      'SUP-0002': [21, 3],
      'SUP-0003': [20, 8],
      'SUP-0004': [23, 4],
      'SUP-0005': [18, 3],
      'SUP-0006': [15, 1],
      all: [110, 22],
    };
    // The development data records only the receipts the reference works out; the late shipment's is not one of them
    // (above), so the instance's own test records that one.
    const early = createMockApi();
    expect(await counts(early)).toEqual(friday);
    // The 117 packs from Prairie Crunch Snacks are not overdue: one fewer on the way, the same overdue.
    expect((await record(early, packs('2028-12-31'))).status).toBe(201);
    expect(await counts(early)).toEqual({ ...friday, 'SUP-0005': [17, 3], all: [109, 22] });
  });
});
