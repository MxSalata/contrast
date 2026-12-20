// The page's own words that these specs check in more than one place or in more than one state, each written once here
// as the page's words file (web/src/api/words.ts) gives it. The specs run from this folder alone, so they cannot load
// that file; "first screen" checks instead that every sentence below is in the page's own script as served, so a
// change of the page's words fails here rather than being checked against an old copy.

/** The tails of a shortage's first line on the board, by the state of the shortage and its decision issue. */
export const BOARD_TAIL = {
  decisionNeeded: 'Decision needed.',
  raising: 'Checking.',
  analysing: 'Analysing.',
  failed: 'The analysis did not finish.',
  choiceKept: 'Not confirmed yet: your decision is kept.',
  stillShort: 'Still short.',
  /** In place of "Decision needed." where the shortage blocks no order due now. */
  decideLater: 'Decide when you are ready.',
} as const;

/** After "Decision needed." while no decision issue has been raised yet. */
export const OPEN_TO_ANALYSE = 'Open to analyse.';

/** The short name of a decided option, as the board's line ends with it: "Decided 20:25: ask the dock." */
export const OPTION_SHORT: Record<string, string> = {
  ask_dock: 'ask the dock',
  chase_supplier: 'chase the supplier',
  hold_review: 'hold',
};

/** The board's tail once a decision is recorded, at its time in the warehouse's clock with its zone's short name. */
export const boardDecided = (time: string, optionId: string) => `Decided ${time}: ${OPTION_SHORT[optionId]}.`;

/** The same as a pattern of any recorded time: one option, or any of them when none is named. */
export function boardDecidedPattern(optionId?: string): string {
  const esc = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const options = optionId ? [optionId] : Object.keys(OPTION_SHORT);
  return `(${options.map((o) => esc(boardDecided('00:00', o)).replace('00:00', '\\d\\d:\\d\\d \\S+')).join('|')})`;
}

/** The board's button beside a failed analysis or a kept choice the product did not take. */
export const TRY_AGAIN = 'Try again';

/** The second lines of the "Contest tasks" rows that do not come from a figure. */
export const TASK_SECOND_LINE = {
  nextLot: 'first to expire that may still ship',
  noReadingsYet: 'no readings yet',
  dashboardBi: 'IRIS BI, opens a sign-in page',
  dashboardPicture: 'IRIS BI, picture',
  dashboardOnAnInstall: 'On your own start it opens the IRIS BI dashboard',
  dashboardBeingBuilt: 'ready in a minute',
} as const;

/** After the product's worklist on the release banner, the role that holds the packing task. */
export const forRole = (role: string) => `, for ${role}`;

/** Beside the start order's name until the first decision or release is made in the workspace. */
export const START_HERE = 'Start here';

/** The line under a link that opens one of the product's own pages, by the account its sign-in page asks for. */
export const SIGN_IN = {
  administrator:
    "Opens the product's sign-in page: sign in as SuperUser with your installation's administrator password (the install guide says where it is).",
  viewer: "Opens the product's sign-in page: sign in as contrast_viewer (the install guide says where its password is).",
} as const;

/** The line under the dashboard's link where the workspace gives its read-only sign-in, before the password. */
export const viewerSignInWith = (userName: string) =>
  `The dashboard asks you to sign in: user ${userName}, with this password.`;

const count = (n: number) => n.toLocaleString('en-GB');

/**
 * An ingredient's name inside a sentence: without what its brackets add, in lower case ("candy canes") but for a name
 * of its own ("dark chocolate Santas").
 */
export const shortPart = (name: string) =>
  name
    .replace(/\s*\([^)]*\)\s*$/, '')
    .trim()
    .toLowerCase()
    .replace(/\bsantas?\b/g, (w) => w.charAt(0).toUpperCase() + w.slice(1));

/**
 * A quantity where the shortage view first gives one, its unit said once: "440 packs of candy canes" where the name
 * gives a count ("Candy Canes (12 ct)"), else the count and the short name.
 */
export function firstQuantity(quantity: number, partName: string): string {
  const name = shortPart(partName);
  if (!/\(\d+\s*ct\)\s*$/i.test(partName)) return `${count(quantity)} ${name}`;
  return `${count(quantity)} ${quantity === 1 ? 'pack' : 'packs'} of ${name}`;
}

/** The word for an ingredient's units where the board and "Why not?" give a count: "packs" where its name gives a count. */
export const unitsName = (partName: string) =>
  /\(\d+\s*ct\)\s*$/i.test(partName) ? 'packs' : (shortPart(partName).split(' ').pop() ?? '');

/** The last column of the shortage view's shipments table, and one shipment's own effect in it. */
export const IF_RECEIVED_ALONE = 'If received alone';
export const receivedAloneCell = (ordersGained: number, ordersLost: number) =>
  `${ordersGained === 0 ? 'no' : count(ordersGained)} more ready, ` +
  (ordersLost === 0 ? 'none become short' : `${count(ordersLost)} ${ordersLost === 1 ? 'becomes' : 'become'} short`);

/**
 * The block's sentence on the other shipments promised or expected on or before the planning date, beside the one the
 * rules ask about: the count, then the lowest and highest of their own effects (gained, lost and the net of each), or
 * the count alone where an effect of one of them is not given; nothing where there are none.
 */
export function othersDueToday(s: {
  partName: string;
  shipments: number;
  gained: [number, number] | null;
  lost: [number, number] | null;
  net: [number, number] | null;
}): string {
  if (s.shipments === 0) return '';
  const word = (n: number) => (n === 0 ? 'none' : count(n));
  const span = (low: number, high: number) => (low === high ? word(low) : `${word(low)} to ${word(high)}`);
  const name = shortPart(s.partName);
  const one = s.shipments === 1;
  const first = one
    ? `1 more shipment of ${name} was due or expected by today.`
    : `${count(s.shipments)} more shipments of ${name} were due or expected by today.`;
  if (!s.gained || !s.lost || !s.net) return first;
  const [gLow, gHigh] = s.gained;
  const ready =
    gHigh === 0 ? 'no more orders ready' : `${span(gLow, gHigh)} more ${gLow === gHigh && gHigh === 1 ? 'order' : 'orders'} ready`;
  const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');
  const [nLow, nHigh] = s.net;
  const net = nLow === nHigh ? signed(nLow) : `${signed(nLow)} to ${signed(nHigh)}`;
  const [lLow, lHigh] = s.lost;
  const cost =
    lHigh === 0
      ? 'no order that is ready now would become short'
      : lLow === lHigh && lHigh === 1
        ? '1 that is ready now would become short'
        : `${span(lLow, lHigh)} that are ready now would become short`;
  const effect = `make ${ready}, and ${cost}, net ${net}`;
  return one ? `${first} Received alone, it would ${effect}.` : `${first} Received alone, each would ${effect}: the table shows each.`;
}

/**
 * The block's effect line for the shipment the rules ask about: the orders it makes ready, the ready ones it makes
 * short and of what, why, and the net change in orders ready and baskets.
 */
export function fixEffectLine(e: {
  ordersGained: number;
  ordersLost: number;
  netOrders: number;
  netBaskets: number;
  lostByPart?: { partId: string; partName: string | null }[] | null;
}): string {
  const gain = e.ordersGained === 1 ? '1 more order becomes ready' : `${count(e.ordersGained)} more orders become ready`;
  const names = (e.lostByPart ?? []).map((p) => (p.partName ? shortPart(p.partName) : p.partId));
  const of =
    names.length === 0
      ? ''
      : names.length === 1
        ? ` of ${names[0]}`
        : names.length === 2
          ? ` of ${names[0]} and ${names[1]}`
          : ` of ${names[0]} and ${count(names.length - 1)} other ingredients`;
  // What is used up: the one ingredient named as stock (its name without the word for its pieces), else "the stock".
  const only = e.lostByPart?.length === 1 ? e.lostByPart[0].partName : null;
  const words = only ? shortPart(only).split(' ') : [];
  const stock = words.length > 0 ? `the ${words.length > 1 ? words.slice(0, -1).join(' ') : words[0]}` : 'the stock';
  const them = e.ordersLost === 1 ? 'it' : 'them';
  const why = `, because ${stock} that keeps long enough for ${them} is now used up by orders ahead of ${them} in the queue`;
  const cost =
    e.ordersLost === 0
      ? ''
      : e.ordersLost === 1
        ? `, and 1 that is ready now becomes short${of}${why}`
        : `, and ${count(e.ordersLost)} that are ready now become short${of}${why}`;
  const k = Math.abs(e.netOrders);
  const net = e.netOrders === 0 ? 'no more orders ready' : `${count(k)} ${e.netOrders > 0 ? 'more' : 'fewer'} ${k === 1 ? 'order' : 'orders'} ready`;
  return `If it is received: ${gain}${cost}. Net: ${net}, ${count(e.netBaskets)} baskets.`;
}

/** The humidity panel's sentences for a decision that failed, is being saved, or is saved. */
export const HUMIDITY = {
  analysisDidNotFinish: 'The analysis did not finish in Supply Chain Orchestrator. No decision has been made.',
  productDidNotAnswer:
    'Your decision is not confirmed in Supply Chain Orchestrator yet. Contrast keeps it; Try again checks once more.',
  saving: 'Saving the decision in Supply Chain Orchestrator.',
  inspectionTaskSent: "An inspection task was sent to Supply Chain Orchestrator's worklist.",
  /** The place an inspection is asked for where the weather route names none. */
  theWarehouse: 'the warehouse',
} as const;

/** After Inspect is pressed in the humidity panel: what was asked, at its time in the warehouse's clock, and where. */
export const askedInspect = (time: string, place: string) => `Asked ${time}: inspect the stock at ${place}.`;

/** The humidity panel's sentence once Inspect is saved and the answer names the decision task it was saved on. */
export const inspectionTaskSentOn = (decisionTaskId: string) =>
  `Saved on decision task ${decisionTaskId}, and an inspection task was sent to Supply Chain Orchestrator's worklist.`;

/** A failed decision whose task was answered in the product's worklist, in the decision area and the humidity panel. */
export const ANSWERED_IN_WORKLIST =
  "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.";
/** The same on the board's line. */
export const BOARD_ANSWERED_IN_WORKLIST = 'Answered in the worklist.';

/**
 * The first sentence of a shortage's line, on the board and in the shortage view, as a pattern of any figures: "Candy
 * canes short: 3 due now blocked." or, once none of its orders is due now, "Candy canes short: none due now; 193 orders
 * due later blocked."
 */
export const SHORT_FIRST_PATTERN = 'short: ([\\d,]+ due now|none due now; [\\d,]+ orders? due later) blocked\\.';
/** The same sentence as the board says it, with the orders due now named: "Candy canes short: 3 orders due now blocked." */
export const BOARD_SHORT_FIRST_PATTERN =
  'short: ([\\d,]+ orders? due now|none due now; [\\d,]+ orders? due later) blocked\\.';

/** The same sentence from the shortage route's figures. */
export function shortFirst(partName: string, blocked: { overdue: number; today: number; total: number }): string {
  const name = shortPart(partName);
  const start = name.charAt(0).toUpperCase() + name.slice(1);
  const due = blocked.overdue + blocked.today;
  return due === 0
    ? `${start} short: none due now; ${count(blocked.total)} ${blocked.total === 1 ? 'order' : 'orders'} due later blocked.`
    : `${start} short: ${count(due)} due now blocked.`;
}

/** The Orders region's first line about the orders due now, from the board route's figures. */
export function dueNowLine(d: { orders: number; ready: number; released: number; short: number; noLastingStock: number }): string {
  const lasting = d.noLastingStock > 0 ? `, ${count(d.noLastingStock)} whose stock expires too soon` : '';
  const short = d.short === 0 ? 'none short' : `${count(d.short)} short`;
  if (d.released === 0) return `Due now: ${count(d.ready)} of ${count(d.orders)} orders ready to pack, ${short}${lasting}.`;
  const ready = d.ready > 0 ? `, ${count(d.ready)} ready to release` : '';
  return `Due now: ${count(d.released)} of ${count(d.orders)} orders released${ready}, ${short}${lasting}.`;
}

/** The button that opens the review of today's release, with the board's count. */
export const reviewToday = (n: number) => `Review today's release (${count(n)} orders)`;
/** The review's one button that changes anything, with the count of the orders it releases. */
export const releaseThese = (orders: number) =>
  orders === 1 ? 'Release this order' : `Release these ${count(orders)} orders`;

/** The foot of the shortage view and of the evidence panel: what counts as stock in this plan. */
export const RECEIPTS_COUNT_HERE =
  "Only the quantities recorded as received here count as stock in this plan.";

/** The small print under the block's effect line. */
export const FIX_CONDITION = 'after a verified receipt with an expiry date';

// The page's dates: "Fri 11 Dec 2026" in a cell and a sentence, "Fri 11 Dec" where the year goes without saying.
const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
function named(value: string) {
  const [y, m, d] = value.slice(0, 10).split('-').map(Number);
  return { weekday: WEEKDAYS[new Date(Date.UTC(y, m - 1, d)).getUTCDay()], day: d, month: MONTHS[m - 1], year: y };
}
export const cellDate = (value: string) => {
  const n = named(value);
  return `${n.weekday} ${n.day} ${n.month} ${n.year}`;
};
export const shortDate = (value: string) => {
  const n = named(value);
  return `${n.weekday} ${n.day} ${n.month}`;
};
/** A ship date in a list: without its year in the planning date's year, with it in any other. */
export const listDate = (date: string, planningDate: string) =>
  date.slice(0, 4) === planningDate.slice(0, 4) ? shortDate(date) : cellDate(date);
const dayNumber = (value: string) => {
  const [y, m, d] = value.slice(0, 10).split('-').map(Number);
  return Date.UTC(y, m - 1, d) / 86_400_000;
};

/** How many pieces a unit holds where the name gives a count ("Candy Canes (12 ct)": 12), else null. */
export const packSize = (partName: string): number | null => {
  const m = /\((\d+)\s*ct\)\s*$/i.exec(partName);
  return m ? Number(m[1]) : null;
};
/** A quantity with its unit, as every sentence of the receipt says it: "117 packs of candy canes". */
export const quantityWithUnit = firstQuantity;
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const ordersOf = (n: number) => `${count(n)} ${n === 1 ? 'order' : 'orders'}`;
const listed = (names: string[]) =>
  names.length <= 1 ? (names[0] ?? '') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;

// The dock receipt: the table's button, the dialog, the preview, and what the shortage view says once it is recorded.
// The shapes below are the parts of the description's answers (getShipment, previewReceipt, recordReceipt) the words
// are made from.
export interface ReceiptGuide {
  stockLots: number;
  stockExpiredLots: number;
  stockEarliestExpiry: string | null;
  stockLatestExpiry: string | null;
  dueNowFrom: string;
  everyOrderFrom: string | null;
  waitingOrders: number;
  waitingDueNow: number;
}
export interface PreviewLine {
  partId: string;
  partName: string;
  quantity: number;
  expiryDate: string;
  waitingOrders: number;
  waitingDueNow: number;
  suitedOrders: number;
  suitedDueNow: number;
  gainedUsingLot: number;
  earliestBoundary: string | null;
  expiredOnArrival: boolean;
}
export interface OrderRef {
  orderId: string;
  position: number;
  customerName: string;
  committedShipDate: string;
  dueGroup: string;
  remainingBaskets: number;
  shortOf: { partId: string; partName: string }[];
}
export interface OrderList {
  total: number;
  more: number;
  orders: OrderRef[];
}
export interface ReceiptChange {
  ordersGained: number;
  basketsGained: number;
  ordersLost: number;
  basketsLost: number;
  netOrders: number;
  netBaskets: number;
  gainedDueNow: number;
  lostByDueGroup: { overdue: number; today: number; next_7_days: number; later: number };
  lostByPart: { partId: string; partName: string | null; orders: number; baskets: number }[];
  otherChanges: { shortToNoLastingStock: number; noLastingStockToShort: number };
  gained: OrderList;
  lost: OrderList;
  after: { dueNow: { orders: number; ready: number; released: number; short: number; noLastingStock: number } };
  shortages: {
    continuing: { partId: string; partName: string; ordersBlocked: number; dueNowBlocked: number }[];
    opened: { partId: string; partName: string; ordersBlocked: number; dueNowBlocked: number }[];
    closed: { partId: string; partName: string }[];
  };
}
export interface ReceiptPreview {
  basis: { planId: string };
  lines: PreviewLine[];
  change: ReceiptChange;
  conditionalEffect: { computed: boolean; ordersGained: number | null; ordersLost: number | null; basketsGained: number | null; basketsLost: number | null } | null;
}
export interface ReceiptView {
  receiptId: string;
  supplierName: string;
  receivedDate: string;
  recordedAt: string;
  label: string | null;
  lines: { lotId: string; partId: string; partName: string; quantity: number; expiryDate: string }[];
}

export const RECORD_RECEIPT = 'Record receipt';
export const RECORD_ANYWAY = 'Record anyway';
/** The column of the receipt's buttons, named for a screen reader only. */
export const RECEIPT_COLUMN = 'Receipt';
export const recordReceiptLabel = (supplierName: string, quantity: string) => `Record receipt: ${supplierName}, ${quantity}`;
export const SEE_WHAT_THIS_CHANGES = 'See what this changes';
export const EXPIRY_DAY = 'Expiry date: day';
export const EXPIRY_MONTH = 'Expiry date: month';
export const EXPIRY_YEAR = 'Expiry date: year';
export const RECEIVED_HERE = 'Received in this workspace';
export const READ_ONLY_RECEIPTS = 'Receipts are recorded in your own demo workspace.';
export const REVIEW_AGAIN_RECEIPT = 'Review again: a receipt was recorded';

export function dialogTitle(supplierName: string, lines: { partName: string; quantity: number }[], eta: string): string {
  const what = lines.length === 1 ? quantityWithUnit(lines[0].quantity, lines[0].partName) : `${count(lines.length)} ingredients`;
  return `Record a receipt: ${supplierName}, ${what}, expected ${shortDate(eta)}`;
}
export const shipmentLine = (shipmentId: string) => `shipment ${shipmentId.slice(0, 8)}`;
export const receivedOn = (planningDate: string) => `Received ${cellDate(planningDate)}, the planning date.`;
export function lineName(partName: string): string {
  const size = packSize(partName);
  return size === null ? cap(shortPart(partName)) : `${cap(shortPart(partName))} (${size} ct packs)`;
}
export const readsAs = (date: string) => `Reads: ${cellDate(date)}`;

/**
 * What a line's expiry date is printed on, as the sentences name it: the packs where the ingredient comes in packs,
 * else the ingredient itself, with the verb's form that agrees with it.
 */
function goodsOf(partName: string) {
  const noun = packSize(partName) !== null ? 'packs' : shortPart(partName);
  const plural = /[^s]s$/.test(noun.split(' ').pop() ?? '');
  const verb = (many: string, one: string) => (plural ? many : one);
  return { noun, verb, these: plural ? 'these' : 'this', them: plural ? 'them' : 'it' };
}

/** The guide under a line's expiry date: facts of the data and the rules, never a suggested date. */
export function guideLines(partName: string, g: ReceiptGuide, planningDate: string): string[] {
  const name = shortPart(partName);
  const goods = goodsOf(partName);
  const units = `${goods.noun} that ${goods.verb('keep', 'keeps')}`;
  const expire = /[^s]s$/.test(name.split(' ').pop() ?? '') ? 'expire' : 'expires';
  const expired = g.stockExpiredLots === 0 ? '' : `, and ${count(g.stockExpiredLots)} ${g.stockExpiredLots === 1 ? 'lot' : 'lots'} already expired`;
  let stock: string;
  if (g.stockLots === 0 || !g.stockEarliestExpiry || !g.stockLatestExpiry) stock = `No ${name} in stock in date${expired}.`;
  else if (g.stockEarliestExpiry === g.stockLatestExpiry)
    stock = `${cap(name)} in stock ${expire} on ${cellDate(g.stockEarliestExpiry)} (${count(g.stockLots)} ${g.stockLots === 1 ? 'lot' : 'lots'})${expired}.`;
  else stock = `${cap(name)} in stock ${expire} from ${cellDate(g.stockEarliestExpiry)} to ${cellDate(g.stockLatestExpiry)} (${count(g.stockLots)} lots)${expired}.`;
  let waiting: string;
  if (g.waitingOrders === 0) waiting = `No order is waiting for ${name}.`;
  else {
    const every = g.everyOrderFrom
      ? g.waitingOrders === 1
        ? `the 1 order waiting for ${name}, until ${cellDate(g.everyOrderFrom)}`
        : `all ${count(g.waitingOrders)} orders waiting for ${name}, until ${cellDate(g.everyOrderFrom)}`
      : null;
    if (g.waitingDueNow === 0) waiting = every ? `No order due now is waiting for ${name}; ${every}.` : `No order due now is waiting for ${name}.`;
    else {
      const due =
        g.waitingDueNow === 1
          ? `The 1 order due now needs ${units} until at least ${cellDate(g.dueNowFrom)}`
          : `The ${count(g.waitingDueNow)} orders due now need ${units} until at least ${cellDate(g.dueNowFrom)}`;
      waiting = every ? `${due}; ${every}.` : `${due}.`;
    }
  }
  const days = dayNumber(g.dueNowFrom) - dayNumber(planningDate);
  return [
    stock,
    waiting,
    `A lot can go in an order only if it keeps until at least ${count(days)} days after the order's ship date.`,
    `If the ${goods.noun} ${goods.verb('carry', 'carries')} different dates, enter the earliest.`,
  ];
}

/** What one line's date suits, always the preview's first sentence for that line. */
export function suitSentence(l: PreviewLine, planningDate: string): string {
  const name = shortPart(l.partName);
  const g = goodsOf(l.partName);
  const units = `${g.noun} that ${g.verb('keep', 'keeps')}`;
  if (l.expiredOnArrival)
    return `${cap(g.these)} ${g.noun} expired before ${cellDate(planningDate)}, the planning date: no order can use ${g.them}.`;
  if (l.waitingOrders === 0) return `No order is waiting for ${name}.`;
  const head = `${cap(g.noun)} expiring ${cellDate(l.expiryDate)} ${g.verb('keep', 'keeps')} long enough`;
  const w = l.waitingOrders;
  const s = l.suitedOrders;
  if (s >= w) return w === 1 ? `${head} for the 1 order waiting for ${name}.` : `${head} for all ${count(w)} orders waiting for ${name}.`;
  if (s === 0)
    return `${head} for none of the ${ordersOf(w)} waiting for ${name}${l.earliestBoundary ? `: the earliest needs ${units} until ${cellDate(l.earliestBoundary)}` : ''}.`;
  if (l.waitingDueNow > 0 && s === l.waitingDueNow && l.suitedDueNow === l.waitingDueNow)
    return `${head} only for the ${count(s)} waiting ${s === 1 ? 'order' : 'orders'} due now; the other ${count(w - s)} ship later and need ${units} longer.`;
  const due =
    l.waitingDueNow === 0
      ? ''
      : l.suitedDueNow === l.waitingDueNow
        ? `, the ${count(l.suitedDueNow)} due now among them`
        : l.suitedDueNow === 0
          ? `, none of the ${count(l.waitingDueNow)} due now among them`
          : `, ${count(l.suitedDueNow)} of the ${count(l.waitingDueNow)} due now among them`;
  return `${head} for ${count(s)} of the ${ordersOf(w)} waiting for ${name}${due}; the other ${count(w - s)} need ${units} longer.`;
}

const whatOf = (p: ReceiptPreview) =>
  p.lines.length === 1 ? `the ${quantityWithUnit(p.lines[0].quantity, p.lines[0].partName)}` : `the shipment's ${count(p.lines.length)} lines`;

/** The gain, the orders due now named first where there are three or fewer. Null when nothing is gained. */
export function gainSentence(p: ReceiptPreview): string | null {
  const c = p.change;
  if (c.ordersGained === 0) return null;
  const verb = p.lines.length === 1 && p.lines[0].quantity === 1 ? 'makes' : 'make';
  const head = `Received with ${p.lines.length === 1 ? 'this date' : 'these dates'}, ${whatOf(p)} ${verb} ${c.ordersGained === 1 ? '1 more order' : `${count(c.ordersGained)} more orders`} ready`;
  const dueNow = c.gainedDueNow;
  const later = c.ordersGained - dueNow;
  const names = dueNow > 0 && dueNow <= 3 && c.gained.orders.length >= dueNow ? listed(c.gained.orders.slice(0, dueNow).map((o) => o.customerName)) : null;
  if (dueNow === 0) return `${head}, all due later.`;
  if (later === 0) return names ? `${head}, all due now: ${names}.` : `${head}, all due now.`;
  return names
    ? `${head}: the ${count(dueNow)} due now first, ${names}, then ${count(later)} due later.`
    : `${head}: the ${count(dueNow)} due now first, then ${count(later)} due later.`;
}

/** After the gain, the orders that cannot use the new lot but become ready because orders ahead take it. */
export function cannotUseSentence(p: ReceiptPreview): string | null {
  if (p.lines.length !== 1) return null;
  const [l] = p.lines;
  const c = p.change;
  if (l.gainedUsingLot >= c.ordersGained || l.suitedOrders >= l.waitingOrders) return null;
  const g = goodsOf(l.partName);
  const these = `${g.these} ${g.noun}`;
  const other = c.ordersGained - l.gainedUsingLot;
  return other === 1
    ? `The other 1 cannot use ${these}: it becomes ready because orders ahead of it take ${these}, which ${g.verb('expire', 'expires')} first, and leave the stock that keeps longer for it.`
    : `The other ${count(other)} cannot use ${these}: they become ready because orders ahead of them take ${these}, which ${g.verb('expire', 'expires')} first, and leave the stock that keeps longer for them.`;
}

export const NOTHING_CHANGES = 'No order becomes ready, and none becomes short.';
export const NONE_BECOMES_SHORT = 'Every order that is ready now stays ready.';

const shortOfNames = (named: { partId: string; partName: string | null }[] | null | undefined) => {
  const names = (named ?? []).map((p) => (p.partName ? shortPart(p.partName) : p.partId));
  if (names.length === 0) return '';
  if (names.length === 1) return ` of ${names[0]}`;
  if (names.length === 2) return ` of ${names[0]} and ${names[1]}`;
  return ` of ${names[0]} and ${count(names.length - 1)} other ingredients`;
};
const stockName = (partName: string) => {
  const words = shortPart(partName).split(' ');
  return words.length > 1 ? words.slice(0, -1).join(' ') : words[0];
};
const netReady = (n: number) => {
  if (n === 0) return 'no more orders ready';
  const k = Math.abs(n);
  return `${count(k)} ${n > 0 ? 'more' : 'fewer'} ${k === 1 ? 'order' : 'orders'} ready`;
};

/** The cost, with why it falls where it does; or that none becomes short. */
export function costSentence(c: ReceiptChange): string {
  if (c.ordersLost === 0) return NONE_BECOMES_SHORT;
  const named = c.lostByPart;
  const stock = named.length === 1 && named[0].partName ? `the ${stockName(named[0].partName)}` : 'the stock';
  const one = c.ordersLost === 1;
  const them = one ? 'it' : 'them';
  const dueNow = c.lostByDueGroup.overdue + c.lostByDueGroup.today;
  const due = dueNow === 0 ? (one ? 'due later' : 'all due later') : `${count(dueNow)} due now`;
  const head = one ? `1 that is ready now becomes short${shortOfNames(named)}` : `${count(c.ordersLost)} that are ready now become short${shortOfNames(named)}`;
  return `${head}, ${due}, because ${stock} that keeps long enough for ${them} is now used up by orders ahead of ${them} in the queue. Net: ${netReady(c.netOrders)}, ${count(c.netBaskets)} baskets.`;
}

/** Orders that move between short and "stock expires too soon". */
export function movesSentences(p: ReceiptPreview): string[] {
  const o = p.change.otherChanges;
  const out: string[] = [];
  if (o.shortToNoLastingStock > 0) {
    const n = o.shortToNoLastingStock;
    const head = `${ordersOf(n)} that ${n === 1 ? 'is' : 'are'} short now would read "Stock expires too soon" instead`;
    const only = p.lines.length === 1 && p.lines[0].suitedOrders === 0 && p.change.ordersGained === 0;
    out.push(
      only
        ? `${head}: the only ${shortPart(p.lines[0].partName)} not yet reserved would be ${goodsOf(p.lines[0].partName).these} ${goodsOf(p.lines[0].partName).noun}, which ${goodsOf(p.lines[0].partName).verb('do', 'does')} not keep long enough for ${n === 1 ? 'it' : 'them'}.`
        : `${head}.`,
    );
  }
  if (o.noLastingStockToShort > 0) out.push(`${ordersOf(o.noLastingStockToShort)} whose stock expires too soon now would be short instead.`);
  return out;
}

const theShortage = (partName: string) => {
  const words = shortPart(partName).split(' ');
  return words.length === 2 && words[1].endsWith('s') ? `the ${words[0]}-${words[1].slice(0, -1)} shortage` : `the shortage of ${words.join(' ')}`;
};

/** The shortages the receipt would close or open, each named. */
export function shortageSentences(p: ReceiptPreview): string[] {
  const c = p.change;
  const out: string[] = [];
  const nonePacked = c.ordersGained === 0 && c.otherChanges.shortToNoLastingStock > 0;
  for (const x of c.shortages.closed) out.push(`${cap(theShortage(x.partName))} would close${nonePacked ? ', but none of these orders could be packed' : ''}.`);
  for (const x of c.shortages.opened) {
    const lost = c.lostByPart.find((l) => l.partId === x.partId)?.orders ?? 0;
    const others = x.ordersBlocked - lost;
    const due = x.dueNowBlocked === 0 ? 'none due now' : `${count(x.dueNowBlocked)} due now`;
    const name = cap(shortPart(x.partName));
    out.push(
      others > 0
        ? `${name}: ${ordersOf(others)} that cannot be packed yet for other reasons would also find them taken by orders ahead, so a new shortage opens, ${due}.`
        : `${name}: a new shortage opens, ${due}.`,
    );
  }
  return out;
}

/** Only when the table's figure differs from the preview's: nothing is said when they are equal. */
export function comparisonSentence(p: ReceiptPreview): string | null {
  const e = p.conditionalEffect;
  const c = p.change;
  if (!e || !e.computed) return null;
  if (e.ordersGained === c.ordersGained && e.ordersLost === c.ordersLost && e.basketsGained === c.basketsGained && e.basketsLost === c.basketsLost) return null;
  return `The table's figure assumed packs that keep long enough for every order. This one uses the ${p.lines.length === 1 ? 'date' : 'dates'} you entered.`;
}

/** Every sentence of a preview, in its order; the folded lists and the comparison apart. */
export function previewSentences(p: ReceiptPreview, planningDate: string): string[] {
  const c = p.change;
  const out = p.lines.map((l) => suitSentence(l, planningDate));
  const moves = movesSentences(p);
  let shortages = shortageSentences(p);
  if (c.ordersGained === 0 && c.ordersLost === 0) {
    if (moves.length === 0 && shortages.length === 0) out.push(NOTHING_CHANGES);
  } else {
    const gain = gainSentence(p);
    if (gain) out.push(gain);
    const cannot = cannotUseSentence(p);
    if (cannot) out.push(cannot);
    const apart = noneShortButOpens(c);
    out.push(...(apart ?? [costSentence(c)]));
    if (apart) shortages = shortages.slice(0, c.shortages.closed.length);
  }
  return [...out, ...moves, ...shortages];
}
export const recordLabel = (p: ReceiptPreview) => (p.change.ordersGained === 0 ? RECORD_ANYWAY : RECORD_RECEIPT);
export const gainedListLabel = (n: number) => `${ordersOf(n)} made ready`;
export const lostListLabel = (n: number) => `${ordersOf(n)} made short`;

/**
 * The confirmation at the top of the shortage view, with the time it was recorded as a pattern, its zone's short name
 * after it; the receipt's and the plan's ids are behind "Details" under it.
 */
export function recordedLinePattern(receipt: ReceiptView, c: ReceiptChange, writes?: boolean): RegExp {
  const esc = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const what =
    receipt.lines.length === 1
      ? `${quantityWithUnit(receipt.lines[0].quantity, receipt.lines[0].partName)}, expiring ${cellDate(receipt.lines[0].expiryDate)}`
      : `the shipment's ${count(receipt.lines.length)} lines`;
  const gained = c.ordersGained === 0 ? 'no more orders ready' : `${count(c.ordersGained)} more ${c.ordersGained === 1 ? 'order' : 'orders'} ready`;
  const lost =
    c.ordersLost === 0
      ? 'and no order that was ready became short'
      : c.ordersLost === 1
        ? 'and 1 that was ready became short'
        : `and ${count(c.ordersLost)} that were ready became short`;
  const [before, after] = ['Recorded at ', `: ${what}. The plan was made again: ${gained}, ${lost}. `];
  // The last sentence follows the record's answer (productWrite.writes): the receipt stays in this workspace's plan, or
  // Contrast adds its lines to the product's inventory. Not told which, either one.
  const here =
    'Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes.';
  const adding = `${RECEIPT_IN_PRODUCT.adding}${receipt.lines.length === 1 ? 'a lot' : 'lots'}.`;
  const last = writes === undefined ? `(?:${esc(here)}|${esc(adding)})` : esc(writes ? adding : here);
  return new RegExp(`^${esc(before)}\\d\\d:\\d\\d \\S+${esc(after)}${last}$`);
}

/** One line under "Received in this workspace"; the receipt's id is behind "Details" under the list. */
export function receivedLine(receipt: ReceiptView, line: ReceiptView['lines'][number]): string {
  const label = receipt.label ? ` (${receipt.label})` : '';
  return `${receipt.supplierName}, ${quantityWithUnit(line.quantity, line.partName)}, expiring ${cellDate(line.expiryDate)}, received ${cellDate(receipt.receivedDate)}${label}`;
}

/** Beside "Review again: a receipt was recorded", the decision in force before it, at any recorded time. */
export const decidedBeforeReceiptPattern = (optionId: string) =>
  new RegExp(`^Decided \\d\\d:\\d\\d \\S+, before the receipt: ${OPTION_SHORT[optionId] ?? optionId}\\.$`);

// The list of the orders a fix costs, opened from its count in the block's effect line.
export const lostListHeading = (named: { partId: string; partName: string | null }[] | null | undefined) =>
  `Ready now; short${shortOfNames(named)} if this shipment is received`;
export const SHOW_ON_BOARD = 'Show on the board';
export const showOnBoardName = (customerName: string, position: number) => `${SHOW_ON_BOARD}: ${customerName}, position ${count(position)}`;
export const orderListRow = (o: { customerName: string; position: number; remainingBaskets: number }, ships: string) =>
  `${o.customerName} · position ${count(o.position)} · ships ${ships} · ${count(o.remainingBaskets)} ${o.remainingBaskets === 1 ? 'basket' : 'baskets'}`;
export const andMoreOrders = (n: number, allDueLater: boolean) => `and ${count(n)} more${allDueLater ? ', all due later' : ''}`;

// The product's own record, opened beside "In Supply Chain Orchestrator".
export const RECORD = {
  show: "Show the product's record",
  readAgain: 'Read again',
  close: 'Close',
  readOnly: 'Read only. Decisions are made on this page; Contrast records them on this task.',
  heading: 'The issue as Supply Chain Orchestrator holds it',
  rows: { issue: 'Issue', analysis: 'Analysis', options: 'Options', task: 'Decision task', action: 'Action taken' },
} as const;

/** Every sentence above that the page's script must hold word for word. */
export const PAGE_SENTENCES: string[] = [
  ...Object.values(BOARD_TAIL),
  OPEN_TO_ANALYSE,
  ...Object.values(OPTION_SHORT),
  TRY_AGAIN,
  ...Object.values(TASK_SECOND_LINE),
  ', for ',
  START_HERE,
  ...Object.values(SIGN_IN),
  IF_RECEIVED_ALONE,
  ' more ready, ',
  '1 more shipment of ',
  ' was due or expected by today.',
  ' more shipments of ',
  ' were due or expected by today.',
  'Received alone, it would ',
  'Received alone, each would ',
  ': the table shows each.',
  ' that keeps long enough for ',
  ' is now used up by orders ahead of ',
  ...Object.values(HUMIDITY),
  'Asked ',
  ': inspect the stock at ',
  ANSWERED_IN_WORKLIST,
  BOARD_ANSWERED_IN_WORKLIST,
  'Due now: ',
  ' ready to release',
  'none short',
  ' due later blocked.',
  ' short: none due now; ',
  "Review today's release (",
  'Release these ',
  'Release this order',
  RECEIPTS_COUNT_HERE,
  FIX_CONDITION,
  RECORD_RECEIPT,
  RECORD_ANYWAY,
  RECEIPT_COLUMN,
  'Record receipt: ',
  SEE_WHAT_THIS_CHANGES,
  EXPIRY_DAY,
  EXPIRY_MONTH,
  EXPIRY_YEAR,
  RECEIVED_HERE,
  READ_ONLY_RECEIPTS,
  REVIEW_AGAIN_RECEIPT,
  'Record a receipt: ',
  ', the planning date.',
  ' ct packs)',
  'Reads: ',
  ' in stock in date',
  ' orders due now need ',
  ' until at least ',
  ' days after the order',
  ' different dates, enter the earliest.',
  ' long enough for ',
  ' orders waiting for ',
  'Received with ',
  ' due now first, ',
  ' due later.',
  ' cannot use ',
  NOTHING_CHANGES,
  NONE_BECOMES_SHORT,
  ' that are ready now become short',
  ' that cannot be packed yet for other reasons would also find them taken by orders ahead, so a new shortage opens, ',
  ' made ready',
  ' made short',
  'Recorded at ',
  'Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes.',
  ', before the receipt: ',
  'Ready now; short',
  ' if this shipment is received',
  SHOW_ON_BOARD,
  ' basket',
  RECORD.show,
  RECORD.readAgain,
  RECORD.readOnly,
  RECORD.heading,
  ...Object.values(RECORD.rows),
  ' still short',
  'No orders left',
  ', none blocked.',
  ' shortages are for later dates.',
  ' shortage is for later dates.',
  "Today's release is done; ",
  ' decisions for later dates stay open.',
  ' decision for later dates stays open.',
  'Separately, ',
  ' orders already waiting',
  ' order already waiting',
  ' would also lack ',
  ': a new shortage opens, ',
  ', net ',
  'Copy a message for the dock',
  'Copy a message for the supplier',
  'Copied. Contrast sends nothing: paste it into your own message.',
  'Choose an option above.',
  'This records your choice in Supply Chain Orchestrator. A decision cannot be taken back.',
  'What to do first:',
  ' due now among them',
  'Each as if received alone, assuming the packs keep long enough for every order; recording a receipt asks their expiry date.',
  'Ask the dock about ',
  'Chase the supplier about ',
  "today's ",
  'the late ',
  ' ready, ',
  "'s orders and their lots.",
];

/**
 * The box of the orders due now after a release: its figure, and its caption of what is still open ("3 still short",
 * then the open baskets), or "No orders left" once every order is released.
 */
export function releasedBox(d: { orders: number; ready: number; released: number; short: number; noLastingStock: number }): {
  figure: string;
  caption: RegExp;
} {
  const states = [
    d.ready > 0 ? `${count(d.ready)} ready` : null,
    d.short > 0 ? `${count(d.short)} still short` : null,
    d.noLastingStock > 0 ? `${count(d.noLastingStock)} whose stock expires too soon` : null,
  ].filter((x): x is string => x !== null);
  const esc = (t: string) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return {
    figure: `${count(d.released)} released`,
    caption: d.released === d.orders ? /^No orders left$/ : new RegExp(`^${esc(states.join(' · '))} · [\\d,]+ open baskets?$`),
  };
}

/**
 * The headline once nothing due now is blocked, from the board route's figures and the shortage route's open items on
 * the same plan: today's count, then the shortages for later dates, or at the route's end the decisions that stay open.
 * Null where the plain line stands (an order due now blocked, or no shortage open).
 */
export function dueNowCalmLine(
  d: { orders: number; ready: number; released: number; short: number; noLastingStock: number },
  shortages: { state: string; figures: { blockedOrders: { overdue: number; today: number } } }[],
): string | null {
  const open = shortages.filter((s) => s.state !== 'resolved');
  if (d.short > 0 || d.noLastingStock > 0 || open.length === 0 || d.orders === 0) return null;
  if (open.some((s) => s.figures.blockedOrders.overdue + s.figures.blockedOrders.today > 0)) return null;
  const decisions = open.filter((s) => s.state === 'decision_required').length;
  if (d.released === d.orders && decisions > 0)
    return `Due now: ${count(d.released)} of ${count(d.orders)} orders released. Today's release is done; ${
      decisions === 1 ? '1 decision for later dates stays open.' : `${count(decisions)} decisions for later dates stay open.`
    }`;
  const today =
    d.released === 0
      ? `${count(d.ready)} of ${count(d.orders)} orders ready to pack`
      : `${count(d.released)} of ${count(d.orders)} orders released${d.ready > 0 ? `, ${count(d.ready)} ready to release` : ''}`;
  return `Due now: ${today}, none blocked. ${open.length === 1 ? '1 shortage is' : `${count(open.length)} shortages are`} for later dates.`;
}

/** The headline as the page shows it: the calm form where it applies, else the plain one. */
export const headlineLine = (
  d: { orders: number; ready: number; released: number; short: number; noLastingStock: number },
  shortages: { state: string; figures: { blockedOrders: { overdue: number; today: number } } }[],
): string => dueNowCalmLine(d, shortages) ?? dueNowLine(d);

/**
 * Where no ready order becomes short but the receipt opens one shortage of another ingredient for orders not ready
 * now, the page says the two apart, in two sentences with different subjects; null otherwise.
 */
export function noneShortButOpens(c: ReceiptChange): [string, string] | null {
  if (c.ordersLost !== 0 || c.shortages.opened.length !== 1) return null;
  const [x] = c.shortages.opened;
  if (x.ordersBlocked <= 0) return null;
  const due = x.dueNowBlocked === 0 ? 'none due now' : `${count(x.dueNowBlocked)} due now`;
  const waiting = x.ordersBlocked === 1 ? '1 order already waiting' : `${count(x.ordersBlocked)} orders already waiting`;
  return [NONE_BECOMES_SHORT, `Separately, ${waiting} would also lack ${shortPart(x.partName)}: a new shortage opens, ${due}.`];
}

/** The message the shortage view copies for the call "Ask the dock" or "Chase the supplier" leaves to the reader. */
export const DOCK_BRIEF = {
  copyForDock: 'Copy a message for the dock',
  copyForSupplier: 'Copy a message for the supplier',
  copied: 'Copied. Contrast sends nothing: paste it into your own message.',
} as const;

/**
 * The message itself, from the shortage's answer and the workspace's rules: the shipment by its id's first eight
 * characters, the purchase orders its lines belong to (each once, by its first eight characters, or whole where another
 * named beside it shares them), what it carries of the short ingredient, its dates, and, where orders due now are stopped, the date its
 * units must last to (or past, where the last day does not count) with the shelf-life rule named.
 */
export function dockBrief(b: {
  optionId: 'ask_dock' | 'chase_supplier';
  shipmentId: string;
  purchaseOrders: string[];
  supplierName: string;
  quantity: number;
  partName: string;
  committed: string;
  eta: string;
  pastCommitted: boolean;
  shelfLife: { days: number; lastDay: 'counts' | 'too_soon'; keepTo: string } | null;
}): string {
  const ids = b.purchaseOrders;
  const names = ids.map((id) => (ids.some((o) => o !== id && o.slice(0, 8) === id.slice(0, 8)) ? id : id.slice(0, 8)));
  const orders =
    names.length === 0
      ? ''
      : ` (${names.length === 1 ? 'purchase order' : 'purchase orders'} ${
          names.length === 1 ? names[0] : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`
        })`;
  const what = `shipment ${b.shipmentId.slice(0, 8)}${orders} from ${b.supplierName}`;
  const What = what.charAt(0).toUpperCase() + what.slice(1);
  const carries = firstQuantity(b.quantity, b.partName);
  const units = unitsName(b.partName);
  const lines =
    b.optionId === 'ask_dock'
      ? [
          `Has ${what} arrived? It carries ${carries}, expected ${cellDate(b.eta)} and promised by ${cellDate(b.committed)}.`,
          `If it is in, please check it and tell me the expiry date on the ${units}.`,
        ]
      : b.pastCommitted
        ? [`${What}, ${carries}, was promised for ${cellDate(b.committed)} and has not been received.`, 'When will it arrive?']
        : [`${What}, ${carries}, is promised for ${cellDate(b.committed)}.`, 'Can you confirm it will arrive by then?'];
  if (b.shelfLife) {
    const s = b.shelfLife;
    const last = s.lastDay === 'too_soon' ? `last past ${cellDate(s.keepTo)}` : `last to ${cellDate(s.keepTo)} or later`;
    lines.push(
      `To ship with today's orders the ${units} must ${last} (shelf life ${s.days} days, last day ${s.lastDay === 'too_soon' ? 'does not count' : 'counts'}).`,
    );
  }
  return lines.join(' ');
}

/** The humidity decision while it is open: the cards are the choice, and one button under them decides. */
export const HUMIDITY_DECIDE = {
  chooseAnOption: 'Choose an option above.',
  note: 'This records your choice in Supply Chain Orchestrator. A decision cannot be taken back. This is practice: Reset this workspace puts everything back.',
  decideAs: (name: string) => `Decide: ${name.charAt(0).toLowerCase()}${name.slice(1)}`,
} as const;

/** The option cards' two fixed lines, and the words of holding the orders, as the shortage view writes them. */
export const OPTION_CARD = {
  gains: 'Gains:',
  costs: 'Costs:',
  ifReceived: 'if received, ',
  holdGains: 'none (the plan stays as it is).',
  noReadyLost: 'no ready order lost.',
} as const;
PAGE_SENTENCES.push(...Object.values(OPTION_CARD));

/**
 * The board's line under the headline where it would say "Decision needed.": the action the rules put first, short, with
 * the shipment it names ("Ask the dock about today's 117 packs."), or the option's own sentence where it names none.
 */
export const BOARD_ACTION = {
  askDockAbout: (shipment: string) => `Ask the dock about ${shipment}.`,
  chaseSupplierAbout: (shipment: string) => `Chase the supplier about ${shipment}.`,
  today: (what: string) => `today's ${what}`,
  late: (what: string) => `the late ${what}`,
} as const;

/**
 * The grey line under it: each delivery whose effect is worked out, with gained, orders lost from ready and net, by
 * quantity alone ("today's 117", "late 440"); where two are, the recommended one (or the decision in force) first.
 */
export const TWO_DELIVERIES = {
  recommended: 'Recommended',
  yourDecision: 'Your decision',
  today: (n: string) => `today's ${n}`,
  late: (n: string) => `late ${n}`,
  effect: (gained: string, lost: number, net: string) =>
    `${gained} ready, ${lost === 0 ? 'none lost' : `${count(lost)} lost`}, net ${net}`,
} as const;

// The header's quiet line and the first screen's controls: the folded dashboard sign-in and the tour hint's cross.
export const FIRST_SCREEN_CONTROLS = {
  showSignIn: 'Show the sign-in',
  hideSignIn: 'Hide the sign-in',
  hideTourHint: 'Hide the tour hint',
} as const;
PAGE_SENTENCES.push(...Object.values(FIRST_SCREEN_CONTROLS));

// The board's grey line, its due boxes and the suppliers' lines.
PAGE_SENTENCES.push('none lost');
PAGE_SENTENCES.push(' after the date it promised, ', ' after the date we asked for.');
PAGE_SENTENCES.push(' after its promise ', ' after our date');

// The shortage view after an act settles, and the identifiers behind "Details".
/**
 * Under a decision's own sentence: that it is kept, and that it frees no order by itself; the orders due now first,
 * then how many orders wait for the part on all dates, or the orders due later where none is due now.
 */
export function decisionSaved(
  blocked: { overdue: number; today: number; total: number },
  partName: string,
): string {
  const saved = 'Your decision is saved.';
  if (blocked.total <= 0) return saved;
  const due = blocked.overdue + blocked.today;
  const until = 'short at least until packs are recorded';
  if (due <= 0)
    return `${saved} ${blocked.total === 1 ? 'The order due later stays' : `The ${count(blocked.total)} orders due later stay`} ${until}.`;
  const all =
    blocked.total > due ? ` (${count(blocked.total)} orders wait for ${shortPart(partName)} on all dates)` : '';
  return `${saved} ${due === 1 ? 'The order due now stays' : `The ${count(due)} orders due now stay`} ${until}${all}.`;
}
/** The state line after a receipt recorded here leaves the shortage for later orders only. */
export const stillShortLater = (partName: string, later: number) =>
  `${shortPart(partName).replace(/^./, (c) => c.toUpperCase())}: still short for ${count(later)} later ${later === 1 ? 'order' : 'orders'}.`;
/** The shortage view's heading after a receipt recorded here leaves no order due now short. */
export const noneShortDueNowHeading = (partName: string) =>
  `${shortPart(partName).replace(/^./, (c) => c.toUpperCase())}: none short due now`;
/** What "Details" holds under a sentence, one line per identifier. */
export const AFTER_DETAILS = {
  word: 'Details',
  issue: (uid: string) => `Issue ${uid}, closed in Supply Chain Orchestrator`,
  receipt: (receiptId: string) => `Receipt: ${receiptId}`,
  plan: (planId: string) => `Plan: ${planId}`,
  release: (releaseId: string) => `Release: ${releaseId}`,
} as const;
/** The expiry every effect of an undelivered shipment assumes, said where its figure stands. */
export const EXPIRY_ASSUMED = 'assuming they keep long enough for every order; recording the receipt asks their expiry date.';
PAGE_SENTENCES.push(
  'Your decision is saved.',
  ' orders due now stay',
  ' order due now stays',
  ' orders due later stay',
  ' order due later stays',
  'short at least until packs are recorded',
  ' on all dates)',
  ': still short for ',
  ': none short due now',
  ', closed in Supply Chain Orchestrator',
  EXPIRY_ASSUMED,
);

// The first screen's words: the grey line under the shortage in words, the wait for the action, the fold's range, the
// line on the Orders card and the dashboard's row where the workspace names its user.
export const FIRST_LINES = {
  today: (what: string) => `Today's ${what}`,
  late: (what: string) => `The late ${what}`,
  expected: (what: string, day: string) => `The ${what} expected ${day}`,
  frees: (quantity: number, gained: number, withNoun: boolean) => {
    const verb = quantity === 1 ? 'frees' : 'free';
    if (gained === 0) return `${verb} no orders`;
    return withNoun ? `${verb} ${count(gained)} ${gained === 1 ? 'order' : 'orders'}` : `${verb} ${count(gained)}`;
  },
  lost: (n: number, short: boolean) =>
    n === 0 ? 'none lost' : short ? `lose ${count(n)} ready` : `but lose ${count(n)} ready ${n === 1 ? 'order' : 'orders'}`,
  readingAction: 'Reading the recommended action...',
  readingActionTitle: 'The recommended action is being read. It appears here next.',
  foldRange: (first: number, last: number, n: number) =>
    `Positions ${count(first)} to ${count(last)}: ${count(n)} ready ${n === 1 ? 'order' : 'orders'}`,
  dashboardSignInAs: (userName: string) => `IRIS BI dashboards · sign in as ${userName}`,
} as const;
PAGE_SENTENCES.push(
  FIRST_LINES.readingAction,
  FIRST_LINES.readingActionTitle,
  "Today's ",
  'The late ',
  'but lose ',
  ' due now blocked.',
  'Positions ',
  'Calculated ',
  'IRIS BI dashboards',
);

// The boundary under the tiles, the packs control's note, "Why not?" said once, and the product window's first minutes.
PAGE_SENTENCES.push(
  ' makes a ready order short.',
  ' not arrive: ',
  'Compare ',
  'Exploring quantities records nothing and does not split a delivery.',
  ' left at position ',
  'Ask the dock first: ',
  ', with no ready order lost.',
  'Supply Chain Orchestrator is still analysing this issue.',
  'No decision task yet.',
);

// The date cell, counted from the snapshot's day: "6 days overdue · 5 Dec", "Today · 11 Dec", "Tomorrow · 12 Dec",
// "In 3 days · 14 Dec", then the date from the eighth day on ("Sat 19 Dec", "Fri 15 Jan 2027"); a released order's
// date as a date. The year only where it is not the planning date's.
export function dueCellText(committed: string, planningDate: string, released: boolean): string {
  const n = dayNumber(committed) - dayNumber(planningDate);
  const year = committed.slice(0, 4) === planningDate.slice(0, 4) ? '' : ` ${committed.slice(0, 4)}`;
  if (released || n > 7) return `${shortDate(committed)}${year}`;
  const { day, month } = named(committed);
  const date = `${day} ${month}${year}`;
  const days = (k: number) => `${count(k)} ${k === 1 ? 'day' : 'days'}`;
  if (n < 0) return `${days(-n)} overdue · ${date}`;
  if (n === 0) return `Today · ${date}`;
  return `${n === 1 ? 'Tomorrow' : `In ${days(n)}`} · ${date}`;
}
/** The date in full and its distance from the snapshot's day, as the cell's tooltip gives it. */
export function dueCellTitle(committed: string, planningDate: string): string {
  const n = dayNumber(committed) - dayNumber(planningDate);
  if (n === 0) return `${cellDate(committed)}, the snapshot's day`;
  return `${cellDate(committed)}, ${count(Math.abs(n))} ${Math.abs(n) === 1 ? 'day' : 'days'} ${n < 0 ? 'before' : 'after'} the snapshot's day`;
}
/**
 * An element's text as it is drawn, for `locator.evaluate`: without the words given to a screen reader only (the date
 * cell says a comma where it draws a dot), spaces as one.
 */
export const drawnText = (el: Element): string => {
  const copy = el.cloneNode(true) as Element;
  copy.querySelectorAll('.app-sr').forEach((n) => n.remove());
  return (copy.textContent ?? '').replace(/\s+/g, ' ').trim();
};
// The page's frame and the finished Due now tab.
export const FRAME = {
  opening: 'Opening the workspace.',
  openingMore: 'The board appears here by itself once it is ready.',
  noAnswer: 'Contrast is not answering just now: give it a minute and try again.',
  starting: 'Contrast is starting. The board appears here by itself once it is ready.',
} as const;
export const DONE_TAB = {
  allReleased: (orders: number) =>
    orders === 1 ? '1 of 1 order due now is released.' : `${count(orders)} of ${count(orders)} orders due now are released.`,
  packFrom: (orders: number, releases: number) =>
    releases > 1
      ? "Next, pack them from each release's packing list:"
      : orders === 1
        ? 'Next, pack it from the packing list:'
        : 'Next, pack them from the packing list:',
  packingList: (orders: number) => `Packing list: ${count(orders)} ${orders === 1 ? 'order' : 'orders'}, released `,
  seeReleased: (released: number) => (released === 1 ? 'See the 1 released order' : `See all ${count(released)} released orders`),
} as const;
PAGE_SENTENCES.push(
  FRAME.opening,
  FRAME.openingMore,
  FRAME.noAnswer,
  FRAME.starting,
  '1 of 1 order due now is released.',
  ' orders due now are released.',
  "Next, pack them from each release's packing list:",
  'Next, pack it from the packing list:',
  'Next, pack them from the packing list:',
  'Packing list: ',
  ', released ',
  'See the 1 released order',
  ' released orders',
);
// After a decision; after a receipt.
/**
 * The one line after a decision: the act it leaves to the reader with the act of the solid button under it, in bold,
 * then what the decision did not do.
 */
export const AFTER_DECISION = {
  askDock: 'Next: ask the dock yourself, then record the receipt when the shipment is in.',
  askSupplier: 'Next: ask the supplier yourself, then record the receipt when the shipment is in.',
  askDockRelease: "Next: ask the dock yourself, and review today's release.",
  askSupplierRelease: "Next: ask the supplier yourself, and review today's release.",
  holdReceipt: 'Next: record the receipt when the shipment is in, and look at this shortage again tomorrow.',
  reviewTomorrow: "Next: review today's release, and look at this shortage again tomorrow.",
  nothingSent: 'The decision sent no message and released no order.',
  recordReceiptOf: 'Record receipt of ',
  mayBeAtDock: ': may already be at the dock',
  ifNotAtDock: 'If not at the dock: ask for a date',
} as const;
PAGE_SENTENCES.push(...Object.values(AFTER_DECISION));
/**
 * The solid button after a decision about a shipment, which names it as the packs control does: "Record receipt of
 * today's 117 packs", "Record receipt of the late 440 packs", "Record receipt of Northpole Candy's 117 packs".
 */
export function afterDecisionReceipt(
  ship: { supplierName: string; committed: string; eta: string | null; pastCommitted: boolean },
  quantity: number,
  partName: string,
  planningDate: string,
): string {
  const n = count(quantity);
  const today = (ship.eta ?? '').slice(0, 10) === planningDate || ship.committed.slice(0, 10) === planningDate;
  const possessive = ship.supplierName.endsWith('s') ? `${ship.supplierName}'` : `${ship.supplierName}'s`;
  const name = ship.pastCommitted ? `the late ${n}` : today ? `today's ${n}` : `${possessive} ${n}`;
  const packs = /\(\d+\s*ct\)\s*$/i.test(partName);
  const bare = partName.replace(/\s*\([^)]*\)\s*$/, '').trim().toLowerCase();
  const unit = packs ? (quantity === 1 ? 'pack' : 'packs') : bare.split(' ').pop()!;
  return `${AFTER_DECISION.recordReceiptOf}${name} ${unit}`;
}

// The receipt in the product's inventory: the preview's line and the confirmation's last sentence where the warehouse's
// own workspace adds the received packs to Supply Chain Orchestrator as a lot, the link to its records, its group in
// "In Supply Chain Orchestrator now", and the two links after a decision and a release.
export const RECEIPT_IN_PRODUCT = {
  adding: "Nothing is released. Contrast is adding the packs to Supply Chain Orchestrator's inventory as ",
  addsOneLot:
    "Recording also adds these packs to Supply Chain Orchestrator's inventory as a lot. A reset of this workspace takes the lot out again.",
  seeIt: 'See it in Supply Chain Orchestrator now',
  heading: 'Lots received at the dock',
  inItsInventory: 'In its inventory',
  beingAdded: 'Being added: Supply Chain Orchestrator does not hold this lot yet.',
  beingRemoved: 'Being removed: a reset took this receipt out of the plan.',
  noLot: "No lot of this workspace's receipts is in Supply Chain Orchestrator.",
  practice:
    "Receipts in a practice workspace stay in Contrast: only the warehouse's own workspace adds lots to Supply Chain Orchestrator.",
  off: 'This installation does not write receipts to Supply Chain Orchestrator.',
  seeIssue: 'See the issue in Supply Chain Orchestrator now',
  seeReservedLots: 'See the reserved lots in Supply Chain Orchestrator now',
} as const;
PAGE_SENTENCES.push(...Object.values(RECEIPT_IN_PRODUCT));
// The quiet line's second line, under its first.
PAGE_SENTENCES.push('Its own KPIs, issues, tasks and lots, read live');

// The contest tasks' answers: the next lot's row ("Lot 7c6c1fec" over "expires 4 Jan 2027", the ingredient under the
// row's name, "No lot" over "may still ship" where none may ship), and the humidity row's issue.
export const TASK_ANSWERS = {
  lotNamed: (lotId: string) => `Lot ${lotId.slice(0, 8)}`,
  expiresOn: (expiry: string) => `expires ${cellDate(expiry).replace(/^\w+ /, '')}`,
  noLot: 'No lot',
  mayStillShip: 'may still ship',
  issueOpen: 'issue open',
  issueClosed: 'issue closed',
} as const;
PAGE_SENTENCES.push('issue open');

// The states' marks and their notes: each state's meaning after its name, and the sentences of an order's note.
PAGE_SENTENCES.push(
  ": an ingredient ran out before the order's turn.",
  ": an ingredient has stock, but none of it lasts long enough for the order's ship date.",
  ': sent for packing, so out of the queue.',
  'Press Why not? to see what could clear it.',
  'Earlier orders took them.',
  'Earlier orders took the rest.',
  'Its stock is reserved for released orders.',
  'The rest of its stock is reserved for released orders.',
  '1 more ingredient stops it too.',
  ' more ingredients stop it too.',
  'none are left at its turn',
  ' left at its turn',
);

// The options' header when no model is asked, the release's and the reset's own sentences, and how the humidity
// readings come in.
PAGE_SENTENCES.push(
  'no language model is asked here',
  'reserves this stock for these orders in one step and asks Supply Chain Orchestrator to open one packing task.',
  'As you release, every order is checked against the stock again; if anything changed, nothing is reserved and this review opens again.',
  'Preview valid for ',
  'Releases, reservations, receipts and decisions made here are removed: the workspace goes back to the snapshot, and its plan is calculated again.',
  "The readings come in through an Interoperability business service that Contrast adds to Supply Chain Orchestrator's production: it reads the weather feed over HTTP and stores each hour's reading.",
  'A read that fails stores nothing, and the next one tries again.',
);
