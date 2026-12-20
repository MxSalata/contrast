// The evidence panel's own words, and the sentences it builds from the answer of GET /orders/{orderId}/evidence. Every
// figure in them is read from an answer (that one, or the board's summary and run-out); the panel types no number of
// its own.
import { cellDate, count, quantityWithUnit, shortPartName, unitsName } from '@/api/format';
import type { Blocker, EvidencePart, LostPart, LotView, OrderEvidence, OrderState } from '@/api/types';
import * as W from '@/api/words';

export const WHY_NOT = 'Why not?';
export const EVIDENCE_SELECTED = 'Evidence · selected order';
export const LOTS_PASSED_OVER = 'Lots passed over';
export const LOTS_HEADING = 'Why not? · Lots passed over';
/** Beside the heading after "Why not?" is pressed on the order the panel already shows. */
export const ANSWER_SHOWN = 'Here is why it cannot be packed today.';
export const BACK_TO_ORDER = 'Back to the order';
export const LOADING_EVIDENCE = "Loading this order's evidence";
export const NOT_IN_THIS_ANSWER = 'The basket lines are not in this answer.';
export const ALL_OR_NOTHING = 'all or nothing';
export const AT_ITS_TURN = 'Each ingredient at its turn';
export const PICKED_AT_ITS_TURN = 'Each ingredient and the lots picked for it';

/** The order facts' labels, as the panel shows them. */
export const FACT_LABELS = {
  queue: 'Queue',
  committed: 'Committed ship date',
  baskets: 'Baskets left',
  placed: 'Placed',
  requested: 'Requested ship date',
  boundary: 'Lots must last to',
} as const;

/** The ingredient table's column headings, over each ingredient's line of figures (its name is the line above). */
export const PART_COLUMNS = ['Ingredient', 'Needs', 'Usable left', 'Result · next lot expires'] as const;

export const ENOUGH = 'Enough';
export const PICKED = 'Picked';

/** The words of a lot's status, the skip reasons with a capital first letter, and the two statuses of a lot used. */
export const LOT_STATUS_WORDS: Record<LotView['status'], string> = {
  picked: 'Picked',
  candidate: 'Would be taken',
  expired: 'Expired',
  shelf_life_too_short: 'Too close to expiry to ship',
  taken_by_earlier_orders: 'Taken by earlier orders',
  empty: 'Empty',
  fully_reserved: 'Reserved for released orders',
  no_expiry: 'No expiry date',
};

/** The statuses of a lot that may still ship for the order: neither expired, nor too close to expiry, nor dateless. */
const USABLE: readonly LotView['status'][] = [
  'picked',
  'candidate',
  'taken_by_earlier_orders',
  'fully_reserved',
];
export const isUsable = (lot: LotView) => USABLE.includes(lot.status);

/** The lot view's columns, and the lines under its table. */
export const LOT_COLUMNS = [
  'Expires · lot',
  'On the shelf',
  'Free at the start',
  'Why it was passed over',
] as const;
export const lotsTableHeading = (partName: string) =>
  `${shortPartName(partName, true)}: every lot, first to expire first`;
export const allLots = (n: number) => `All ${count(n)} lots`;
export const needsLine = (needed: number, shortfall: number) =>
  shortfall > 0 ? `needs ${count(needed)}: short ${count(shortfall)}` : `needs ${count(needed)}: enough`;
export const OTHER_PARTS_HEADING = 'Its other ingredients: enough, after passing over these lots';
export const OTHER_COLUMNS = [
  'Ingredient',
  'Needs',
  'Lots passed over',
  'Taken by earlier orders',
  'Next lot: expires',
] as const;
/** The order fact's label for its boundary: a lot must last to it, or past it when its last day does not count. */
export const boundaryLabel = (lastDay: W.LastDay = 'counts') =>
  lastDay === 'too_soon' ? 'Lots must last past' : FACT_LABELS.boundary;
export const boundaryLine = (
  boundary: string,
  shipDate: string,
  days: number,
  lastDay: W.LastDay = 'counts',
) =>
  lastDay === 'too_soon'
    ? `Every lot must last past ${boundary} (ship date ${shipDate} plus ${count(days)} days; the last day does not count).`
    : `Every lot must last to ${boundary} (ship date ${shipDate} plus ${count(days)} days; the last day counts).`;
export const definitions = (planning: string, boundary: string, lastDay: W.LastDay = 'counts') =>
  `Expired: past its expiry date on ${planning}. Too close to expiry to ship: it expires ` +
  `${lastDay === 'too_soon' ? 'on or before' : 'before'} ${boundary}. ` +
  'Taken by earlier orders: units that orders earlier in the queue take first.';
export const NO_LOTS_LISTED = 'This answer lists no lots for this ingredient.';
export const showLots = (partName: string) => `Lots of ${shortPartName(partName, false)}`;

/** The state badge beside the store's name. */
export function stateBadge(state: OrderState, primary: Blocker | null): string {
  if (state === 'short' && primary) return `Short: ${shortPartName(primary.partName, false)}`;
  if (state === 'short') return 'Short';
  if (state === 'no_lasting_stock') return 'Stock expires too soon';
  return state === 'released' ? 'Released' : 'Ready';
}

/**
 * The run-out and queue figures of the first line: "position 93 of 504; they run out at position 89". The run-out is
 * left out when the plan stores none for the part.
 */
function positions(position: number, openOrders: number, runOutAt: number | null): string {
  const queue = `position ${count(position)} of ${count(openOrders)}`;
  return runOutAt === null ? queue : `${queue}; they run out at position ${count(runOutAt)}`;
}

export interface FirstLineFigures {
  /** The order's queue position (the order in GET /orders/{orderId}/evidence). */
  position: number;
  /** The summary's open orders (GET /board). */
  openOrders: number;
  /** The stored run-out position of the part (the runOut of GET /board), or null when the plan stores none. */
  runOutAt: number | null;
  /** The usable units of the part free at the start of the plan, or null when the answer does not give them. */
  usable: number | null;
  /** Of those, the units orders earlier in the queue took, or null to read them as the usable units not left at its turn. */
  taken: number | null;
  /** The usable units of the part reserved for released orders, or null when the answer does not give them. */
  reserved: number | null;
}

/**
 * The first line for an order short of a part:
 * before a release, "Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable
 * packs by position 89."; after one, "It needs 4 packs of candy canes; 0
 * available at its turn; no free stock: the 70 usable packs are reserved for released orders.". A blocker whose cause is
 * the shelf life says how long its lots must last: to the boundary, or past it when the last day does not count.
 */
export function firstLine(
  blocker: Blocker,
  f: FirstLineFigures,
  boundary: string,
  lastDay: W.LastDay = 'counts',
): string {
  // The first quantity of the panel says its unit; the usable units after it say the unit alone.
  const units = unitsName(blocker.partName);
  const start = `It needs ${quantityWithUnit(blocker.needed, blocker.partName)}; ${count(blocker.availableAtTurn)} available at its turn`;
  if (blocker.cause === 'no_free_stock') {
    const usable = f.reserved === null ? `the usable ${units}` : `the ${count(f.reserved)} usable ${units}`;
    return `${start}; no free stock: ${usable} are reserved for released orders.`;
  }
  if (blocker.cause === 'shelf_life')
    return `${start} in lots lasting ${lastDay === 'too_soon' ? 'past' : 'to'} ${boundary} (${positions(f.position, f.openOrders, null)}).`;
  // Taken by earlier orders: the one reason, said once, with what is left at its turn and where the usable units ran out.
  const left = blocker.availableAtTurn;
  const head = `Needs ${quantityWithUnit(blocker.needed, blocker.partName)}, and ${
    left === 0 ? 'none are' : `only ${count(left)} ${left === 1 ? 'is' : 'are'}`
  } left at position ${count(f.position)}`;
  let took = `the usable ${units}`;
  if (f.usable !== null) {
    const taken = f.taken ?? f.usable - left;
    took =
      taken === f.usable
        ? `all ${count(f.usable)} usable ${units}`
        : `${count(taken)} of the ${count(f.usable)} usable ${units}`;
  }
  const by = f.runOutAt === null ? '' : ` by position ${count(f.runOutAt)}`;
  return `${head}: earlier orders took ${took}${by}.`;
}

/**
 * The start of the line that names the ingredients with too little stock lasting to the order's boundary, or past it
 * when the shelf life's last day does not count.
 */
export const notLastingLead = (boundary: string, n: number, lastDay: W.LastDay = 'counts') =>
  `Not enough stock lasts ${lastDay === 'too_soon' ? 'past' : 'to'} ${boundary} for ${n === 1 ? 'one more ingredient' : `${count(n)} more ingredients`}: `;

/**
 * The two figures GET /orders/{orderId}/evidence adds to each part for the first line; optional until the generated
 * types carry them.
 */
type PartFigures = EvidencePart & {
  eligibleFreeAtStart?: number | null;
  takenByEarlierOrders?: number | null;
};

/**
 * The usable units of a part free at the start of the plan: the `eligibleFreeAtStart` of GET /orders/{orderId}/evidence
 * when the answer carries it, else the free units of the part's usable lots as the answer lists them; null when it
 * lists none.
 */
export function usableAtStart(part: EvidencePart): number | null {
  const given = (part as PartFigures).eligibleFreeAtStart;
  if (typeof given === 'number') return given;
  if (part.lots.length === 0) return null;
  return part.lots.filter(isUsable).reduce((n, l) => n + l.freeQuantity, 0);
}

/**
 * The units of a part taken by orders earlier in the queue, in GET /orders/{orderId}/evidence, when the answer carries
 * them.
 */
export function takenAtStart(part: EvidencePart): number | null {
  const given = (part as PartFigures).takenByEarlierOrders;
  return typeof given === 'number' ? given : null;
}

/** The usable units of a part held by released orders, from its lots as the answer lists them; null when it lists none. */
export function reservedUsable(part: EvidencePart): number | null {
  if (part.lots.length === 0) return null;
  return part.lots.filter(isUsable).reduce((n, l) => n + Math.max(0, l.quantity - l.freeQuantity), 0);
}

/** The heading of the shipments list: the one blocker part's name, or all of them. */
export const inboundHeading = (partNames: string[]) =>
  partNames.length === 1 ? `${shortPartName(partNames[0], true)} on the way` : 'Ingredients on the way';
export const NO_INBOUND_SEVERAL = 'No undelivered shipment carries these ingredients.';

/**
 * A shipment's effect, its gain with its cost beside it: "104 more orders ready if the Cocoa Ridge Chocolatiers
 * shipment is received: 440 packs of candy canes, promised Wed 9 Dec", then "9 others short of gingerbread cookies, net 95
 * orders, 210 baskets, after a verified receipt with an expiry date."
 */
export const effectGain = (e: {
  ordersGained: number;
  supplierName: string;
  what: string;
  promised: string;
}) =>
  `${count(e.ordersGained)} more orders ready if the ${e.supplierName} shipment is received: ${e.what}, ` +
  `promised ${e.promised}`;
export const effectCost = (e: {
  ordersLost: number;
  netOrders: number;
  netBaskets: number;
  lostByPart?: LostPart[] | null;
}) =>
  `${W.othersShort(e.ordersLost, e.lostByPart)}, net ${count(e.netOrders)} orders, ` +
  `${count(e.netBaskets)} baskets, after a verified receipt with an expiry date.`;
/** A shipment whose effect was not calculated: what it carries, and no readiness figure. */
export const effectNotCalculated = (e: { supplierName: string; what: string; promised: string }) =>
  `The ${e.supplierName} shipment: ${e.what}, promised ${e.promised}. ` + EFFECT_NOT_CALCULATED_LIMIT;
/** What a shipment carries of the order's blocker parts: "440 packs of candy canes". */
export const carries = (lines: { quantity: number; partName: string }[]) =>
  lines.map((l) => quantityWithUnit(l.quantity, l.partName)).join(', ');

/** The supplier record's heading and columns. */
export const supplierHeading = (several: boolean, from: string, to: string) =>
  `${several ? "Its suppliers'" : "Its supplier's"} deliveries on time, ${from} to ${to}`;
export const SUPPLIER_COLUMNS = ['Supplier', 'By the promised date', 'By the date we asked'] as const;
export const ofPercent = (numerator: number, denominator: number, percent: string) =>
  `${count(numerator)} of ${count(denominator)} (${percent})`;

/** The shortage box: the part's shortage and its state. */
export const shortageTitle = (partName: string) => `${shortPartName(partName, true)}: short`;
export const SHORTAGE_STATE: Record<OrderEvidence['shortages'][number]['state'], string> = {
  decision_required: 'Awaiting decision',
  action_outstanding: 'Choice recorded; still short',
  resolved: 'No longer short',
};

/** A basket line: "Winter Wonderland Grand Basket ×1", with what has shipped of it when anything has. */
export const lineWords = (l: {
  basketName: string;
  lineNumber: number;
  remaining: number;
  shipped: number;
}) =>
  l.shipped > 0
    ? `${l.basketName} ×${count(l.remaining)} (line ${l.lineNumber}; ${count(l.shipped)} shipped)`
    : `${l.basketName} ×${count(l.remaining)} (line ${l.lineNumber})`;

/** A lot's expiry in a narrow cell, without its weekday: "2 Jan 2027". */
export const dayMonthYear = (value: string) => cellDate(value).replace(/^\w+ /, '');

/** The queue fact: "93 of 504 (92 before it)". */
export const queueFact = (position: number, openOrders: number) =>
  `${count(position)} of ${count(openOrders)} (${count(position - 1)} before it)`;

/** The plan the panel waits for when the board shows another one. */
export const PLAN_CHANGED = 'The plan changed; reading the board and this order again.';

/** The row that holds the shipments not past their promised date: "9 more expected shipments". */
export const moreShipments = (n: number, afterOthers: boolean) =>
  `${count(n)} ${afterOthers ? 'more ' : ''}expected shipment${n === 1 ? '' : 's'}`;

export const EFFECT_NOT_CALCULATED_LIMIT = 'If it is received: not calculated: more than 12 shipments.';

export const WINDOW_MOVE = 'Move';
export const WINDOW_MINIMISE = 'Minimise';
export const WINDOW_CLOSE = 'Close';
export const WINDOW_MOVE_HINT =
  'Drag the title bar to move the window, or use Alt and the arrow keys. Hold Shift for larger steps.';
export const WINDOW_MINIMISED = 'The order is minimised below.';
export const WINDOW_MINIMISE_HINT = 'Minimise: keep this order at the bottom of the page';
export const WINDOW_RESIZE = 'Resize the window';
export const WINDOW_RESIZE_HINT =
  'Drag, or use the arrow keys: left and right change the width, up and down the height. Hold Shift for larger steps.';
/** Said to a screen reader once the keys that resize the window stop. */
export const windowSize = (width: number, height: number) =>
  `The window is ${count(width)} by ${count(height)} pixels.`;
/** The minimised window's tab: what pressing it does, then the order it holds. */
export const WINDOW_RESTORE = `Restore ${W.WHY_NOT}`;
/** The same for a ready or released order, whose window answers no "Why not?". */
export const WINDOW_RESTORE_ORDER = "Restore the order's window";
export const restoreWhat = (state: OrderState | undefined) =>
  state === 'ready' || state === 'released' ? WINDOW_RESTORE_ORDER : WINDOW_RESTORE;
export const restoreOrder = (row: { customerName: string; position: number }) =>
  `${row.customerName} · queue ${count(row.position)}`;
/** In the title bar for a few seconds once another order takes the window's place: the order it showed before. */
export const replacedOrder = (tab: string) => `Replaced ${tab}`;
export const windowName = (row: { customerName: string; position: number; state: OrderState }) =>
  `${row.customerName} · queue ${count(row.position)} · ${W.STATE_WORDS[row.state]}`;

// The window's head: the answer as its title and one line of the order's place.
/** After the store's name in the title: "short by 4 packs of candy canes", or the state in the board's words. */
export const answerTitle = (
  state: 'ready' | 'short' | 'no_lasting_stock' | 'released',
  shortBy: string | null,
  blockers: number,
) =>
  state === 'short'
    ? blockers > 1
      ? `short of ${count(blockers)} ingredients`
      : shortBy
        ? `short by ${shortBy}`
        : 'short'
    : state === 'no_lasting_stock'
      ? 'stock expires too soon'
      : state === 'released'
        ? 'released'
        : 'ready to pack';
/** Under the title: "Queue 93 of 504 · 2 baskets · due Fri 11 Dec". */
export const scopeLine = (position: number, openOrders: number, baskets: number, due: string) =>
  `Queue ${count(position)} of ${count(openOrders)} · ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'} · due ${due}`;
/** Opens the order's other dates and its id. */
export const DETAILS = 'Details';
export const ORDER_ID = 'Order id';

// The top of "Why not?": the title from the board's row while the answer is read, and what to do first as the rules'
// question and one sentence.

/** "Lakeview Supermarket: short by 4 packs of candy canes", from the board's row, as the answer's title says it. */
export function rowTitle(row: {
  customerName: string;
  state: OrderState;
  primaryBlocker: Blocker | null;
  blockerCount: number;
}): string {
  const b = row.primaryBlocker;
  const shortBy = b && b.cause !== 'shelf_life' ? quantityWithUnit(b.shortfall, b.partName) : null;
  return `${row.customerName}: ${answerTitle(row.state, shortBy, row.blockerCount)}`;
}

const possessive = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/**
 * The rules' question about the shipment they ask the dock about: "Ask the dock first: have Prairie Crunch Snacks' 117
 * packs of candy canes, expected today, arrived?"
 */
export const askDockQuestion = (s: { supplierName: string; what: string; status: string; single: boolean }) =>
  `Ask the dock first: ${s.single ? 'has' : 'have'} ${possessive(s.supplierName)} ${s.what}, ${s.status}, arrived?`;

/**
 * What the shipment frees, where it makes no ready order short: "They free this order, the 2 others due now and 53
 * later ones, with no ready order lost." `thisOrder`: the order is due now and freed with every order due now. Null
 * where it makes a ready order short or frees nothing.
 */
export function askDockFrees(p: {
  ordersGained: number;
  gainedDueNow: number;
  ordersLost: number;
  dueNow: number;
  single: boolean;
  thisOrder: boolean;
}): string | null {
  if (p.ordersLost !== 0 || p.ordersGained === 0) return null;
  const they = p.single ? 'It frees' : 'They free';
  const later = p.ordersGained - p.gainedDueNow;
  const laterWords = later === 1 ? '1 later one' : `${count(later)} later ones`;
  const tail = ', with no ready order lost.';
  if (p.thisOrder && p.gainedDueNow === p.dueNow && p.gainedDueNow >= 1) {
    const others = p.gainedDueNow - 1;
    const due =
      others === 0 ? '' : others === 1 ? 'the other order due now' : `the ${count(others)} others due now`;
    const parts = ['this order', due, later > 0 ? laterWords : ''].filter(Boolean);
    const joined =
      parts.length === 1 ? parts[0] : `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}`;
    return `${they} ${joined}${tail}`;
  }
  const d = p.gainedDueNow;
  const dueWhom =
    d === 0
      ? ''
      : d >= p.dueNow
        ? p.dueNow === 1
          ? 'the order due now'
          : `the ${count(p.dueNow)} orders due now`
        : `${count(d)} of the ${count(p.dueNow)} orders due now`;
  if (!dueWhom) return `${they} ${count(later)} later ${later === 1 ? 'order' : 'orders'}${tail}`;
  return later > 0 ? `${they} ${dueWhom} and ${laterWords}${tail}` : `${they} ${dueWhom}${tail}`;
}
