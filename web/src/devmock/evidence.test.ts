import { describe, expect, it } from 'vitest';
import type { BoardResponse, OrderEvidence, PartEvidence, ShortageDetail } from '@/api/types';
import type { RefInbound } from './reference';
import * as E from '@/panels/evidence/words';
import { createMockApi, EFFECT_LIMIT } from './api';

type Api = ReturnType<typeof createMockApi>;

const get = async <T>(api: Api, path: string) => {
  const r = await api.handle(new Request(`http://localhost/contrast/api/v1${path}`));
  return { status: r.status, body: (await r.json()) as T };
};

async function releaseFirstThree(api: Api) {
  const headers = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
  const preview = await api.handle(
    new Request('http://localhost/contrast/api/v1/releases/preview', {
      method: 'POST',
      headers,
      body: JSON.stringify({ orderIds: api.reference.firstThree.orderIds }),
    }),
  );
  const { previewToken } = await preview.json();
  await api.handle(
    new Request('http://localhost/contrast/api/v1/releases', {
      method: 'POST',
      headers: { ...headers, 'Idempotency-Key': '0b6f2a8e-3c1d-4e5f-9a7b-8c6d5e4f3a21' },
      body: JSON.stringify({ previewToken }),
    }),
  );
}

async function releaseDueNow(api: Api) {
  const headers = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
  const preview = await api.handle(
    new Request('http://localhost/contrast/api/v1/releases/preview', {
      method: 'POST',
      headers,
      body: JSON.stringify({ selection: 'due_now' }),
    }),
  );
  const { previewToken } = await preview.json();
  const made = await api.handle(
    new Request('http://localhost/contrast/api/v1/releases', {
      method: 'POST',
      headers: { ...headers, 'Idempotency-Key': '7d1e3c5a-2b4f-4a6e-8c9d-0e1f2a3b4c5d' },
      body: JSON.stringify({ previewToken }),
    }),
  );
  expect(made.status).toBe(201);
}

/** The panel's first line for the order's first blocker, as the page builds it from the answer. */
function lakeviewLine(e: OrderEvidence): string {
  const blocker = e.parts.find((p) => p.blocker)!.blocker!;
  const part = e.parts.find((p) => p.partId === blocker.partId)!;
  return E.firstLine(
    blocker,
    {
      position: e.order.position,
      openOrders: 504,
      runOutAt: null,
      usable: E.usableAtStart(part),
      taken: E.takenAtStart(part),
      reserved: E.reservedUsable(part),
    },
    'Fri 1 Jan 2027',
  );
}

const notReady = (api: Api) =>
  api.rows().filter((r) => r.state === 'short' || r.state === 'no_lasting_stock');

describe("the development mock's evidence after a release", () => {
  it("gives the short due-now orders no free stock once today's release holds every usable cane", async () => {
    const api = createMockApi();
    const id = api.reference.demonstrationOrderId;
    const before = (await get<OrderEvidence>(api, `/orders/${id}/evidence`)).body;
    expect(before.parts.find((p) => p.blocker)?.blocker?.cause).toBe('taken_by_earlier_orders');
    await releaseDueNow(api);
    const after = (await get<OrderEvidence>(api, `/orders/${id}/evidence`)).body;
    const blocker = after.parts.find((p) => p.blocker)!.blocker!;
    expect(blocker.cause).toBe('no_free_stock');
    expect(lakeviewLine(after)).toBe(
      'It needs 4 packs of candy canes; 0 available at its turn; no free stock: the 70 usable packs are reserved for released orders.',
    );
    // The board's row says the same as the panel.
    const row = (await get<BoardResponse>(api, `/board?tab=due_now&state=short`)).body.items.find(
      (r) => r.orderId === id,
    );
    expect(row?.primaryBlocker?.cause).toBe('no_free_stock');
    // Every candy-cane blocker reads the same, as the reference has it after this release.
    const short = (await get<BoardResponse>(api, '/board?tab=later&state=short&blockedBy=PART001')).body;
    expect(short.items.length).toBeGreaterThan(0);
    for (const r of short.items.slice(0, 5)) {
      const e = (await get<OrderEvidence>(api, `/orders/${r.orderId}/evidence`)).body;
      expect(e.parts.find((p) => p.partId === 'PART001')?.blocker?.cause).toBe('no_free_stock');
    }
  });

  it('keeps the cause taken by earlier orders after a release that leaves usable canes free', async () => {
    const api = createMockApi();
    await releaseFirstThree(api);
    const id = api.reference.demonstrationOrderId;
    const e = (await get<OrderEvidence>(api, `/orders/${id}/evidence`)).body;
    expect(e.parts.find((p) => p.blocker)?.blocker?.cause).toBe('taken_by_earlier_orders');
  });
});

describe("the development mock's board reads", () => {
  it('reads 100 rows by default and gives every row the boundary the reference gives its order', async () => {
    const api = createMockApi();
    const { body } = await get<BoardResponse>(api, '/board?tab=later');
    expect(body.page.limit).toBe(100);
    expect(body.items).toHaveLength(100);
    const byId = new Map(api.reference.orders.map((o) => [o.id, o]));
    for (const r of api.rows()) expect(r.expiryBoundary).toBe(byId.get(r.orderId)!.expiryBoundary);
  });

  it('answers the page around an order, starting two rows before it, and refuses around with a cursor', async () => {
    const api = createMockApi();
    const id = api.reference.demonstrationOrderId;
    const { body } = await get<BoardResponse>(api, `/board?tab=due_now&around=${id}&limit=5`);
    expect(body.items).toHaveLength(5);
    expect(body.items[2].orderId).toBe(id);
    const order = api.reference.orders.find((o) => o.id === id)!;
    expect(body.items.map((r) => r.position)).toEqual([-2, -1, 0, 1, 2].map((d) => order.position + d));
    const both = await get<{ code: string }>(api, `/board?around=${id}&cursor=5`);
    expect(both.status).toBe(400);
    expect(both.body.code).toBe('bad_request');
    const elsewhere = await get<{ code: string }>(api, `/board?tab=later&around=${id}`);
    expect(elsewhere.status).toBe(400);
  });

  it('filters by state and by a blocking part', async () => {
    const api = createMockApi();
    const part = api.reference.shortParts[0];
    const { body } = await get<BoardResponse>(api, `/board?tab=due_now&state=short&blockedBy=${part.part}`);
    expect(body.items.length).toBeGreaterThan(0);
    for (const r of body.items) expect(r.state).toBe('short');
    expect(body.page.total).toBe(part.ordersByDueGroup.overdue + part.ordersByDueGroup.today);
  });

  it('carries the stored run-out of the short part from the reference, and gives null after a release', async () => {
    const api = createMockApi();
    const cane = api.reference.caneRunOut;
    const { body } = await get<BoardResponse>(api, '/board');
    expect(body.runOut).toEqual([
      {
        partId: cane.partId,
        partName: api.reference.parts.find((p) => p.part === cane.partId)!.name,
        position: cane.runOutPosition,
        usableUnits: cane.usableUnits,
      },
    ]);
    await releaseFirstThree(api);
    const after = await get<BoardResponse>(api, '/board');
    expect(after.body.runOut).toBeNull();
  });
});

describe("the development mock's order evidence", () => {
  it("gives Lakeview Supermarket's order with its lines, parts and lots as the reference lists them", async () => {
    const api = createMockApi();
    const demo = api.reference.demonstration;
    const ref = api.reference.orders.find((o) => o.id === demo.orderId)!;
    const { status, body } = await get<OrderEvidence>(api, `/orders/${demo.orderId}/evidence`);
    expect(status).toBe(200);
    expect(body.order.position).toBe(ref.position);
    expect(body.order.boundary).toBe(ref.expiryBoundary);
    expect(body.order.expiryBoundary).toBe(ref.expiryBoundary);
    expect(body.order.requestedShipDate).toBe(ref.requested);
    expect(body.order.value).toBe(demo.value);
    expect(body.order.factId).toBe(`order:${demo.orderId}`);
    expect(body.lines.map((l) => l.basketId)).toEqual(demo.lines.map((l) => l.product));
    expect(body.parts).toHaveLength(demo.parts.length);
    for (const p of demo.parts) {
      const part = body.parts.find((x) => x.partId === p.part)!;
      expect(part.needed).toBe(p.needed);
      expect(part.availableAtTurn).toBe(p.availableAtTurn);
      expect(part.lots.map((l) => [l.lotId, l.status])).toEqual(p.lots.map((l) => [l.lotId, l.status]));
    }
    const primary = body.parts.find((x) => x.partId === ref.primaryBlocker)!;
    expect(primary.result).toBe('short');
    expect(body.parts.filter((x) => x.result === 'short')).toHaveLength(ref.blockers.length);
    expect(body.picks).toEqual([]);
    expect(body.blockers[0].partId).toBe(ref.primaryBlocker);
    expect(body.shortages.map((s) => s.partId)).toEqual([ref.primaryBlocker]);
    expect(body.allOrNothing).toBe(true);
  });

  it('lists the inbound shipments past committed first, then past ETA only, then by ETA, each with its effect', async () => {
    const api = createMockApi();
    const demo = api.reference.demonstration;
    const { body } = await get<OrderEvidence>(api, `/orders/${demo.orderId}/evidence`);
    expect(new Set(body.inbound.map((s) => s.shipmentId))).toEqual(
      new Set(demo.inboundForBlockers.map((s) => s.shipment)),
    );
    const tier = (s: OrderEvidence['inbound'][number]) => (s.pastCommitted ? 0 : s.pastEta ? 1 : 2);
    for (let i = 1; i < body.inbound.length; i++) {
      const a = body.inbound[i - 1];
      const b = body.inbound[i];
      expect(tier(a) < tier(b) || (tier(a) === tier(b) && a.eta <= b.eta)).toBe(true);
    }
    expect(body.inbound.some((s) => tier(s) === 1)).toBe(true);
    for (const s of body.inbound) {
      const e = api.reference.effects.find((x) => x.shipmentId === s.shipmentId)!;
      expect(s.whatItFrees).toMatchObject({
        computed: true,
        ordersGained: e.ordersGained,
        netBaskets: e.netBaskets,
      });
    }
  });

  it('names the parts of order 908585fa with no stock lasting to its boundary', async () => {
    const api = createMockApi();
    const ref = api.reference.orders.find((o) => o.id.startsWith('908585fa'))!;
    const { body } = await get<OrderEvidence>(api, `/orders/${ref.id}/evidence`);
    expect(body.order.state).toBe('no_lasting_stock');
    expect(body.order.boundary).toBe(ref.expiryBoundary);
    expect(body.blockers[0].partId).toBe(ref.primaryBlocker);
    const lasting = ref.blockers.filter((b) => b.cause === 'shelfLife').map((b) => b.part);
    expect(lasting.length).toBeGreaterThan(0);
    expect(
      body.blockers
        .filter((b) => b.cause === 'shelf_life')
        .map((b) => b.partId)
        .sort(),
    ).toEqual([...lasting].sort());
    expect(body.parts.map((p) => p.partId).sort()).toEqual(ref.blockers.map((b) => b.part).sort());
  });

  it('answers every order the board shows as not ready with its blockers, and a ready order with its picks', async () => {
    const api = createMockApi();
    for (const r of notReady(api)) {
      const o = api.reference.orders.find((x) => x.id === r.orderId)!;
      const answer = api.orderEvidence(r.orderId)!;
      expect(answer.order.state).toBe(r.state);
      expect(answer.blockers).toHaveLength(o.blockers.length);
      expect(answer.picks).toEqual([]);
    }
    const ready = api.reference.orders.find((o) => o.state === 'ready')!;
    const answer = api.orderEvidence(ready.id)!;
    expect(answer.picks.map((p) => [p.lotId, p.quantity])).toEqual(ready.picks.map((p) => [p.lot, p.qty]));
    expect(answer.parts.every((p) => p.result === 'picked')).toBe(true);
    expect(answer.inbound).toEqual([]);
    const missing = await get<{ code: string }>(api, '/orders/00000000-0000-4000-8000-000000000000/evidence');
    expect(missing.status).toBe(404);
  });
});

describe("the development mock's part evidence", () => {
  it('gives a part its stock, every lot, demand and blocked orders from the reference', async () => {
    const api = createMockApi();
    const short = api.reference.shortParts[0];
    const ref = api.reference.parts.find((p) => p.part === short.part)!;
    const { status, body } = await get<PartEvidence>(api, `/parts/${short.part}`);
    expect(status).toBe(200);
    expect(body.part.name).toBe(ref.name);
    expect(body.stock.onHand).toBe(ref.onHand);
    expect(body.stock.eligible).toBe(ref.eligibleUnitsV1);
    expect(body.stock.lots).toBe(api.reference.partLots.get(short.part)!.length);
    expect(body.demand.allOpen).toBe(ref.demandAllOpen);
    expect(body.blockedOrders.shortageCause.total).toBe(short.ordersBlocked);
    expect(body.blockedOrders.shortageCause.today).toBe(short.ordersByDueGroup.today);
    expect(body.episode?.episodeId).toBe(`se-1-${short.part}-1`);
    expect(body.lots.every((l) => l.status !== 'taken_by_earlier_orders')).toBe(true);
  });

  it("adds each listed part's lots up to its stock on hand, and answers 404 for a part with no lot list or a basket id", async () => {
    const api = createMockApi();
    for (const [partId, lots] of api.reference.partLots) {
      const p = api.partEvidence(partId)!;
      const units = lots.reduce((n, l) => n + l.quantity, 0);
      expect(units).toBe(p.stock.onHand);
      expect(p.stock.expired + p.stock.insideWindow + p.stock.eligible).toBe(p.stock.onHand);
    }
    const unlisted = api.reference.parts.find((p) => !api.reference.partLots.has(p.part));
    if (unlisted) expect((await get(api, `/parts/${unlisted.part}`)).status).toBe(404);
    expect((await get(api, '/parts/PROD001')).status).toBe(404);
  });
});

describe("the development mock's effect limit", () => {
  type Inbound = OrderEvidence['inbound'][number];
  const byCodeUnit = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
  /** The engine's order for working out effects, worked out here from the reference's own fields. */
  const engineOrder = (list: RefInbound[]) =>
    [...list].sort((a, b) => {
      const da = a.committed ? a.committed.slice(0, 10) : null;
      const db = b.committed ? b.committed.slice(0, 10) : null;
      const byDate = da === db ? 0 : da === null ? 1 : db === null ? -1 : byCodeUnit(da, db);
      return (
        Number(b.pastCommitted) - Number(a.pastCommitted) || byDate || byCodeUnit(a.shipment, b.shipment)
      );
    });
  const conditionalKeys = [
    'computed',
    'ordersGained',
    'basketsGained',
    'ordersLost',
    'basketsLost',
    'netOrders',
    'netBaskets',
    'gainedDueNow',
    'basis',
    'lostByPart',
  ];

  function bigOrder(api: Api) {
    const order = api.reference.orders.find((o) => o.id.startsWith('63101d9c'))!;
    expect(order, 'the order 63101d9c in the reference').toBeDefined();
    return order.id;
  }

  /** The shipments with a line of the part, in the engine's order, and the ids it computes. */
  function expectedFor(api: Api, partId: string) {
    const list = api.reference.inbound.filter((s) => s.lines.some((l) => l.part === partId));
    const ordered = engineOrder(list);
    return { list, computed: new Set(ordered.slice(0, EFFECT_LIMIT).map((s) => s.shipment)) };
  }

  function expectComputedAsReference(api: Api, s: Inbound, onShortage = false) {
    const e = api.reference.effects.find((x) => x.shipmentId === s.shipmentId)!;
    // The shortage's answer alone lists the orders the effect costs: the reference's lost orders, by queue position.
    const { lostOrders, ...rest } = s.whatItFrees as typeof s.whatItFrees & {
      lostOrders?: { total: number; more: number; orders: { orderId: string; position: number }[] } | null;
    };
    if (onShortage) {
      expect(lostOrders!.total).toBe(e.ordersLost);
      expect(lostOrders!.more).toBe(0);
      expect(new Set(lostOrders!.orders.map((o) => o.orderId))).toEqual(
        new Set(e.lost.map((o) => o.orderId)),
      );
      const positions = lostOrders!.orders.map((o) => o.position);
      expect(positions).toEqual([...positions].sort((a, b) => a - b));
    } else expect(lostOrders).toBeUndefined();
    expect(rest).toEqual({
      computed: true,
      ordersGained: e.ordersGained,
      basketsGained: e.basketsGained,
      ordersLost: e.ordersLost,
      basketsLost: e.basketsLost,
      netOrders: e.netOrders,
      netBaskets: e.netBaskets,
      gainedDueNow: e.gainedByDueGroup!.overdue + e.gainedByDueGroup!.today,
      basis: 'verified_receipt_with_expiry',
      lostByPart: lostByPartOf(api, e.lost),
    });
  }

  /** What the reference's lost orders are short of, counted part by part, most orders first, then by part id. */
  function lostByPartOf(api: Api, lost: { remainingBaskets: number; blockingParts: string[] }[]) {
    const parts = [...new Set(lost.flatMap((o) => o.blockingParts))];
    return parts
      .map((partId) => {
        const orders = lost.filter((o) => o.blockingParts.includes(partId));
        return {
          partId,
          partName: api.reference.parts.find((p) => p.part === partId)!.name,
          orders: orders.length,
          baskets: orders.reduce((n, o) => n + o.remainingBaskets, 0),
        };
      })
      .sort((a, b) => b.orders - a.orders || a.partId.localeCompare(b.partId));
  }

  it("computes the first 12 of order 63101d9c's 20 shipments in the engine's order and leaves the other 8 not computed", async () => {
    const api = createMockApi();
    const { body } = await get<OrderEvidence>(api, `/orders/${bigOrder(api)}/evidence`);
    const part3 = body.inbound.filter((s) => s.lines.some((l) => l.partId === 'PART003'));
    expect(part3).toHaveLength(20);
    expect(new Set(part3.map((s) => s.shipmentId)).size).toBe(20);
    const { list, computed } = expectedFor(api, 'PART003');
    expect(list).toHaveLength(20);
    const got = new Set(body.inbound.filter((s) => s.whatItFrees.computed).map((s) => s.shipmentId));
    expect(got).toEqual(computed);
    for (const s of list.filter((x) => x.pastCommitted)) expect(got.has(s.shipment)).toBe(true);
    for (const s of body.inbound) {
      if (computed.has(s.shipmentId)) {
        expectComputedAsReference(api, s);
      } else {
        expect(s.whatItFrees).toEqual({
          computed: false,
          ordersGained: null,
          basketsGained: null,
          ordersLost: null,
          basketsLost: null,
          netOrders: null,
          netBaskets: null,
          gainedDueNow: null,
          basis: 'verified_receipt_with_expiry',
          lostByPart: null,
        });
      }
      expect(Object.keys(s.whatItFrees).sort()).toEqual([...conditionalKeys].sort());
    }
    const tier = (s: Inbound) => (s.pastCommitted ? 0 : s.pastEta ? 1 : 2);
    for (let i = 1; i < body.inbound.length; i++) {
      const a = body.inbound[i - 1];
      const b = body.inbound[i];
      expect(tier(a) < tier(b) || (tier(a) === tier(b) && a.eta <= b.eta)).toBe(true);
    }
  });

  it("keeps all ten effects of Lakeview Supermarket's order computed", async () => {
    const api = createMockApi();
    const demo = api.reference.demonstration;
    const { body } = await get<OrderEvidence>(api, `/orders/${demo.orderId}/evidence`);
    expect(body.inbound.length).toBeLessThanOrEqual(EFFECT_LIMIT);
    expect(body.inbound.length).toBe(demo.inboundForBlockers.length);
    for (const s of body.inbound) expectComputedAsReference(api, s);
  });

  it('names what the overdue canes leave the other orders short of: gingerbread cookies, from the lost orders', async () => {
    const api = createMockApi();
    const part = api.reference.shortParts.find((p) => p.name.startsWith('Candy Canes'))!.part;
    const list = await get<{ items: { episodeId: string; partId: string }[] }>(api, '/shortages');
    const episode = list.body.items.find((s) => s.partId === part)!;
    const { body } = await get<ShortageDetail>(api, `/shortages/${encodeURIComponent(episode.episodeId)}`);
    const overdue = body.evidence.inbound.find((s) => s.pastCommitted)!;
    const e = api.reference.effects.find((x) => x.shipmentId === overdue.shipmentId)!;
    const lost = (overdue.whatItFrees as { lostByPart?: unknown }).lostByPart as {
      partName: string;
      orders: number;
    }[];
    expect(lost.map((p) => p.partName)).toEqual(['Gingerbread Cookies (10 ct)']);
    expect(lost[0].orders).toBe(e.ordersLost);
  });

  it('keeps all ten effects of the candy-cane shortage computed', async () => {
    const api = createMockApi();
    const part = api.reference.shortParts.find((p) => p.name.startsWith('Candy Canes'))!.part;
    const list = await get<{ items: { episodeId: string; partId: string }[] }>(api, '/shortages');
    const episode = list.body.items.find((s) => s.partId === part)!;
    const { body } = await get<ShortageDetail>(api, `/shortages/${encodeURIComponent(episode.episodeId)}`);
    expect(body.evidence.inbound.length).toBe(expectedFor(api, part).list.length);
    expect(body.evidence.inbound.length).toBeLessThanOrEqual(EFFECT_LIMIT);
    for (const s of body.evidence.inbound) expectComputedAsReference(api, s, true);
  });

  it("computes the same 12 of PART003's 20 shipments on the part's evidence", async () => {
    const api = createMockApi();
    const order = await get<OrderEvidence>(api, `/orders/${bigOrder(api)}/evidence`);
    const part = await get<PartEvidence>(api, '/parts/PART003');
    expect(part.status).toBe(200);
    const computedOf = (list: Inbound[]) =>
      new Set(list.filter((s) => s.whatItFrees.computed).map((s) => s.shipmentId));
    expect(part.body.inbound).toHaveLength(20);
    expect(computedOf(part.body.inbound)).toEqual(computedOf(order.body.inbound));
    expect(computedOf(part.body.inbound)).toEqual(expectedFor(api, 'PART003').computed);
  });
});
