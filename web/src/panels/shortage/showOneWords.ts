// The words of "Show me one": one ready order a shipment would make short, opened from the tile that counts them, with
// what it needs and what is left at its turn now, what it lacks once the shipment is in, and who takes it first. Every
// figure comes from an answer; nothing here holds one.
import { count, dateOf, quantityWithUnit, shortDate, shortPartName, unitsName } from '@/api/format';

/** The button after the count of ready orders made short, on the tile. */
export const SHOW_ME_ONE = 'Show me one';
/** The button's name for a reader of words: "Show me one of the 9 ready orders made short". */
export const showMeOneName = (lost: number) =>
  lost === 1
    ? 'Show me the ready order made short'
    : `Show me one of the ${count(lost)} ready orders made short`;
/** What the panel is, for a reader of words: "One ready order the late 440 would make short". */
export const showOneName = (shipment: string) => `One ready order ${shipment} would make short`;

/** The order, at once from the shortage's answer: "Hilltop General Store, queue 250, due Thu 24 Dec: ready now." */
export const showOneOrder = (store: string, position: number, committedShipDate: string) =>
  `${store}, queue ${count(position)}, due ${shortDate(dateOf(committedShipDate))}: ready now.`;

/** While the order's evidence is read. */
export const SHOW_ONE_COUNTING = 'Counting over all open orders…';
/**
 * Before the shipment, from the order's evidence: "It needs 2 packs of gingerbread cookies; 64 are left at its turn."
 * The units left are those that could still be used when its turn came in the queue.
 */
export const showOneBefore = (needed: number, partName: string, left: number) =>
  `It needs ${quantityWithUnit(needed, partName)}; ${left === 0 ? 'none are' : `${count(left)} ${left === 1 ? 'is' : 'are'}`} left at its turn.`;

/** While the orders the whole shipment makes short are read. */
export const SHOW_ONE_CHECKING = 'Checking the queue…';

/** "the packs" where the ingredient is counted in packs, else "the delivery", as the subject of "make ready". */
const deliveryOf = (receivedPart: string) =>
  unitsName(receivedPart) === 'packs' ? 'the packs' : 'the delivery';
const makes = (receivedPart: string) => (unitsName(receivedPart) === 'packs' ? 'make' : 'makes');

/**
 * After the whole shipment, from its answer at the full quantity: "With all 440 packs received: short of gingerbread
 * cookies. 53 orders the packs make ready come earlier in the queue and take it first, the nearest Riverbend Pharmacy
 * (queue 241)." With one taker it names that one; with none, only what it lacks.
 */
export function showOneAfter(p: {
  full: number;
  /** The ingredient the shipment carries, for its unit. */
  receivedPart: string;
  /** The ingredient the order lacks once the shipment is in. */
  partName: string;
  takenBy: { total: number; orders: { customerName: string; position: number }[] } | null;
}): string {
  const unit = unitsName(p.receivedPart);
  const all = `With all ${count(p.full)}${unit ? ` ${p.full === 1 && unit === 'packs' ? 'pack' : unit}` : ''} received`;
  const head = `${all}: short of ${shortPartName(p.partName, false)}.`;
  const t = p.takenBy;
  if (!t || t.total === 0) return head;
  const who = deliveryOf(p.receivedPart);
  const near = t.orders[0];
  if (t.total === 1)
    return near
      ? `${head} 1 order ${who} ${makes(p.receivedPart)} ready comes earlier in the queue and takes it first: ${near.customerName} (queue ${count(near.position)}).`
      : `${head} 1 order ${who} ${makes(p.receivedPart)} ready comes earlier in the queue and takes it first.`;
  const first = `${head} ${count(t.total)} orders ${who} ${makes(p.receivedPart)} ready come earlier in the queue and take it first`;
  return near ? `${first}, the nearest ${near.customerName} (queue ${count(near.position)}).` : `${first}.`;
}

/**
 * Why ready orders become short, and over which orders that is counted: "These 9 were ready: the packs make orders
 * earlier in the queue ready, and those take the gingerbread cookies first. Counted over all 504 open orders, not only
 * this week's." Without the open orders' count, the same without the figure.
 */
export function showOneWhy(p: {
  lost: number;
  receivedPart: string;
  /** The one ingredient every ready order made short lacks; null where they lack more than one, or it is not known. */
  partName: string | null;
  openOrders: number | null;
}) {
  const these = p.lost === 1 ? 'This one was ready' : `These ${count(p.lost)} were ready`;
  const who = deliveryOf(p.receivedPart);
  const counted =
    p.openOrders === null
      ? "Counted over all open orders, not only this week's."
      : `Counted over all ${count(p.openOrders)} open orders, not only this week's.`;
  return `${these}: ${who} ${makes(p.receivedPart)} orders earlier in the queue ready, and those take ${p.partName === null ? 'what these need' : `the ${shortPartName(p.partName, false)}`} first. ${counted}`;
}

/**
 * The closing line: "More stock frees more orders; the queue's order decides who gets the gingerbread cookies." Where
 * the ready orders made short lack more than one ingredient: "... decides who gets each ingredient."
 */
export const showOneQueue = (partName: string | null) =>
  `More stock frees more orders; the queue's order decides who gets ${partName === null ? 'each ingredient' : `the ${shortPartName(partName, false)}`}.`;

/** Where a read fails. */
export const SHOW_ONE_NOT_READ = 'This could not be read.';
