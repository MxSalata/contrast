// The reference outputs the mock reads by key. They are read as text and parsed, so the type checker does not have to
// infer types for two large files; the shapes below are only the fields the mock reads.
import boardText from '../../../tests/reference/board.json?raw';
import extrasText from '../../../tests/reference/extras.json?raw';

export interface RefBlocker {
  part: string;
  needed: number;
  availableAtTurn: number;
  shortfall: number;
  cause: 'takenByEarlierOrders' | 'shelfLife';
}

export interface RefOrder {
  id: string;
  customerId: string;
  customerName: string;
  placed: string;
  committed: string;
  remainingBaskets: number;
  state: 'ready' | 'blocked';
  position: number;
  status: 'Open' | 'PartialShip';
  requested: string;
  proposedShipDate: string;
  expiryBoundary: string;
  blockers: RefBlocker[];
  primaryBlocker: string | null;
  picks: { part: string; lot: string; qty: number; expiry: string; hypothetical: boolean }[];
}

export interface RefInbound {
  shipment: string;
  supplierId: string;
  supplier: string;
  status: 'Shipped';
  shipDate: string;
  eta: string;
  requested: string;
  committed: string;
  lines: { part: string; qty: number; purchaseOrder: string }[];
  pastCommitted: boolean;
  pastEta: boolean;
}

export interface RefSupplier {
  supplierId: string;
  supplier: string;
  delivered: number;
  onTimeVsRequested: number;
  onTimeVsCommitted: number;
}

export interface RefEffect {
  shipmentId: string;
  ordersGained: number;
  basketsGained: number;
  ordersLost: number;
  basketsLost: number;
  netOrders: number;
  netBaskets: number;
  /** The orders gained by due group, where the reference gives them. */
  gainedByDueGroup?: { overdue: number; today: number; next7Days: number; later: number };
  /** The orders the shipment leaves short, each with the parts that then block it. */
  lost: { orderId: string; remainingBaskets: number; blockingParts: string[] }[];
}

export interface RefShortPart {
  part: string;
  name: string;
  ordersBlocked: number;
  ordersByDueGroup: { overdue: number; today: number; next7Days: number; later: number };
  unitsShort: number;
  orderIds: string[];
}

/** One lot as the reference lists it for an order's part, at that order's turn. */
export interface RefTurnLot {
  lotId: string;
  expiry: string | null;
  quantity: number;
  freeAtStart: number;
  freeAtTurn: number;
  status: string;
}

/** One lot in the reference's lot examples, already in the API's lot form. */
export interface RefLotView {
  lotId: string;
  partId: string;
  expiry: string | null;
  quantity: number;
  freeQuantity: number;
  lotKind: 'supplied' | 'receipt';
  simulated: boolean;
  status: string;
  pickedQuantity: number | null;
}

/** The demonstration order, Lakeview Supermarket's, with its lines and every part at its turn. */
export interface RefDemonstration {
  orderId: string;
  status: 'Open' | 'PartialShip';
  value: string;
  lines: {
    lineNumber: number;
    product: string;
    productName: string;
    ordered: number;
    shipped: number;
    remaining: number;
  }[];
  parts: {
    part: string;
    needed: number;
    availableAtTurn: number;
    eligibleFreeAtStart: number;
    takenByEarlierOrders: number;
    lots: RefTurnLot[];
  }[];
  inboundForBlockers: { shipment: string }[];
}

/** A part's figures in the reference: stock on hand, eligible against the planning date alone, and demand. */
export interface RefPart {
  part: string;
  name: string;
  onHand: number;
  eligibleUnitsV1: number;
  demandAllOpen: number;
  demandCommittedOnOrBeforeP: number;
}

/** Where the usable units of a short part run out in the queue. */
export interface RefRunOut {
  partId: string;
  usableUnits: number;
  unitsTaken: number;
  ordersTaking: number;
  runOutPosition: number;
  runOutOrderId: string;
  firstShortPosition: number;
  firstShortOrderId: string;
}

/** The strip's figures the reference computes for the Friday snapshot (it computes no humidity figure). */
export interface RefStrip {
  supplier_on_time: { formulaId: string; numerator: number; denominator: number; secondNumerator: number };
  stock_inside_window: { formulaId: string; value: number; lots: number; to: string };
  orders_past_committed: { formulaId: string; value: number };
}

export type RefStateCounts = Record<
  'ready' | 'short' | 'no_lasting_stock' | 'released',
  { orders: number; baskets: number }
>;

export interface Reference {
  planningDate: string;
  boundaryDate: string;
  shelfLifeDays: number;
  parts: RefPart[];
  orders: RefOrder[];
  inbound: RefInbound[];
  suppliers: RefSupplier[];
  supplierDates: string[];
  effects: RefEffect[];
  shortParts: RefShortPart[];
  fridayStates: Record<'all' | 'overdue' | 'today' | 'next7Days' | 'later', RefStateCounts>;
  firstThree: { orderIds: string[]; counts: RefStateCounts; lots: number; units: number };
  demonstrationOrderId: string;
  demonstration: RefDemonstration;
  /** Every lot of a part on the Friday snapshot, against the planning date alone, where the reference lists them. */
  partLots: Map<string, RefLotView[]>;
  caneRunOut: RefRunOut;
  strip: RefStrip;
  /** The lot function's worked answers on the Friday snapshot, with no release: the request each answers, and the answer. */
  lotExamples: RefLotExample[];
}

/** One worked answer of the lot function, as the reference gives it (expiries as date and time with a "T"). */
export interface RefLotExample {
  partId: string;
  quantity: number;
  requestedShipDate: string | null;
  shipDateForPlanning: string;
  boundary: string;
  result: 'covered' | 'not_enough' | 'none_free';
  shortfall: number;
  freeEligibleUnits: number;
  lot: RefLotView | null;
  picks: {
    partId: string;
    lotId: string;
    quantity: number;
    expiry: string;
    lotKind: 'supplied' | 'receipt';
  }[];
  candidates: RefLotView[];
  skipped: RefLotView[];
}

/** The Friday examples with no reservation, their expiries written as the API writes them. */
function lotExamples(list: { label: string; example: RefLotExample }[]): RefLotExample[] {
  const view = (l: RefLotView): RefLotView => ({ ...l, expiry: at(l.expiry) });
  return list
    .filter((x) => x.label === 'friday')
    .map(({ example: e }) => ({
      partId: e.partId,
      quantity: e.quantity,
      requestedShipDate: e.requestedShipDate,
      shipDateForPlanning: e.shipDateForPlanning,
      boundary: e.boundary,
      result: e.result,
      shortfall: e.shortfall,
      freeEligibleUnits: e.freeEligibleUnits,
      lot: e.lot ? view(e.lot) : null,
      picks: e.picks.map((k) => ({ ...k, expiry: at(k.expiry) as string })),
      candidates: e.candidates.map(view),
      skipped: e.skipped.map(view),
    }));
}

let cached: Reference | null = null;

const at = (t: string | null) => (t === null ? null : t.replace(' ', 'T'));

/**
 * The full lot list of each part the reference lists one for, against the planning date alone. Lakeview Supermarket's
 * order ships on the planning date, so the lots of its parts at its turn are those lots, with the free quantity they
 * had before the plan began; the Friday lot examples that ask on the planning date with no ship date of their own give
 * the rest. A status that comes from the queue (taken by earlier orders) or from the example's own request (picked)
 * is the lot being a candidate.
 */
function partLots(extras: {
  demonstrationOrder: RefDemonstration;
  lotExamples: {
    label: string;
    example: {
      partId: string;
      requestedShipDate: string | null;
      candidates: RefLotView[];
      skipped: RefLotView[];
    };
  }[];
}): Map<string, RefLotView[]> {
  const asCandidate = (status: string) =>
    status === 'taken_by_earlier_orders' || status === 'picked' ? 'candidate' : status;
  const byPart = new Map<string, RefLotView[]>();
  for (const p of extras.demonstrationOrder.parts)
    byPart.set(
      p.part,
      p.lots.map((l) => ({
        lotId: l.lotId,
        partId: p.part,
        expiry: at(l.expiry),
        quantity: l.quantity,
        freeQuantity: l.freeAtStart,
        lotKind: 'supplied',
        simulated: false,
        status: asCandidate(l.status),
        pickedQuantity: null,
      })),
    );
  for (const { label, example } of extras.lotExamples) {
    if (label !== 'friday' || example.requestedShipDate !== null || byPart.has(example.partId)) continue;
    byPart.set(
      example.partId,
      [...example.candidates, ...example.skipped].map((l) => ({
        ...l,
        expiry: at(l.expiry),
        status: asCandidate(l.status),
        pickedQuantity: null,
      })),
    );
  }
  for (const list of byPart.values())
    list.sort((a, b) => (a.expiry ?? '9').localeCompare(b.expiry ?? '9') || a.lotId.localeCompare(b.lotId));
  return byPart;
}

/** The reference's Friday snapshot, read once. */
export function reference(): Reference {
  if (cached) return cached;
  const board = JSON.parse(boardText);
  const extras = JSON.parse(extrasText);
  const first = extras.releaseOfFirstThree;
  cached = {
    planningDate: board.planningDate,
    boundaryDate: board.summary.stock.boundaryDate,
    shelfLifeDays: extras.meta.shelfLifeDays,
    parts: board.parts,
    orders: board.orders,
    inbound: board.inbound,
    suppliers: board.suppliers,
    supplierDates: board.suppliersDateRange,
    effects: extras.effects,
    shortParts: extras.shortageFriday,
    fridayStates: extras.fridayStatesByDueGroup,
    firstThree: {
      orderIds: first.orders.map((o: { orderId: string }) => o.orderId),
      counts: first.counts,
      lots: first.reservations.length,
      units: first.reservations.reduce((n: number, r: { quantity: number }) => n + r.quantity, 0),
    },
    demonstrationOrderId: extras.demonstrationOrder.orderId,
    demonstration: extras.demonstrationOrder,
    partLots: partLots(extras),
    caneRunOut: extras.caneRunOut,
    strip: extras.fridayStrip,
    lotExamples: lotExamples(extras.lotExamples),
  };
  return cached;
}
