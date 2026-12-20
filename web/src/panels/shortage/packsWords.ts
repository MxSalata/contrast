// The words of the orders a quantity of packs makes short, as rows of one shape, and of the link under the tiles that
// leads to the packs control with its best fact. Every figure comes from the answer; nothing here holds one.
import { count, dateOf, shortDate, shortPartName, unitsName } from '@/api/format';
import type { InboundView, ShortageDetail } from '@/api/types';
import type { TrackKind } from './packsTrack';
import { packsStopLoss, packsStopSafe } from './words';

/** The earlier orders that take an ingredient an order made short needs, as the answer lists them, nearest first. */
export type Taken = { total: number; orders: { position: number; customerName: string }[]; more: number };
/** One ingredient an order made short lacks, with the earlier orders that take it. */
export type ShortOf = { partId: string; partName: string; takenBy: Taken };

/** The tag on every row: what the quantity does to the order, in words beside its icon. */
export const BECOMES_SHORT = 'Becomes short';

/** The row's first cell: the store, or, for another order of the store the control names, "Another Lakeview Supermarket order". */
export const rowStore = (store: string, another: boolean) => (another ? `Another ${store} order` : store);
/** "queue 257", as the control's answer writes a place in the queue. */
export const rowQueue = (position: number) => `queue ${count(position)}`;
/** "due Fri 25 Dec": the day the order was promised to ship, in the page's short date. */
export const rowDue = (committedShipDate: string) => `due ${shortDate(dateOf(committedShipDate))}`;
/** What the order lacks once the units are in: "lacks gingerbread cookies". */
export const rowLacks = (shortOf: { partName: string }[]) =>
  shortOf.length === 0 ? '' : `lacks ${shortOf.map((p) => shortPartName(p.partName, false)).join(' and ')}`;
/** The baskets the order still has to ship, which it can no longer: "2 baskets". */
export const rowBaskets = (n: number) => `${count(n)} ${n === 1 ? 'basket' : 'baskets'}`;

/** "queue 249, 248 and 56 more": at most two places named, the rest counted. */
function places(t: Taken): string {
  const named = t.orders.slice(0, 2).map((o) => count(o.position));
  const rest = t.total - named.length;
  if (named.length === 0) return `${count(t.total)} ${t.total === 1 ? 'order' : 'orders'}`;
  const head = `queue ${named.join(rest > 0 ? ', ' : ' and ')}`;
  return rest > 0 ? `${head} and ${count(rest)} more` : head;
}

/** The ingredients that some earlier order takes, which are the reason an order becomes short. */
const takenParts = (shortOf: ShortOf[]) => shortOf.filter((p) => p.takenBy.total > 0);

/**
 * What makes an order short, as a key: the same ingredients taken by the same earlier orders. Rows with one key share
 * one reason. Null where no earlier order takes what the order needs.
 */
export function reasonKey(shortOf: ShortOf[]): string | null {
  const parts = takenParts(shortOf);
  if (parts.length === 0) return null;
  return parts
    .map((p) => `${p.partId}:${p.takenBy.total}:${p.takenBy.orders.map((o) => o.position).join(',')}`)
    .join('|');
}

/**
 * The reason most of the rows share, said once above them: the key held by two or more of the orders listed, or by the
 * one order when only one is listed; the most common where several are, the first listed among equals. Null when no
 * two orders share one.
 */
export function sharedReason(orders: { shortOf: ShortOf[] }[]): { key: string; shortOf: ShortOf[] } | null {
  const seen = new Map<string, { n: number; shortOf: ShortOf[] }>();
  for (const o of orders) {
    const key = reasonKey(o.shortOf);
    if (key === null) continue;
    const had = seen.get(key);
    if (had) had.n += 1;
    else seen.set(key, { n: 1, shortOf: o.shortOf });
  }
  let best: { key: string; n: number; shortOf: ShortOf[] } | null = null;
  for (const [key, v] of seen) if (!best || v.n > best.n) best = { key, ...v };
  if (!best || (best.n < 2 && orders.length > 1)) return null;
  return { key: best.key, shortOf: best.shortOf };
}

/**
 * The shared reason, above the rows: "Earlier orders at queue 249, 248 and 56 more, made ready by this receipt, take the
 * gingerbread cookies these orders need." With one order listed it says "this order"; a second ingredient taken by
 * other orders is added: "; the toffee goes to earlier orders at queue 120 and 118".
 */
export function sharedReasonWords(shortOf: ShortOf[], orders: number): string {
  const parts = takenParts(shortOf);
  const whom = orders === 1 ? 'this order needs' : 'these orders need';
  const clauses = parts.map((p, i) => {
    const t = p.takenBy;
    const part = shortPartName(p.partName, false);
    if (i > 0)
      return `the ${part} goes to ${t.total === 1 ? 'the earlier order at' : 'earlier orders at'} ${places(t)}`;
    return t.total === 1
      ? `The earlier order at ${places(t)}, made ready by this receipt, takes the ${part} ${whom}`
      : `Earlier orders at ${places(t)}, made ready by this receipt, take the ${part} ${whom}`;
  });
  return `${clauses.join('; ')}.`;
}

/**
 * A row's own reason, where it differs from the shared one: "earlier orders at queue 195, 191 and 17 more take its dark
 * chocolate Santas". Empty where no earlier order takes what it needs.
 */
export function ownReasonWords(shortOf: ShortOf[]): string {
  return takenParts(shortOf)
    .map((p) => {
      const t = p.takenBy;
      const part = shortPartName(p.partName, false);
      return t.total === 1
        ? `the earlier order at ${places(t)} takes its ${part}`
        : `earlier orders at ${places(t)} take its ${part}`;
    })
    .join('; ');
}

// The link under the tiles to "How many packs are enough?".

/** A shipment's quantity of the short ingredient. */
const quantityOf = (detail: ShortageDetail, ship: InboundView) =>
  ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((n, l) => n + l.quantity, 0);
/** Expected or promised on the planning date. */
const today = (ship: InboundView, planningDate: string) =>
  dateOf(ship.eta) === planningDate || dateOf(ship.committed) === planningDate;
const possessive = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/**
 * The shipment the control shows, short, as the figures after it count from it: "the late 440", "today's 117", else
 * "Northpole Candy's 117".
 */
export function controlShipment(detail: ShortageDetail, ship: InboundView): string {
  const n = count(quantityOf(detail, ship));
  if (ship.pastCommitted) return `the late ${n}`;
  if (today(ship, detail.context.planningDate)) return `today's ${n}`;
  return `${possessive(ship.supplierName)} ${n}`;
}

/** Before the control's answer is in: "If today's 117 do not arrive: how many of the late 440 are enough?" */
export const linkPlain = (opening: string, shipment: string) =>
  `${opening}${opening.endsWith(': ') ? 'how' : 'How'} many of ${shipment} are enough?`;

// The boundary under the tiles: the fewest packs that free the orders due now, and the first pack that makes a ready
// order short, with the link that brings the control to the last quantity before it and the first at it.

/** "1st", "2nd", "3rd", "11th", "120th": a quantity as the place of its last unit. */
export function ordinal(n: number): string {
  const tens = n % 100;
  const ones = n % 10;
  const tail =
    tens >= 11 && tens <= 13 ? 'th' : ones === 1 ? 'st' : ones === 2 ? 'nd' : ones === 3 ? 'rd' : 'th';
  return `${count(n)}${tail}`;
}

/** One run of the boundary sentence's words; `figure` runs are set in weight 600. */
export type Run = { text: string; figure?: boolean };

/**
 * The case the sentence stands as, where the rules lead with another shipment than the control's: "If today's 117 do
 * not arrive: ", named as the control names a shipment ("today's 117", "the late 117", "Northpole Candy's 117").
 */
export const boundaryCase = (lead: { name: string; single: boolean } | null) =>
  lead ? `If ${lead.name} ${lead.single ? 'does' : 'do'} not arrive: ` : '';

/**
 * The boundary of the shipment the control shows, from its answer: "If today's 117 do not arrive: 8 of the late 440 free
 * all 3 due now, and the 120th makes a ready order short." Its figures are runs of their own, for their weight. Null
 * where the answer gives no boundary: no quantity frees an order due now, none makes a ready order short, or the first
 * that does comes at or before the fewest that free the orders due now.
 */
export function boundaryRuns(p: {
  opening: string;
  shipment: string;
  dueNow: { quantity: number; freed: number; blocked: number } | null;
  firstLoss: number | null;
}): Run[] | null {
  if (!p.dueNow || p.firstLoss === null || p.dueNow.quantity >= p.firstLoss) return null;
  const { quantity: q, freed, blocked } = p.dueNow;
  const whom: Run[] =
    freed === blocked
      ? blocked === 1
        ? [{ text: 'the order due now' }]
        : blocked === 2
          ? [{ text: 'both due now' }]
          : [{ text: 'all ' }, { text: count(blocked), figure: true }, { text: ' due now' }]
      : freed < blocked
        ? [{ text: count(freed), figure: true }, { text: ` of the ${count(blocked)} due now` }]
        : [{ text: count(freed), figure: true }, { text: ' due now' }];
  return [
    ...(p.opening ? [{ text: p.opening }] : []),
    { text: count(q), figure: true },
    { text: ` of ${p.shipment} ${q === 1 ? 'frees' : 'free'} ` },
    ...whom,
    { text: ', and the ' },
    { text: ordinal(p.firstLoss), figure: true },
    { text: ' makes a ready order short.' },
  ];
}

/** The runs as one sentence, as a reader of words hears it. */
export const runsText = (runs: Run[]) => runs.map((r) => r.text).join('');

/** The link after the boundary, and at the end of Show me one: "Compare 119 and 120 packs". */
export const compareLink = (firstLoss: number, partName: string) =>
  `Compare ${count(firstLoss - 1)} and ${count(firstLoss)} ${unitsName(partName) || 'units'}`;

// The control's figures and its note.

/** The middle figure, ready orders made short, as a count with no sign: "1", never "-1". */
export const lostFigure = (n: number) => count(n);
/** Its baskets, as a count with no sign: "1 basket", "15 baskets". */
export const lostBaskets = (n: number) => `${count(n)} ${n === 1 ? 'basket' : 'baskets'}`;
/** Under the control: what moving it does and does not do. */
export const PACKS_EXPLORING = 'Exploring quantities records nothing and does not split a delivery.';

// The track of the control: the quantities marked on it, each a button named for what it is, with a caption under it,
// or in a legend under the track where the captions do not fit side by side. Every figure is the answer's.

/**
 * The caption under the fewest packs that free the orders due now: "All 3 due now ready", "The order due now ready",
 * "2 of 3 due now ready" where it frees only some of them.
 */
export function dueCaption(freed: number, shortDueNow: number): string {
  if (freed === shortDueNow)
    return shortDueNow === 1 ? 'The order due now ready' : `All ${count(freed)} due now ready`;
  if (freed < shortDueNow) return `${count(freed)} of ${count(shortDueNow)} due now ready`;
  return `${count(freed)} due now ready`;
}
/** The caption beside the first quantity that makes a ready order short: "First to make a ready order short". */
export const lossCaption = (lost: number) =>
  lost === 1 ? 'First to make a ready order short' : `First to make ${count(lost)} ready orders short`;
/** The caption under the whole shipment. */
export const WHOLE_CAPTION = 'The whole delivery';
/** The name over the few quantities around the first loss drawn larger beside the track: a magnified view of them. */
export const INSET_NAME = 'Magnified';
/** A line of the legend, where the captions do not fit under the track: "8: all 3 due now ready". */
export const legendLine = (quantity: number, caption: string) =>
  `${count(quantity)}: ${caption.charAt(0).toLowerCase()}${caption.slice(1)}`;

/** What the fewest that free the orders due now do, for a reader of words: "the fewest that free all 3 orders due now". */
export function duePhrase(freed: number, shortDueNow: number): string {
  if (freed === shortDueNow)
    return shortDueNow === 1
      ? 'the fewest that free the order due now'
      : `the fewest that free all ${count(freed)} orders due now`;
  if (freed < shortDueNow)
    return `the fewest that free ${count(freed)} of the ${count(shortDueNow)} orders due now`;
  return `the fewest that free ${count(freed)} ${freed === 1 ? 'order' : 'orders'} due now`;
}
/** What the last quantity before a loss is, for a reader of words. */
export const SAFE_PHRASE = 'the last before a ready order becomes short';
/** What the first loss is, for a reader of words. */
export const LOSS_PHRASE = 'the first that makes a ready order short';
/** What the whole shipment is, for a reader of words: "all of the late 440". */
export const wholePhrase = (shipment: string) => `all of ${shipment}`;
/** What the fewest that free the order marked on the board are: "the fewest that free Lakeview Supermarket". */
export const fewestPhrase = (store: string) => `the fewest that free ${store}`;

/**
 * What a marked quantity is, for a reader of words: each kind that lands on it, said in turn. "the last before a ready
 * order becomes short".
 */
export function stopPhrase(
  kinds: TrackKind[],
  shipment: string,
  due: { freed?: number; shortDueNow?: number } | null,
): string {
  return kinds
    .map((k) =>
      k === 'due'
        ? duePhrase(due?.freed ?? 0, due?.shortDueNow ?? 0)
        : k === 'safe'
          ? SAFE_PHRASE
          : k === 'loss'
            ? LOSS_PHRASE
            : wholePhrase(shipment),
    )
    .join('; ');
}

/**
 * A mark's button, named for a reader of words, its visible number first: "8 of the late 440: the fewest that free all 3
 * orders due now", "119 of the late 440: the last before a ready order becomes short", "120: the first that makes a
 * ready order short", "440: all of the late 440". Where two land on one quantity, the second is said after the first.
 */
export function stopName(
  quantity: number,
  kinds: TrackKind[],
  shipment: string,
  due: { freed?: number; shortDueNow?: number } | null,
): string {
  if (kinds.length === 1 && kinds[0] === 'safe') return packsStopSafe(quantity, shipment);
  if (kinds.length === 1 && kinds[0] === 'loss') return packsStopLoss(quantity);
  const head =
    kinds[0] === 'due' || kinds[0] === 'safe' ? `${count(quantity)} of ${shipment}` : count(quantity);
  return `${head}: ${stopPhrase(kinds, shipment, due)}`;
}

/** The button at the end of the sentence about the order marked on the board: "Go to 6 packs". */
export const goTo = (quantity: number, partName: string) => {
  const unit = unitsName(partName) || 'units';
  return `Go to ${count(quantity)} ${unit === 'packs' && quantity === 1 ? 'pack' : unit}`;
};

/**
 * The slider's value text at a marked quantity: its figures, then what the quantity is. "119 packs: 58 orders become
 * ready, none become short, net +58 orders; the last before a ready order becomes short".
 */
export const valueTextAt = (figures: string, phrase: string | null) =>
  phrase ? `${figures.replace(/\.$/, '')}; ${phrase}` : figures;

/** "119 packs", "1 pack", "2 units": a quantity with the ingredient's unit. */
const withUnit = (quantity: number, partName: string) => {
  const unit = unitsName(partName) || 'units';
  const one = unit === 'packs' ? 'pack' : unit === 'units' ? 'unit' : unit;
  return `${count(quantity)} ${quantity === 1 ? one : unit}`;
};
/** "120", "120 and 121", "125 to 130": the quantities of one run. */
const runQuantities = (from: number, to: number) =>
  from === to
    ? count(from)
    : to === from + 1
      ? `${count(from)} and ${count(to)}`
      : `${count(from)} to ${count(to)}`;
/** How many ready orders a run makes short: "none", "one", "3", "1 to 3". */
const runCount = (least: number, most: number) =>
  most === 0
    ? 'none'
    : least === most
      ? most === 1
        ? 'one'
        : count(most)
      : `${count(least)} to ${count(most)}`;

/** The key to the strip over the slider, under the track: what its bars count. */
export const STRIP_KEY = 'Bars: ready orders made short at each quantity';

/**
 * What the strip over the slider shows, for a reader of words: "No ready order becomes short up to 119 packs; one at
 * 120 and 121; none at 122 and 123; at least one from 124 on, and 9 at all 440 packs." Where the runs between the first
 * loss and the quantity from which losses never stop are more than four, the switches between none short and some are said
 * as a number. Every figure comes from the answer's runs.
 */
export function stripWords(p: {
  firstLoss: number;
  every: number | null;
  runs: { from: number; to: number; least: number; most: number }[];
  full: number;
  lostAtFull: number;
  partName: string;
}): string {
  const head =
    p.firstLoss > 1
      ? `No ready order becomes short up to ${withUnit(p.firstLoss - 1, p.partName)}`
      : `Ready orders become short from the first ${withUnit(1, p.partName).replace(/^1 /, '')}`;
  const parts = [head];
  if (p.runs.length <= 4) {
    for (const r of p.runs) parts.push(`${runCount(r.least, r.most)} at ${runQuantities(r.from, r.to)}`);
  } else {
    const end = p.runs[p.runs.length - 1]!.to;
    parts.push(
      `between ${count(p.firstLoss)} and ${count(end)} it switches ${count(p.runs.length - 1)} times between none short and some`,
    );
  }
  if (p.every !== null)
    parts.push(
      p.every < p.full
        ? `at least one from ${count(p.every)} on, and ${count(p.lostAtFull)} at all ${withUnit(p.full, p.partName)}`
        : `${count(p.lostAtFull)} at all ${withUnit(p.full, p.partName)}`,
    );
  return `${parts.join('; ')}.`;
}

/**
 * The point of the pair, said where the control rests on the last quantity before the first loss or on the first loss,
 * and only where both make the same net and different orders ready: "At 119 packs 58 orders become ready and none short;
 * at 120, 59 become ready and one short. The total has not changed. Which orders you can pack has." Null otherwise.
 */
export function pairPoint(p: {
  safe: number;
  first: number;
  before: { ordersGained: number; ordersLost: number; netOrders: number };
  after: { ordersGained: number; ordersLost: number; netOrders: number };
  partName: string;
}): string | null {
  const { before: b, after: a } = p;
  if (b.netOrders !== a.netOrders || b.ordersGained === a.ordersGained) return null;
  const short = (n: number) => (n === 0 ? 'none' : n === 1 ? 'one' : count(n));
  const lead = `${count(b.ordersGained)} ${b.ordersGained === 1 ? 'order becomes' : 'orders become'}`;
  const then = `${count(a.ordersGained)} ${a.ordersGained === 1 ? 'becomes' : 'become'}`;
  return `At ${withUnit(p.safe, p.partName)} ${lead} ready and ${short(b.ordersLost)} short; at ${count(p.first)}, ${then} ready and ${short(a.ordersLost)} short. The total has not changed. Which orders you can pack has.`;
}
