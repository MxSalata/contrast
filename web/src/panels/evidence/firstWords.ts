// The words of "What if this order went first?" in the evidence panel, and the sentences it builds from the answer of
// GET /orders/{orderId}/first. Every figure and name in them is read from that answer or from the order's evidence;
// the block types no number of its own.
import { count, sentenceDate, shortPartName } from '@/api/format';
import type { Blocker } from '@/api/types';
import * as W from '@/api/words';

export const FIRST_BUTTON = 'What if this order went first?';
export const FIRST_WORKING = 'Working out the queue with this order first.';
export const FIRST_AGAIN = 'The plan has changed: working it out again on the new plan.';
export const FIRST_FAILED = 'The look could not be worked out.';
export const FIRST_TRY_AGAIN = 'Try again';
export const NOTHING_RECORDED = 'Nothing is recorded.';
export const FIRST_HEADING = 'If this order went first';

/**
 * Parts named as a sentence names them, at most three, then the rest counted: "candy canes", "candy canes and
 * peppermint bark", "a, b, c and 6 more ingredients".
 */
export function partsInWords(names: string[]): string {
  const bare = names.map((n) => shortPartName(n, false));
  if (bare.length > 3) return `${bare.slice(0, 3).join(', ')} and ${count(bare.length - 3)} more ingredients`;
  if (bare.length <= 1) return bare.join('');
  return `${bare.slice(0, -1).join(', ')} and ${bare[bare.length - 1]}`;
}

/**
 * Before any press, for an order going first cannot help: what it lacks even at the front of the queue. Stock that does
 * not last long enough is named first, as the order's state is; else too little free stock.
 */
export function notHelpedLine(blockers: Pick<Blocker, 'cause' | 'partName'>[]): string {
  const lasting = blockers.filter((b) => b.cause === 'shelf_life').map((b) => b.partName);
  if (lasting.length)
    return `Going first would not help: even at the front of the queue, not enough of the ${partsInWords(lasting)} in stock lasts long enough for its ship date.`;
  const free = blockers.filter((b) => b.cause === 'no_free_stock').map((b) => b.partName);
  return `Going first would not help: even at the front of the queue, there is not enough free stock of ${partsInWords(free)}.`;
}

const baskets = (n: number) => `${count(n)} ${n === 1 ? 'basket' : 'baskets'}`;
const orders = (n: number) => `${count(n)} ${n === 1 ? 'order' : 'orders'}`;

/** A store's name before its order: "Lakeview Supermarket's", "Snowcap Outfitters'". */
export const whose = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/** The look's order, as the sentences name it. */
export type FirstOrder = {
  customerName: string;
  remainingBaskets: number;
  stateFirst: string;
  keepsShipDate: boolean;
  shipDateForPlanning: string;
  shortOf: { partName: string }[];
};

/**
 * The first sentence: the order at the front of the queue and what it would be. "At the front of the queue, Lakeview
 * Supermarket's order could be packed: 2 baskets." With its ship date after the planning date, the clause that it
 * keeps it: "It keeps its ship date of Tue 15 Dec for the shelf-life check."
 */
export function firstLine(o: FirstOrder, planningDate: string): string {
  const head =
    o.stateFirst === 'ready'
      ? `At the front of the queue, ${whose(o.customerName)} order could be packed: ${baskets(o.remainingBaskets)}.`
      : `Even at the front of the queue, ${whose(o.customerName)} order would still be short of ${partsInWords(o.shortOf.map((s) => s.partName))}.`;
  if (!o.keepsShipDate) return head;
  return `${head} It keeps its ship date of ${sentenceDate(o.shipDateForPlanning, planningDate)} for the shelf-life check.`;
}

/** An order of a list as a sentence names it. */
export type NamedOrder = {
  orderId: string;
  customerName: string;
  position: number;
  dueGroup: string;
  committedShipDate: string;
  remainingBaskets: number;
};

const DUE_WORDS: Record<string, string> = { overdue: 'overdue', today: 'due today' };

/** "Giftly Online (position 87, due today, 3 baskets)"; an order due later is named by its ship date. */
export function namedOrder(o: NamedOrder, planningDate: string): string {
  const due = DUE_WORDS[o.dueGroup] ?? `ships ${sentenceDate(o.committedShipDate, planningDate)}`;
  return `${o.customerName} (position ${count(o.position)}, ${due}, ${baskets(o.remainingBaskets)})`;
}

/** At most three orders by name, then "and N more": "A, B and C", "A, B, C and 4 more". */
export function threeByName(names: string[], total: number): string {
  const shown = names.slice(0, 3);
  const more = total - shown.length;
  if (more > 0) return `${shown.join(', ')} and ${count(more)} more`;
  if (shown.length <= 1) return shown.join('');
  return `${shown.slice(0, -1).join(', ')} and ${shown[shown.length - 1]}`;
}

/** Who pays: "1 ready order would become short: Giftly Online (position 87, due today, 3 baskets)." */
export function lostLine(total: number, names: string[]): string {
  if (total === 0) return 'No ready order would become short.';
  const head =
    total === 1 ? '1 ready order would become short' : `${count(total)} ready orders would become short`;
  return `${head}: ${threeByName(names, total)}.`;
}

/** The other orders made ready, besides the one put first: "1 more order would become ready: Corner Pantry (...)." */
export function alsoLine(total: number, names: string[]): string | null {
  if (total === 0) return null;
  const head =
    total === 1 ? '1 more order would become ready' : `${count(total)} more orders would become ready`;
  return `${head}: ${threeByName(names, total)}.`;
}

/** "1 basket fewer", "3 more baskets", "the same baskets". */
function netBaskets(n: number): string {
  if (n === 0) return 'the same baskets';
  return n > 0 ? `${count(n)} more ${n === 1 ? 'basket' : 'baskets'}` : `${baskets(-n)} fewer`;
}

/**
 * Gained, lost and net together, never one alone: "Gained 1 order (2 baskets), lost 1 order (3 baskets). Net: no more
 * orders ready, 1 basket fewer."
 */
export function balanceLine(f: {
  ordersGained: number;
  basketsGained: number;
  ordersLost: number;
  basketsLost: number;
  netOrders: number;
  netBaskets: number;
}): string {
  return `${balanceGainedLost(f)} ${balanceNet(f)}`;
}
/** The first half of the balance: "Gained 1 order (2 baskets), lost 1 order (3 baskets)." */
export const balanceGainedLost = (f: {
  ordersGained: number;
  basketsGained: number;
  ordersLost: number;
  basketsLost: number;
}) =>
  `Gained ${orders(f.ordersGained)} (${baskets(f.basketsGained)}), lost ${orders(f.ordersLost)} (${baskets(f.basketsLost)}).`;
/** The net, the line that carries the look's weight: "Net: no more orders ready, 1 basket fewer." */
export const balanceNet = (f: { netOrders: number; netBaskets: number }) =>
  `Net: ${W.netReady(f.netOrders)}, ${netBaskets(f.netBaskets)}.`;
/** Above the rows of the orders that would become short: "1 ready order would become short:". */
export const lostHead = (total: number) =>
  total === 1 ? '1 ready order would become short:' : `${count(total)} ready orders would become short:`;
/** Under the rows, the orders the answer counts but does not list: "And 4 more." */
export const lostMore = (n: number) => `And ${count(n)} more.`;

/** The rules the look used, in the header's words: "This order first, then committed ship date, then date placed. Shelf life: 21 days, last day does not count." */
export function rulesLine(r: {
  priorityRule: keyof typeof W.PRIORITY_WORDS;
  shelfLifeDays: number;
  shelfLifeLastDay: W.LastDay;
}): string {
  return `This order first, then ${W.PRIORITY_WORDS[r.priorityRule]}. ${W.shelfLifeLabel(r.shelfLifeDays, r.shelfLifeLastDay)}.`;
}
