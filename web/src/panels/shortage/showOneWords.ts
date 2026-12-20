// The words of "Show me one": one ready order a shipment would make short, opened from the cell that counts them, as
// before and after: what it needs and what is left at its turn now, what it lacks once the shipment is in, and who takes
// it first. Every figure comes from an answer; nothing here holds one.
import { count, dateOf, quantityWithUnit, shortDate, shortPartName, unitsName } from '@/api/format';

/** The button under the order named in the table, which opens it as before and after. */
export const WHY_THIS_ORDER = 'Why this order?';
/**
 * The button's name for a reader of words, its visible words first: "Why this order? Hilltop General Store is one of
 * the 9 ready orders made short".
 */
export const whyThisOrderName = (lost: number, store: string) =>
  lost === 1
    ? `Why this order? ${store} is the ready order made short`
    : `Why this order? ${store} is one of the ${count(lost)} ready orders made short`;

/**
 * The order named under the count, before any press, from the shortage's own answer: "Hilltop General Store · ships Thu
 * 24 Dec · short of gingerbread cookies". Where the answer names no ingredient for it, the store and the day alone.
 */
export function oneInView(store: string, committedShipDate: string, parts: readonly string[]): string {
  const head = `${store} · ships ${shortDate(dateOf(committedShipDate))}`;
  return parts.length ? `${head} · short of ${parts.map((p) => shortPartName(p, false)).join(', ')}` : head;
}
/** The same under the table, where the table is too narrow to hold it under the count: "One of the 9: Hilltop ...". */
export const oneInViewBelow = (lost: number, line: string) =>
  lost === 1 ? `The one made short: ${line}` : `One of the ${count(lost)}: ${line}`;
/** What the panel is, for a reader of words: "One ready order the late 440 would make short". */
export const showOneName = (shipment: string) => `One ready order ${shipment} would make short`;

/** While the order's evidence is read. */
export const SHOW_ONE_COUNTING = 'Counting over all open orders…';
/** While the orders the whole shipment makes short are read. */
export const SHOW_ONE_CHECKING = 'Checking the queue…';

/** "the packs" where the ingredient is counted in packs, else "the delivery", as the subject of "make ready". */
const deliveryOf = (receivedPart: string) =>
  unitsName(receivedPart) === 'packs' ? 'the packs' : 'the delivery';
const makes = (receivedPart: string) => (unitsName(receivedPart) === 'packs' ? 'make' : 'makes');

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

// The order as before and after: its head, then two cells side by side, "Now" and "With all 440 packs received".

/** The card's head: "Hilltop General Store · queue 250 · due Thu 24 Dec". */
export const showOneHead = (store: string, position: number, committedShipDate: string) =>
  `${store} · queue ${count(position)} · due ${shortDate(dateOf(committedShipDate))}`;

/** The first cell's head. */
export const ONE_NOW = 'Now';

/** The second cell's head: "With all 440 packs received", "With all 1 pack received", "With all 30 toffee received". */
export function oneWithAll(full: number, receivedPart: string): string {
  const unit = unitsName(receivedPart);
  return `With all ${count(full)}${unit ? ` ${full === 1 && unit === 'packs' ? 'pack' : unit}` : ''} received`;
}

/** What the order needs of the ingredient, from its evidence: "Needs 2 packs of gingerbread cookies." */
export const oneNeeds = (needed: number, partName: string) => `Needs ${quantityWithUnit(needed, partName)}.`;

/** What is left of it when the order's turn comes: "64 are left at its turn.", "1 is left ...", "None are left ...". */
export const oneLeft = (left: number) =>
  left === 0 ? 'None are left at its turn.' : `${count(left)} ${left === 1 ? 'is' : 'are'} left at its turn.`;

/** Once the whole shipment is in, what the order misses: "Missing 2 packs of gingerbread cookies." */
export const oneMissing = (shortfall: number, partName: string) =>
  `Missing ${quantityWithUnit(shortfall, partName)}.`;

/** Once the whole shipment is in, where the answer gives no quantity: "Lacks gingerbread cookies." */
export const oneLacks = (partName: string) => `Lacks ${shortPartName(partName, false)}.`;

/**
 * Under the two cells, from the packs answer at the full quantity: "53 orders the packs make ready come earlier in the
 * queue and take the gingerbread cookies first, the nearest Riverbend Pharmacy (queue 241)." With one taker it names
 * that one; with none it says nothing.
 */
export function oneTakers(p: {
  receivedPart: string;
  partName: string;
  takenBy: { total: number; orders: { customerName: string; position: number }[] } | null;
}): string | null {
  const t = p.takenBy;
  if (!t || t.total === 0) return null;
  const who = deliveryOf(p.receivedPart);
  const what = `the ${shortPartName(p.partName, false)}`;
  const near = t.orders[0];
  if (t.total === 1)
    return near
      ? `1 order ${who} ${makes(p.receivedPart)} ready comes earlier in the queue and takes ${what} first: ${near.customerName} (queue ${count(near.position)}).`
      : `1 order ${who} ${makes(p.receivedPart)} ready comes earlier in the queue and takes ${what} first.`;
  const first = `${count(t.total)} orders ${who} ${makes(p.receivedPart)} ready come earlier in the queue and take ${what} first`;
  return near ? `${first}, the nearest ${near.customerName} (queue ${count(near.position)}).` : `${first}.`;
}

/** The button that lists the orders taking the ingredient first: "Show those 53 orders"; for one, "Show that order". */
export const showThose = (total: number) =>
  total === 1 ? 'Show that order' : `Show those ${count(total)} orders`;
/** How many of them the list shows at most, nearest first. */
export const THOSE_SHOWN = 10;
/** One of them: "Riverbend Pharmacy, queue 241". */
export const thoseItem = (store: string, position: number) => `${store}, queue ${count(position)}`;
