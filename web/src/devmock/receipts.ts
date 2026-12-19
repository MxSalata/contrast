// The receipts' reference figures, read as the development data's answers for a dock receipt: what previewing and
// recording a receipt changes, worked out by the reference allocation for each case it holds. Read as text and parsed,
// as the other reference files are; the shapes below are only the fields the development data reads.
import receiptsText from '../../../tests/reference/receipts.json?raw';

export interface RefCounts {
  orders: number;
  baskets: number;
}

/** One order a receipt makes ready, or leaves short (with the parts that then block it). */
export interface RefChangeOrder {
  orderId: string;
  position: number;
  dueGroup: 'overdue' | 'today' | 'next_7_days' | 'later';
  remainingBaskets: number;
  blockingParts?: string[];
}

/** One order that moves between the two states that are not ready, short and stock expires too soon. */
export interface RefOtherChange {
  orderId: string;
  position: number;
  from: 'short' | 'no_lasting_stock';
  to: 'short' | 'no_lasting_stock';
}

export interface RefShortAfter {
  partId: string;
  ordersBlocked: number;
  dueNowBlocked: number;
}

export interface RefReceiptLine {
  partId: string;
  expiryDate: string;
  waitingOrders: number;
  waitingDueNow: number;
  suitedOrders: number;
  suitedDueNow: number;
  gainedUsingLot: number;
  earliestBoundary: string | null;
  everyOrderFrom: string | null;
  expiredOnArrival: boolean;
}

export interface RefReceiptScenario {
  /** The shipment's short id, a key of `shipments`. */
  shipment: string;
  /** Whether the due-now release of the 94 ready orders was approved before the receipt. */
  released: boolean;
  /** The receipts recorded before this one, each with its shipment's short id. */
  recorded: { shipment: string; receiptId: string }[];
  preview: { receiptId: string; lines: { partId: string; quantity: number; expiryDate: string }[] };
  lines: RefReceiptLine[];
  unitsPicked: Record<string, number>;
  shortBefore: RefShortAfter[];
  shortAfter: RefShortAfter[];
  after: {
    ready: RefCounts;
    short: RefCounts;
    noLastingStock: RefCounts;
    released: RefCounts;
    dueNow: { orders: number; ready: number; released: number };
  };
  change: {
    ordersGained: number;
    basketsGained: number;
    ordersLost: number;
    basketsLost: number;
    netOrders: number;
    netBaskets: number;
    gainedDueNow: number;
    gainedByDueGroup: Record<'overdue' | 'today' | 'next_7_days' | 'later', number>;
    gained: RefChangeOrder[];
    lost: RefChangeOrder[];
    lostByPart: Record<string, number>;
    other: RefOtherChange[];
    otherStateChanges: number;
  };
}

/** One date of a scan: the 117 packs previewed with that expiry date, on Friday or after the due-now release. */
export interface RefScanEntry {
  expiryDate: string;
  ordersGained: number;
  gainedDueNow: number;
  ordersLost: number;
  otherStateChanges: number;
  suitedOrders: number;
  unitsPicked: number;
  shortAfter?: Record<string, number>;
}

export interface ReceiptReference {
  shipments: Record<string, { id: string; lines: Record<string, number> }>;
  scenarios: Record<string, RefReceiptScenario>;
  scans: { friday: RefScanEntry[]; afterRelease: RefScanEntry[] };
  boundaries: { dueNow: string; earliest: string; latest: string };
}

let cached: ReceiptReference | null = null;

/** The receipts' reference, read once. */
export function receiptReference(): ReceiptReference {
  if (!cached) cached = JSON.parse(receiptsText) as ReceiptReference;
  return cached;
}

/** The state of the workspace a receipt is previewed in: whether the due-now release was approved, and what was received. */
export interface ReceiptBase {
  released: boolean;
  /** The full ids of the shipments received before, in the order they were recorded. */
  recorded: string[];
}

/** The case of the reference that answers these lines, and the expiry date of each entered line. */
export interface ReceiptCase {
  key: string;
  scenario: RefReceiptScenario;
  /** The entered expiry date of each part, which a date mapped through a scan may differ from the case's own. */
  expiry: Record<string, string>;
}

const scanFigures = (e: RefScanEntry) =>
  JSON.stringify([
    e.ordersGained,
    e.gainedDueNow,
    e.ordersLost,
    e.otherStateChanges,
    e.suitedOrders,
    e.unitsPicked,
    e.shortAfter ?? null,
  ]);

/** The scan's entry for a date: the latest entry on or before it, else the first (no earlier date suits more orders). */
function scanEntry(scan: RefScanEntry[], date: string): RefScanEntry {
  let found = scan[0];
  for (const e of scan) if (e.expiryDate <= date) found = e;
  return found;
}

/**
 * The reference's case for a receipt's lines in a base state: a case with exactly these lines, or, for one line of the
 * 117 packs, the case whose date gives the same figures in the reference's scan of every date (a date between two
 * boundaries gives what the earlier one gives). Null when the reference holds no case for them.
 */
export function receiptCase(
  shipmentId: string,
  lines: { partId: string; quantity: number; expiryDate: string }[],
  base: ReceiptBase,
  planningDate: string,
): ReceiptCase | null {
  const r = receiptReference();
  const idOf = (short: string) => r.shipments[short]?.id;
  const sameBase = (s: RefReceiptScenario) =>
    idOf(s.shipment) === shipmentId &&
    s.released === base.released &&
    JSON.stringify(s.recorded.map((x) => idOf(x.shipment))) === JSON.stringify(base.recorded);
  // A case the reference gives without its lines' figures is not one the development data can preview.
  const entries = Object.entries(r.scenarios).filter(([, s]) => sameBase(s) && Array.isArray(s.lines));
  const key = (l: { partId: string; quantity: number }) => `${l.partId}:${l.quantity}`;
  const all = (ls: { partId: string; quantity: number; expiryDate: string }[]) =>
    ls
      .map((l) => `${key(l)}:${l.expiryDate}`)
      .sort()
      .join(' ');
  const expiry = Object.fromEntries(lines.map((l) => [l.partId, l.expiryDate]));
  for (const [k, s] of entries)
    if (all(s.preview.lines) === all(lines)) return { key: k, scenario: s, expiry };
  // Through the scan: one line, nothing received before, and a date the scan covers in the state it was made in.
  if (lines.length !== 1 || base.recorded.length !== 0) return null;
  const [line] = lines;
  // An expired lot after the release is not a case the reference works out.
  if (base.released && line.expiryDate < planningDate) return null;
  const scan = base.released ? r.scans.afterRelease : r.scans.friday;
  const wanted = scanFigures(scanEntry(scan, line.expiryDate));
  for (const [k, s] of entries) {
    if (s.preview.lines.length !== 1 || key(s.preview.lines[0]) !== key(line)) continue;
    // The scan is of the shipment's full quantity only.
    if (s.preview.lines[0].quantity !== r.shipments[s.shipment].lines[line.partId]) continue;
    const own = scan.find((e) => e.expiryDate === s.preview.lines[0].expiryDate);
    if (own && scanFigures(own) === wanted) return { key: k, scenario: s, expiry };
  }
  return null;
}

/** Whether recording a receipt adds its lots to the product's inventory, as the preview and the record answer say it. */
export interface MockProductWrite {
  writes: boolean;
  why: 'practice' | 'off' | null;
}

/**
 * The receipt answers' `productWrite`: off unless a test asks for the warehouse's own installation with the switch on
 * (`inProduct`), so the development data's words stay those of an installation that writes nothing; a visitor's
 * workspace is practice.
 */
export function productWriteOf(inProduct: boolean | undefined, workspace: string): MockProductWrite {
  if (workspace !== 'base') return { writes: false, why: 'practice' };
  return inProduct ? { writes: true, why: null } : { writes: false, why: 'off' };
}

/** One recorded receipt's lines, as the development data keeps them. */
interface HeldReceipt {
  view: {
    lines: { lotId: string; partId: string; partName: string; quantity: number; expiryDate: string }[];
  };
}

/**
 * GET /product-held/receipts's group: each recorded line's lot as the product holds it once written (`state` written),
 * or as `inProduct` says it stands (adding, removing, failed). Off and practice as `productWriteOf` says.
 */
export function receiptsHeldOf(
  inProduct: boolean | 'adding' | 'removing' | 'failed' | undefined,
  workspace: string,
  receipts: readonly HeldReceipt[],
) {
  const write = productWriteOf(!!inProduct, workspace);
  if (!write.writes) return { mirrored: false, why: write.why, lots: 0, units: 0, items: [] };
  const state = inProduct === true ? 'written' : inProduct;
  const items = receipts.flatMap((r) =>
    r.view.lines.map((l) => ({
      uid: `contrast-${l.lotId.replace('.', '-')}`,
      productId: l.partId,
      partName: l.partName,
      quantity: l.quantity,
      expiryDate: l.expiryDate,
      reserved: 0,
      state,
      message: state === 'failed' ? '503 Service Unavailable' : null,
      again: state === 'failed',
    })),
  );
  const held = items.filter((i) => i.state === 'written' || i.state === 'removing');
  return {
    mirrored: true,
    why: null,
    lots: held.length,
    units: held.reduce((n, i) => n + i.quantity, 0),
    items,
  };
}
