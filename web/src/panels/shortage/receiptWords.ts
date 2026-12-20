// The words of a dock receipt: the dialog, the guide under each expiry date, the preview of what recording it changes,
// every refusal the two routes give, and the confirmation once it is recorded. Every figure comes from the answers;
// the page works out none of the allocation's rules.
import {
  cellDate,
  count,
  daysBetween,
  packSize,
  quantityWithUnit,
  shortDate,
  shortPartName,
} from '@/api/format';
import type {
  ReceiptChange,
  ReceiptGuide,
  ReceiptPreview,
  ReceiptPreviewLine,
  ReceiptView,
} from '@/api/types';
import { netReady, shortOf, stockName } from '@/api/words';

const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
/**
 * What a line's expiry date is printed on, as the sentences name it: the packs where the ingredient comes in packs,
 * else the ingredient itself ("peppermint bark", "chocolate covered pretzels"), with whether it takes a plural verb.
 */
function goodsOf(partName: string) {
  const noun = packSize(partName) !== null ? 'packs' : shortPartName(partName, false);
  const plural = /[^s]s$/.test(noun.split(' ').pop() ?? '');
  /** The verb's form for the goods: "keep" or "keeps". */
  const verb = (many: string, one: string) => (plural ? many : one);
  return { noun, plural, verb, these: plural ? 'these' : 'this', them: plural ? 'them' : 'it' };
}
const orders = (n: number) => `${count(n)} ${n === 1 ? 'order' : 'orders'}`;
/** "A, B and C". */
const listed = (names: string[]) =>
  names.length <= 1 ? (names[0] ?? '') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;

// The table and the dialog's frame.
export const RECORD_RECEIPT = 'Record receipt';
export const RECORD_ANYWAY = 'Record anyway';
export const RECEIPT_COLUMN = 'Receipt';
export const recordReceiptLabel = (supplierName: string, quantity: string) =>
  `Record receipt: ${supplierName}, ${quantity}`;
/** The step after a decision, for assistive technology: its own words, then whose shipment it records. "Record receipt
 * of today's 117 packs from Prairie Crunch Snacks". */
export const recordReceiptFrom = (words: string, supplierName: string) => `${words} from ${supplierName}`;
export const SEE_WHAT_THIS_CHANGES = 'See what this changes';
export const CLOSE = 'Close';
export const RECEIVED = 'Received';
export const QUANTITY = 'Quantity';
export const EXPIRY_DATE = 'Expiry date';
export const EXPIRY_DAY = 'Expiry date: day';
export const EXPIRY_MONTH = 'Expiry date: month';
export const EXPIRY_YEAR = 'Expiry date: year';
export const DAY = 'day';
export const MONTH = 'month';
export const YEAR = 'year';
export const USE_THIS_DATE = 'Use this date for every line';
export const LOADING_SHIPMENT = 'Reading the shipment';
export const WORKING_OUT = 'Working out what this changes';
/** True while the recording call is measured at up to 15 seconds where a judge stands. */
export const RECORDING = 'Recording the receipt and planning again. This can take up to 15 seconds.';
export const CHECKING = 'Checking whether the receipt was recorded';
/** Said in place of the waiting words once a preview or a record has waited too long for its answer. */
export const SERVER_SLOW = 'Something went wrong on the server.';
export const RECEIVED_HERE = 'Received in this workspace';
/** The button on the quantities that shows the ways of reading a delivery note: a file, the sample note, the sample
 * photo. */
export const READ_A_NOTE = 'Read a delivery note';

/** The tour's card in the form, while its seventh step is up: the next press here, in the buttons' own names. */
export const TOUR_FROM_NOTE =
  'Press Read a delivery note, then Try the sample note: it fills in the quantity and the expiry date.';
export const TOUR_TYPE_DATE = 'Enter the expiry date printed on the packs, then press See what this changes.';
export const TOUR_SEE = 'Check the expiry date, then press See what this changes. Nothing is recorded yet.';
export const tourRecord = (button: string) =>
  `This is what the receipt changes. Press ${button} to record it.`;
export const TOUR_RECORDING = 'The receipt is being recorded.';
/** The heading over the shipment's facts and the ways of reading its delivery note, shown in place of the form. */
export const THE_SHIPMENT = 'The shipment';
/** The receipt's three steps, in order: the dialog's progress list and each step's heading. It opens on the first. */
export const STEPS = ['Quantities and expiry', 'What this changes', 'Record'] as const;
/** Read after the name of a step already done, for a screen reader; a tick says it on the screen. */
export const STEP_DONE = ', done';
/**
 * The line in the dialog's foot: where the reader is, and what records the receipt. Where the button that records it is
 * shown, it names that button; before then, nothing is recorded.
 */
export const stepOf = (n: number, recordButton: string | null) =>
  recordButton
    ? `Step ${n} of ${STEPS.length} · pressing ${recordButton} records it`
    : `Step ${n} of ${STEPS.length} · nothing is recorded yet`;
/**
 * Under "See what this changes" while it cannot be pressed: what the form still needs. `noDate` and `badQuantity` are
 * the ticked lines' ingredient names; `noneTicked` when no line is ticked as received.
 */
export function stillNeeded(need: { noDate: string[]; badQuantity: string[]; noneTicked: boolean }): string {
  if (need.noneTicked) return 'Tick at least one line as received.';
  const lines = (n: number) => (n === 1 ? '1 line still needs' : `${n} lines still need`);
  const out: string[] = [];
  if (need.noDate.length) out.push(`${lines(need.noDate.length)} an expiry date: ${need.noDate.join(', ')}.`);
  if (need.badQuantity.length)
    out.push(
      `${lines(need.badQuantity.length)} a quantity from 1 to the amount shipped: ${need.badQuantity.join(', ')}.`,
    );
  return out.join(' ');
}

/** The dialog's title: "Record a receipt: Prairie Crunch Snacks, 117 packs of candy canes, expected Fri 11 Dec". */
export function dialogTitle(
  supplierName: string,
  lines: { partName: string; quantity: number }[],
  eta: string,
): string {
  const what =
    lines.length === 1
      ? quantityWithUnit(lines[0].quantity, lines[0].partName)
      : `${count(lines.length)} ingredients`;
  return `Record a receipt: ${supplierName}, ${what}, expected ${shortDate(eta)}`;
}
export const shipmentLine = (shipmentId: string) => `shipment ${shipmentId.slice(0, 8)}`;
export const receivedOn = (planningDate: string) => `Received ${cellDate(planningDate)}, the planning date.`;
/** The shipment's third fact, under its heading "Received on": the day, which is the planning date. */
export const RECEIVED_ON = 'Received on';
export const planningDay = (planningDate: string) => `${cellDate(planningDate)}, the planning date.`;
/** The date the supplier promised, beside the expected one: "promised Sun 13 Dec 2026". */
export const promisedOn = (committed: string) => `promised ${cellDate(committed)}`;
/** A line's name in the form: "Candy canes (12 ct packs)", "Gingerbread cookies". */
export function lineName(partName: string): string {
  const size = packSize(partName);
  const name = shortPartName(partName, true);
  return size === null ? name : `${name} (${size} ct packs)`;
}
/** The date the three lists read, with its weekday: "Reads: Sun 31 Dec 2028". */
export const readsAs = (date: string) => `Reads: ${cellDate(date)}`;

/**
 * Beside a line whose quantity was lowered or which was unticked, a notice and not a fault: the rest is no longer
 * expected here. "This shipment is recorded once: the other 17 packs of candy canes will no longer be expected here.";
 * one left says no count ("the other pack of candy canes"); an unticked line names all of it ("the 60 units of
 * chocolate covered pretzels"). An ingredient whose name gives no count is counted in units ("the other 370 units of
 * peppermint bark"), so the figure never reads as pieces.
 */
export function restNotExpected(
  partName: string,
  shipped: number,
  quantity: number,
  ticked: boolean,
): string {
  const rest = ticked ? shipped - quantity : shipped;
  const unit = packSize(partName) === null ? 'unit' : 'pack';
  const what = `${rest === 1 ? unit : `${count(rest)} ${unit}s`} of ${shortPartName(partName, false)}`;
  return `This shipment is recorded once: ${ticked ? 'the other' : 'the'} ${what} will no longer be expected here.`;
}
export const overShipment = (partName: string, shipped: number) =>
  `More than this shipment lists (${quantityWithUnit(shipped, partName)}): record ${count(shipped)}; the extra ${goodsOf(partName).noun} ${goodsOf(partName).verb('are', 'is')} not on this shipment.`;
export const NOT_A_WHOLE_NUMBER = 'Enter a whole number of 1 or more.';
export const NOT_ON_SHIPMENT = 'This ingredient is not on the shipment.';
export const NOT_A_DATE = 'This is not a date on the calendar.';

/** The guide under a line's expiry date: facts of the data and the rules, never a suggested date. */
export function guideLines(partName: string, guide: ReceiptGuide, planningDate: string): string[] {
  const name = shortPartName(partName, false);
  const goods = goodsOf(partName);
  // The stock is named by the ingredient's own name, whose verb agrees with it: "Candy canes ... expire", "Peppermint
  // bark ... expires".
  const expire = /[^s]s$/.test(name.split(' ').pop() ?? '') ? 'expire' : 'expires';
  const expired =
    guide.stockExpiredLots === 0
      ? ''
      : `, and ${count(guide.stockExpiredLots)} ${guide.stockExpiredLots === 1 ? 'lot' : 'lots'} already expired`;
  let stock: string;
  if (guide.stockLots === 0 || !guide.stockEarliestExpiry || !guide.stockLatestExpiry)
    stock = `No ${name} in stock in date${expired}.`;
  else if (guide.stockEarliestExpiry === guide.stockLatestExpiry)
    stock = `${cap(name)} in stock ${expire} on ${cellDate(guide.stockEarliestExpiry)} (${count(guide.stockLots)} ${guide.stockLots === 1 ? 'lot' : 'lots'})${expired}.`;
  else
    stock = `${cap(name)} in stock ${expire} from ${cellDate(guide.stockEarliestExpiry)} to ${cellDate(guide.stockLatestExpiry)} (${count(guide.stockLots)} lots)${expired}.`;
  let waiting: string;
  if (guide.waitingOrders === 0) waiting = `No order is waiting for ${name}.`;
  else {
    const every = guide.everyOrderFrom
      ? guide.waitingOrders === 1
        ? `the 1 order waiting for ${name}, until ${cellDate(guide.everyOrderFrom)}`
        : `all ${count(guide.waitingOrders)} orders waiting for ${name}, until ${cellDate(guide.everyOrderFrom)}`
      : null;
    if (guide.waitingDueNow === 0)
      waiting = every
        ? `No order due now is waiting for ${name}; ${every}.`
        : `No order due now is waiting for ${name}.`;
    else {
      const due =
        guide.waitingDueNow === 1
          ? `The 1 order due now needs ${goods.noun} that ${goods.verb('keep', 'keeps')} until at least ${cellDate(guide.dueNowFrom)}`
          : `The ${count(guide.waitingDueNow)} orders due now need ${goods.noun} that ${goods.verb('keep', 'keeps')} until at least ${cellDate(guide.dueNowFrom)}`;
      waiting = every ? `${due}; ${every}.` : `${due}.`;
    }
  }
  const days = daysBetween(planningDate, guide.dueNowFrom);
  return [
    stock,
    waiting,
    `A lot can go in an order only if it keeps until at least ${count(days)} days after the order's ship date.`,
    `If the ${goods.noun} ${goods.verb('carry', 'carries')} different dates, enter the earliest.`,
  ];
}

/**
 * The sentence under the ruler: the entered date, and which of the two dates the ruler draws it keeps past, the date
 * the orders due now need and the later one every waiting order needs. A date on the day itself keeps until it, as the
 * guide's "until at least" says, and is counted with the dates kept. It speaks of dates only: what the quantity does for
 * those orders is the preview's.
 */
export function enteredDateSentence(entered: string, guide: ReceiptGuide): string {
  const head = `Entered expiry date: ${cellDate(entered)}`;
  const marks: { date: string; who: string }[] = [];
  if (guide.waitingDueNow > 0)
    marks.push({
      date: guide.dueNowFrom,
      who: guide.waitingDueNow === 1 ? 'the order due now needs' : 'the orders due now need',
    });
  if (guide.waitingOrders > 0 && guide.everyOrderFrom) {
    const every = guide.waitingOrders === 1 ? 'the waiting order needs' : 'every waiting order needs';
    const same = marks.find((m) => m.date === guide.everyOrderFrom);
    if (same) same.who = guide.waitingOrders === 1 ? every : `${every}, those due now included`;
    else marks.push({ date: guide.everyOrderFrom, who: every });
  }
  const named = (m: { date: string; who: string }) => `${cellDate(m.date)}, the date ${m.who}`;
  const keeps = marks.map((m) => entered >= m.date);
  // On a date's own day the date is reached, not passed.
  const kept = (m: { date: string }) => (entered === m.date ? 'until' : 'past');
  if (marks.length === 0) return `${head}.`;
  if (marks.length === 1)
    return keeps[0]
      ? `${head}, which keeps ${kept(marks[0])} ${named(marks[0])}.`
      : `${head}, which does not keep past ${named(marks[0])}.`;
  const [first, second] = marks;
  if (keeps[0] && keeps[1])
    return entered === second.date
      ? `${head}, which keeps past ${named(first)}, and until ${named(second)}.`
      : `${head}, which keeps past both ${named(first)}, and ${named(second)}.`;
  if (keeps[0]) return `${head}, which keeps ${kept(first)} ${named(first)}, but not ${named(second)}.`;
  if (keeps[1]) return `${head}, which keeps ${kept(second)} ${named(second)}, but not ${named(first)}.`;
  return `${head}, which keeps past neither ${named(first)}, nor ${named(second)}.`;
}

// The preview, in the order it is shown.

/** (1) What one line's date suits, always shown. */
export function suitSentence(l: ReceiptPreviewLine, planningDate: string): string {
  const name = shortPartName(l.partName, false);
  const g = goodsOf(l.partName);
  const units = `${g.noun} that ${g.verb('keep', 'keeps')}`;
  if (l.expiredOnArrival)
    return `${cap(g.these)} ${g.noun} expired before ${cellDate(planningDate)}, the planning date: no order can use ${g.them}.`;
  if (l.waitingOrders === 0) return `No order is waiting for ${name}.`;
  // The subject is the packs where the ingredient comes in packs, else the ingredient itself.
  const head = `${cap(g.noun)} expiring ${cellDate(l.expiryDate)} ${g.verb('keep', 'keeps')} long enough`;
  const w = l.waitingOrders;
  const s = l.suitedOrders;
  if (s >= w)
    return w === 1
      ? `${head} for the 1 order waiting for ${name}.`
      : `${head} for all ${count(w)} orders waiting for ${name}.`;
  if (s === 0)
    return `${head} for none of the ${orders(w)} waiting for ${name}${l.earliestBoundary ? `: the earliest needs ${units} until ${cellDate(l.earliestBoundary)}` : ''}.`;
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
  return `${head} for ${count(s)} of the ${orders(w)} waiting for ${name}${due}; the other ${count(w - s)} need ${units} longer.`;
}

/** What the receipt is in the sentences: "the 117 packs of candy canes", or "the shipment's 3 lines". */
const whatOf = (p: ReceiptPreview) =>
  p.lines.length === 1
    ? `the ${quantityWithUnit(p.lines[0].quantity, p.lines[0].partName)}`
    : `the shipment's ${count(p.lines.length)} lines`;

/** (2) The gain, the orders due now named first (up to three, by store), else counted. Null when nothing is gained. */
export function gainSentence(p: ReceiptPreview): string | null {
  const c = p.change;
  if (c.ordersGained === 0) return null;
  const head = `Received with ${p.lines.length === 1 ? 'this date' : 'these dates'}, ${whatOf(p)} ${p.lines.length === 1 && p.lines[0].quantity === 1 ? 'makes' : 'make'} ${c.ordersGained === 1 ? '1 more order' : `${count(c.ordersGained)} more orders`} ready`;
  const dueNow = c.gainedDueNow;
  const later = c.ordersGained - dueNow;
  const names =
    dueNow > 0 && dueNow <= 3 && c.gained.orders.length >= dueNow
      ? listed(c.gained.orders.slice(0, dueNow).map((o) => o.customerName))
      : null;
  if (dueNow === 0) return `${head}, all due later.`;
  if (later === 0) return names ? `${head}, all due now: ${names}.` : `${head}, all due now.`;
  return names
    ? `${head}: the ${count(dueNow)} due now first, ${names}, then ${count(later)} due later.`
    : `${head}: the ${count(dueNow)} due now first, then ${count(later)} due later.`;
}

/** After the gain, where orders that cannot use the new lot become ready because orders ahead take it. */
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

/** (3) The cost, with why it falls where it does; or that none becomes short. */
export function costSentence(c: ReceiptChange): string {
  if (c.ordersLost === 0) return NONE_BECOMES_SHORT;
  const named = c.lostByPart;
  const stock = named.length === 1 && named[0].partName ? `the ${stockName(named[0].partName)}` : 'the stock';
  const one = c.ordersLost === 1;
  const them = one ? 'it' : 'them';
  const dueNow = c.lostByDueGroup.overdue + c.lostByDueGroup.today;
  const due = dueNow === 0 ? (one ? 'due later' : 'all due later') : `${count(dueNow)} due now`;
  const head = one
    ? `1 that is ready now becomes short${shortOf(named)}`
    : `${count(c.ordersLost)} that are ready now become short${shortOf(named)}`;
  return (
    `${head}, ${due}, because ${stock} that keeps long enough for ${them} is now used up by orders ahead of ${them} ` +
    `in the queue. Net: ${netReady(c.netOrders)}, ${count(c.netBaskets)} baskets.`
  );
}

/** (4) Orders that move between short and "stock expires too soon". */
export function movesSentences(p: ReceiptPreview): string[] {
  const o = p.change.otherChanges;
  const out: string[] = [];
  if (o.shortToNoLastingStock > 0) {
    const n = o.shortToNoLastingStock;
    const head = `${orders(n)} that ${n === 1 ? 'is' : 'are'} short now would read "Stock expires too soon" instead`;
    const only = p.lines.length === 1 && p.lines[0].suitedOrders === 0 && p.change.ordersGained === 0;
    out.push(
      only
        ? `${head}: the only ${shortPartName(p.lines[0].partName, false)} not yet reserved would be ${goodsOf(p.lines[0].partName).these} ${goodsOf(p.lines[0].partName).noun}, which ${goodsOf(p.lines[0].partName).verb('do', 'does')} not keep long enough for ${n === 1 ? 'it' : 'them'}.`
        : `${head}.`,
    );
  }
  if (o.noLastingStockToShort > 0) {
    const n = o.noLastingStockToShort;
    out.push(`${orders(n)} whose stock expires too soon now would be short instead.`);
  }
  return out;
}

/** The shortage of an ingredient as a sentence names it: "the candy-cane shortage", "the shortage of dark chocolate Santas". */
function theShortage(partName: string): string {
  const words = shortPartName(partName, false).split(' ');
  if (words.length === 2 && words[1].endsWith('s'))
    return `the ${words[0]}-${words[1].slice(0, -1)} shortage`;
  return `the shortage of ${words.join(' ')}`;
}

/** The shortage view's heading once a receipt recorded there closed its shortage: "Candy canes: no longer short". */
export const noLongerShortHeading = (partName: string) => `${shortPartName(partName, true)}: no longer short`;

/**
 * The shortage view's heading once a receipt recorded there left no order due now short, while later orders still wait:
 * "Candy canes: none short due now". The state line under it counts the later orders.
 */
export const noneShortDueNowHeading = (partName: string) =>
  `${shortPartName(partName, true)}: none short due now`;

/** Under that heading: "This receipt closed the candy-cane shortage: no order is short of candy canes now." */
export const closedByReceipt = (partName: string) =>
  `This receipt closed ${theShortage(partName)}: no order is short of ${shortPartName(partName, false)} now.`;

/** (5) Shortages the receipt would close or open, each named exactly. */
export function shortageSentences(p: ReceiptPreview): string[] {
  const c = p.change;
  const out: string[] = [];
  const nonePacked = c.ordersGained === 0 && c.otherChanges.shortToNoLastingStock > 0;
  for (const x of c.shortages.closed)
    out.push(
      `${cap(theShortage(x.partName))} would close${nonePacked ? ', but none of these orders could be packed' : ''}.`,
    );
  for (const x of c.shortages.opened) {
    const lost = c.lostByPart.find((l) => l.partId === x.partId)?.orders ?? 0;
    const others = x.ordersBlocked - lost;
    const due = x.dueNowBlocked === 0 ? 'none due now' : `${count(x.dueNowBlocked)} due now`;
    const name = shortPartName(x.partName, true);
    out.push(
      others > 0
        ? `${name}: ${orders(others)} that cannot be packed yet for other reasons would also find them taken by orders ahead, so a new shortage opens, ${due}.`
        : `${name}: a new shortage opens, ${due}.`,
    );
  }
  return out;
}

/** (6) The two lists, folded under their counts. */
export const gainedListLabel = (n: number) => `${orders(n)} made ready`;
export const lostListLabel = (n: number) => `${orders(n)} made short`;
export const shortOfLine = (names: string[]) => `short of ${listed(names)}`;

/** (7) Only when the table's figure differs from this preview's: nothing is said when they are equal. */
export function comparisonSentence(p: ReceiptPreview): string | null {
  const e = p.conditionalEffect;
  if (!e || !e.computed) return null;
  const c = p.change;
  if (
    e.ordersGained === c.ordersGained &&
    e.ordersLost === c.ordersLost &&
    e.basketsGained === c.basketsGained &&
    e.basketsLost === c.basketsLost
  )
    return null;
  return p.lines.length === 1
    ? "The table's figure assumed packs that keep long enough for every order. This one uses the date you entered."
    : "The table's figure assumed packs that keep long enough for every order. This one uses the dates you entered.";
}

/** Above the lines of a shipment of several: everything recording it records, so nothing is recorded unseen. */
export const RECORDS_THESE_LINES = 'This receipt records these lines:';
/** One line that recording records: "117 packs of candy canes, expiring Sun 31 Dec 2028". */
export const recordsLine = (l: Pick<ReceiptPreviewLine, 'quantity' | 'partName' | 'expiryDate'>) =>
  `${quantityWithUnit(l.quantity, l.partName)}, expiring ${cellDate(l.expiryDate)}`;

/**
 * Where no ready order becomes short but the receipt opens one shortage of another ingredient for orders that are not
 * ready now, two sentences with different subjects, so the second never reads as going back on the first: "Every order
 * that is ready now stays ready." then, on a start that counts the shelf life's last day, "Separately, 15 orders
 * already waiting would also lack dark chocolate Santas: a new shortage opens, none due now." Null in every other case.
 */
export function noneShortButOpens(c: ReceiptChange): [string, string] | null {
  if (c.ordersLost !== 0 || c.shortages.opened.length !== 1) return null;
  const [x] = c.shortages.opened;
  if (x.ordersBlocked <= 0) return null;
  const due = x.dueNowBlocked === 0 ? 'none due now' : `${count(x.dueNowBlocked)} due now`;
  const waiting =
    x.ordersBlocked === 1 ? '1 order already waiting' : `${count(x.ordersBlocked)} orders already waiting`;
  return [
    NONE_BECOMES_SHORT,
    `Separately, ${waiting} would also lack ${shortPartName(x.partName, false)}: a new shortage opens, ${due}.`,
  ];
}

/** Every sentence of a preview, in its order, with the lists apart. */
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
    // The cost, then the one shortage the receipt opens for orders already waiting, said apart from it. The shortages
    // it closes come first in the list and are still said; only the opened one's own sentence goes.
    const apart = noneShortButOpens(c);
    out.push(...(apart ?? [costSentence(c)]));
    if (apart) shortages = shortages.slice(0, c.shortages.closed.length);
  }
  return [...out, ...moves, ...shortages];
}

export const recordLabel = (p: ReceiptPreview) =>
  p.change.ordersGained === 0 ? RECORD_ANYWAY : RECORD_RECEIPT;

// What can go wrong.
export const CHANGED_SINCE_PREVIEW = 'Changed since the preview: see what this changes again.';
export const planMoved = (was: string, now: string) =>
  `The board changed since this preview (plan ${was} is now ${now}). Nothing was recorded. See what this changes again before recording.`;
export const alreadyReceived = (time: string) =>
  `This shipment was received at ${time}. A shipment is received once in a workspace; the board already counts it.`;
export const READ_ONLY = 'Receipts are recorded in your own demo workspace.';
export const RESET = 'This workspace was reset: the shipment is expected again.';
export const BUSY = 'The workspace is busy with another change; try again.';
export const NOT_IN_DATA = 'This shipment is not in the data.';
export const notExpected = (status: string) =>
  `This shipment is marked ${status} in the data: it is not expected.`;
export const unreadable = (field: string) => `The receipt could not be read: ${field}.`;
export const quotaReached = (n: number) =>
  `This demo workspace has reached its ${count(n)} changes. Reset it to start again.`;
export const TOO_MANY = 'Too many requests; wait a moment.';
export const planNotMade = (first: string) =>
  `Nothing was recorded: the plan could not be made with this receipt.${first ? ` ${first}` : ''}`;

// After the receipt.
/**
 * The confirmation's first line: what the receipt did for the orders due now, from its own answer. "The 3 orders due now
 * that were short can be packed now; none due now is short." Where none due now was short, it says so.
 */
export function dueNowLead(c: Pick<ReceiptChange, 'gainedDueNow' | 'after'>): string {
  const freed = c.gainedDueNow;
  const still = c.after.dueNow.short;
  const orders = (n: number) => `${count(n)} ${n === 1 ? 'order' : 'orders'}`;
  if (freed === 0 && still === 0) return 'No order due now was short: the orders due now are as they were.';
  if (freed === 0)
    return `No further order due now became ready: ${orders(still)} due now ${still === 1 ? 'is' : 'are'} still short.`;
  const these =
    freed === 1
      ? 'The order due now that was short can be packed now'
      : `The ${orders(freed)} due now that were short can be packed now`;
  return still === 0
    ? `${these}; none due now is short.`
    : `${these}; ${orders(still)} due now ${still === 1 ? 'is' : 'are'} still short.`;
}

/**
 * "Recorded at 10:42 GMT: 117 packs of candy canes, expiring Sun 31 Dec 2028. The plan was made again ..." The receipt's
 * and the plan's ids are under it, behind "Details".
 */
export function recordedLine(receipt: ReceiptView, c: ReceiptChange, time: string, writes = false): string {
  const what =
    receipt.lines.length === 1
      ? `${quantityWithUnit(receipt.lines[0].quantity, receipt.lines[0].partName)}, expiring ${cellDate(receipt.lines[0].expiryDate)}`
      : `the shipment's ${count(receipt.lines.length)} lines`;
  const gained =
    c.ordersGained === 0
      ? 'no more orders ready'
      : `${count(c.ordersGained)} more ${c.ordersGained === 1 ? 'order' : 'orders'} ready`;
  // What became short is said of the orders that were ready, never "none short": orders may still be short.
  const lost =
    c.ordersLost === 0
      ? 'and no order that was ready became short'
      : c.ordersLost === 1
        ? 'and 1 that was ready became short'
        : `and ${count(c.ordersLost)} that were ready became short`;
  return (
    `Recorded at ${time}: ${what}. The plan was made again: ${gained}, ${lost}. ` +
    (writes ? addingLine(receipt.lines.length) : RECORDED_HERE_ONLY)
  );
}

/** The recorded line's last sentence where the receipt stays in this workspace's plan. */
export const RECORDED_HERE_ONLY =
  'Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes.';
/** Its last sentence where Contrast adds the receipt's lines to the product's inventory, one lot each. */
export const addingLine = (lines: number) =>
  `Nothing is released. Contrast is adding the packs to Supply Chain Orchestrator's inventory as ${lines === 1 ? 'a lot' : 'lots'}.`;
/** In the receipt's preview, where recording also adds its lines to the product's inventory. */
export const ADDS_TO_PRODUCT =
  "Recording also adds these packs to Supply Chain Orchestrator's inventory as a lot. A reset of this workspace takes the lot out again.";
export const addsToProduct = (lines: number) =>
  lines === 1
    ? ADDS_TO_PRODUCT
    : "Recording also adds these packs to Supply Chain Orchestrator's inventory, one lot for each line. A reset of this workspace takes the lots out again.";

/**
 * One received line: "Prairie Crunch Snacks, 117 packs of candy canes, expiring Sun 31 Dec 2028, received Fri 11 Dec
 * 2026". The receipt's id is under the list, behind "Details".
 */
export function receivedLine(receipt: ReceiptView, line: ReceiptView['lines'][number]): string {
  const label = receipt.label ? ` (${receipt.label})` : '';
  return `${receipt.supplierName}, ${quantityWithUnit(line.quantity, line.partName)}, expiring ${cellDate(line.expiryDate)}, received ${cellDate(receipt.receivedDate)}${label}`;
}
