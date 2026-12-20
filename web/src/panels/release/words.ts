// The words of the Release region and its review that no other part of the page uses. Words two places share are in
// api/words.ts.
import { count } from '@/api/format';

export const NOTHING_RESERVED = 'Nothing is reserved yet';
export const snapshotChip = (date: string) => `Calculated on the snapshot of ${date} (supplied data)`;
export const lotsFromChip = (date: string, days: number, lastDay: 'counts' | 'too_soon' = 'counts') =>
  `Lots expiring ${lastDay === 'too_soon' ? 'after' : 'on or after'} ${date} (${count(days)} days)`;
export const BY_INGREDIENT = 'What will be reserved, by ingredient';
export const BY_ORDER = 'Orders, in queue order';
export const firstOf = (shown: number, all: number) => `(first ${count(shown)} of ${count(all)})`;
export const showAll = (n: number) => `Show all ${count(n)} orders and their lots`;
export const INGREDIENT = 'Ingredient';
export const UNITS = 'Units';
export const LOTS = 'Lots';
export const ORDERS = 'Orders';
export const QUEUE = 'Queue';
export const STORE = 'Store';
export const BASKETS = 'Baskets';
export const TOTAL = 'Total';
/** The name of what scrolls in the review between its head and foot: the two lists beside each other. */
export const LISTS_AREA = 'What will be reserved, by ingredient and by order';
/** One lot an order takes, under the order's row once every order is shown: "Candy canes, lot 179458b8 × 2". */
export const pickLine = (part: string, lot: string, quantity: number) =>
  `${part}, lot ${lot} × ${count(quantity)}`;

/** Said of each left-out order, which is pressed to see what stops it. */
export const EXCLUDED_WHY_NOT = "Closes this review and opens the order's Why not?";

/** The box that says what releasing does; the sentence in the middle is the shared "does not post" sentence. */
export const APPROVING = 'Releasing';
export const APPROVING_RESERVES =
  'reserves this stock for these orders in one step and asks Supply Chain Orchestrator to open one packing task.';
/** In the dialog before the release: until when it can be undone, as the packing list offers it. */
export const CANCEL_UNTIL_STARTED = 'You can cancel a release until packing is marked started.';
export const CHECKED_AGAIN =
  'As you release, every order is checked against the stock again; if anything changed, nothing is reserved and this review opens again.';

/** The one line kept above the two buttons where the whole review scrolls as one page: the box above says the rest. */
export const approvingShort = (orders: number) =>
  `Releasing reserves stock for ${orders === 1 ? 'this order' : `these ${count(orders)} orders`}.`;

export const RESERVING = 'Releasing';
export const STALE_HEADING = 'The plan changed since this preview';
export const REVIEW_AGAIN = 'Review again';
/**
 * Why an order is left out, with the ingredient that stops it where the row names one: "short of candy canes", "stock
 * of gingerbread cookies expires too soon"; the state alone where it names none.
 */
export const leftOutWhy = (state: string, stateWords: string, part: string | null) =>
  part === null
    ? stateWords
    : state === 'short'
      ? `short of ${part}`
      : state === 'no_lasting_stock'
        ? `stock of ${part} expires too soon`
        : stateWords;

/** One difference between the preview and the plan now, from the refusal's own list. */
export interface PreviewChange {
  orderId: string | null;
  change: 'state_changed' | 'picks_changed' | 'no_longer_open' | 'rules_changed';
  before: unknown;
  after: unknown;
}

export function staleChangeLine(c: PreviewChange, who: string): string {
  switch (c.change) {
    case 'state_changed':
      return `${who}: was ${String(c.before)}, now ${String(c.after)}.`;
    case 'picks_changed':
      return `${who}: its lots changed.`;
    case 'no_longer_open':
      return `${who}: no longer open.`;
    case 'rules_changed':
      return 'The rules changed since this preview.';
  }
}

/** What to do after a refusal whose own words say only what happened. */
export const NOTHING_RESERVED_TRY_LATER = 'Nothing was reserved. Close this review and try again later.';
export const ALREADY_RELEASED_NEXT =
  'Nothing new was reserved. The release that holds these orders is listed in the Release region.';

export const TOUR_ASKS =
  "For this step of the tour: open Review today's release, then press the Release button in it.";

/** The review's four figures, each over its unit: what will be released and what it reserves. */
export const totalTiles = (t: {
  orders: number;
  baskets: number;
  units: number;
  lots: number;
}): [string, string][] => [
  [t.orders.toLocaleString('en-US'), t.orders === 1 ? 'order' : 'orders'],
  [t.baskets.toLocaleString('en-US'), t.baskets === 1 ? 'basket' : 'baskets'],
  [t.units.toLocaleString('en-US'), t.units === 1 ? 'unit to reserve' : 'units to reserve'],
  [t.lots.toLocaleString('en-US'), t.lots === 1 ? 'lot' : 'lots'],
];

/** The ticked orders the board does not show now, as the bar of the ticked orders counts them. */
export interface TicksAwayCount {
  otherTab: number;
  otherTabs: number;
  notShown: number;
}

/** What the bar adds when some ticked orders are not on the board as shown: "1 in another tab, 2 not shown". */
function awayWords(away: TicksAwayCount): string {
  const parts: string[] = [];
  if (away.otherTab > 0)
    parts.push(`${count(away.otherTab)} in ${away.otherTabs > 1 ? 'other tabs' : 'another tab'}`);
  if (away.notShown > 0) parts.push(`${count(away.notShown)} not shown`);
  return parts.join(', ');
}

/** The group of the bar that stays in view while orders are ticked. */
export const TICKED_ORDERS = 'Ticked orders';
/** The bar's line: "3 selected · 4 baskets", and "(1 in another tab)" after it when the board does not show some. */
export function tickedLine(orders: number, baskets: number, away: TicksAwayCount): string {
  const line = `${count(orders)} selected · ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
  const more = awayWords(away);
  return more ? `${line} (${more})` : line;
}
/** Unticks every ticked order, those the board does not show included. */
export const CLEAR = 'Clear';
/** What a screen reader is told, politely, once the ticks have settled: "3 orders selected, 4 baskets." */
export function tickedSaid(orders: number, baskets: number, away: TicksAwayCount): string {
  const line = `${count(orders)} ${orders === 1 ? 'order' : 'orders'} selected, ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
  const more = awayWords(away);
  return `${line}${more ? `; ${more}` : ''}.`;
}
/** The same once the last tick is taken away. */
export const NONE_TICKED = 'No orders selected.';
