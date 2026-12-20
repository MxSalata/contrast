// The words of "All 9": beside "Show me one", every order ready now that becomes short if a shipment is received, by
// its ship date, with the span of their ship dates, whether any is due now, and the list as text for the clipboard.
// Above the list, when the first of them ships and the deliveries of the ingredient they lack expected before that day.
// Every figure and date comes from the answer's list of those orders or from the calendar's answer; nothing here holds
// one.
import { cellDate, count, packSize, shortPartName, unitsName } from '@/api/format';
import type { OrderList } from '@/api/types';
import type { CalendarResponse } from '@/panels/calendar/types';
import { listDate } from './OrderListView';

type Order = OrderList['orders'][number];

/** The button beside "Show me one": "All 9". */
export const allLostButton = (total: number) => `All ${count(total)}`;
/** The button's name for a reader of words: "All 9 orders ready now that become short". */
export const allLostName = (total: number) =>
  total === 1
    ? 'All 1 order ready now that becomes short'
    : `All ${count(total)} orders ready now that become short`;
/** The list's name, as its caption: "Ready now, short if the late 440 are received, by ship date". */
export const allLostCaption = (shipment: string) =>
  `Ready now, short if ${shipment} are received, by ship date`;

/** The table's column heads. */
export const ALL_LOST_HEADS = {
  store: 'Store',
  position: 'Queue',
  ships: 'Ships',
  baskets: 'Baskets',
  shortOf: 'Short of',
  orderId: 'Order id',
} as const;

/** The orders in ship-date order, and by queue place within a day. */
export const byShipDate = (orders: readonly Order[]): Order[] =>
  [...orders].sort(
    (a, b) => a.committedShipDate.localeCompare(b.committedShipDate) || a.position - b.position,
  );

/** Whether an order is due now: overdue or due today against the planning date. */
export const isDueNow = (o: Order) => o.dueGroup === 'overdue' || o.dueGroup === 'today';

/** What an order lacks once the shipment is in: "Gingerbread cookies", or each ingredient joined by commas. */
export const lacksOf = (o: Order) => o.shortOf.map((p, i) => shortPartName(p.partName, i === 0)).join(', ');

/**
 * The id as the page shows it in a cell: its first eight characters, as the order's record shows it; the copied list
 * holds it whole.
 */
export const shortOrderId = (orderId: string) => orderId.slice(0, 8);

/**
 * Above the list, from the orders themselves: "The 9 ship from Sun 27 Dec to Sat 2 Jan 2027. None is due now." Where
 * they all ship on one day: "The 9 all ship on Sun 27 Dec."; for one order: "It ships on Sun 27 Dec. It is not due
 * now." Where some are due now, the second sentence says how many.
 */
export function allLostSpan(orders: readonly Order[], planningDate: string): string {
  const sorted = byShipDate(orders);
  const n = sorted.length;
  if (n === 0) return '';
  const first = listDate(sorted[0].committedShipDate, planningDate);
  const last = listDate(sorted[n - 1].committedShipDate, planningDate);
  const span =
    n === 1
      ? `It ships on ${first}.`
      : first === last
        ? `The ${count(n)} all ship on ${first}.`
        : `The ${count(n)} ship from ${first} to ${last}.`;
  const due = sorted.filter(isDueNow).length;
  const dueLine =
    n === 1
      ? due === 1
        ? 'It is due now.'
        : 'It is not due now.'
      : due === 0
        ? 'None is due now.'
        : due === n
          ? `All ${count(n)} are due now.`
          : due === 1
            ? '1 is due now.'
            : `${count(due)} are due now.`;
  return `${span} ${dueLine}`;
}

/**
 * The first line above the list, from the orders themselves: "The first of these 9 ships on Thu 24 Dec." For one order:
 * "This order ships on Thu 24 Dec."
 */
export function firstShipsLine(orders: readonly Order[], planningDate: string): string {
  const sorted = byShipDate(orders);
  if (sorted.length === 0) return '';
  const first = listDate(sorted[0].committedShipDate, planningDate);
  return sorted.length === 1
    ? `This order ships on ${first}.`
    : `The first of these ${count(sorted.length)} ships on ${first}.`;
}

/** The ingredient every order lacks, where each lacks one and the same one; otherwise none. */
export function lackedPart(orders: readonly Order[]): { partId: string; partName: string } | null {
  const first = orders[0]?.shortOf[0];
  if (!first) return null;
  const same = orders.every((o) => o.shortOf.length === 1 && o.shortOf[0].partId === first.partId);
  return same ? { partId: first.partId, partName: first.partName } : null;
}

/** The shipments on their way, as the calendar's answer lists them. */
type Shipment = CalendarResponse['shipments'][number];

/**
 * The deliveries of an ingredient expected before a day: how many, how much of it they carry, and how many are past
 * their promised date (the calendar's own words for a late shipment, whatever the workspace counts as overdue).
 */
export type ExpectedBefore = { shipments: number; quantity: number; pastPromised: number };

/**
 * From the calendar's shipments on their way (shipped, not received in this workspace), those that carry the ingredient
 * and are expected on a day before the given one, by the day the answer gives each. None where a shipment that carries
 * it has no expected day, since then whether it comes before cannot be said.
 */
export function expectedBefore(
  shipments: readonly Shipment[],
  partId: string,
  before: string,
): ExpectedBefore | null {
  const carrying = shipments.filter((s) => s.lines.some((l) => l.partId === partId));
  if (carrying.some((s) => !s.day)) return null;
  const early = carrying.filter((s) => s.day! < before);
  return {
    shipments: early.length,
    quantity: early.reduce(
      (n, s) => n + s.lines.filter((l) => l.partId === partId).reduce((m, l) => m + l.quantity, 0),
      0,
    ),
    pastPromised: early.filter((s) => s.pastCommitted).length,
  };
}

/** A quantity of an ingredient in its unit: "2,541 packs", "1 pack"; "40 toffee" where the name gives no count. */
const quantityOf = (quantity: number, partName: string) =>
  packSize(partName) !== null
    ? `${count(quantity)} ${quantity === 1 ? 'pack' : 'packs'}`
    : `${count(quantity)} ${unitsName(partName)}`;

/**
 * The second line above the list: "Before then, 11 deliveries of gingerbread cookies are expected, 2,541 packs:
 * expected, not stock. 1 of them is past its promised date." Where none is expected before the first ship date: "No delivery of
 * gingerbread cookies is expected before then." It says what is on its way and never that it makes the orders whole.
 */
export function beforeThenLine(e: ExpectedBefore, partName: string): string {
  const name = shortPartName(partName, false);
  if (e.shipments === 0) return `No delivery of ${name} is expected before then.`;
  const qty = quantityOf(e.quantity, partName);
  const head =
    e.shipments === 1
      ? `Before then, 1 delivery of ${name} is expected, ${qty}: expected, not stock.`
      : `Before then, ${count(e.shipments)} deliveries of ${name} are expected, ${qty}: expected, not stock.`;
  const late =
    e.pastPromised === 0
      ? ''
      : e.shipments === 1
        ? ' It is past its promised date.'
        : e.pastPromised === 1
          ? ' 1 of them is past its promised date.'
          : ` ${count(e.pastPromised)} of them are past their promised date.`;
  return head + late;
}

/**
 * The name of the box around the list's table where it scrolls sideways (a narrow phone): its own, so that it is never
 * mistaken for the list's region, which carries the caption.
 */
export const ALL_LOST_BOX = 'The list of orders, scrolls sideways';

/** The copy button, and what it says once pressed. */
export const COPY_LIST = 'Copy the list';
export const LIST_COPIED = 'Copied. Paste it into a message or a spreadsheet.';
export const LIST_COPY_REFUSED = 'This browser did not let the page copy: select the list below and copy it.';
/** The name of the field that shows the list where the browser refused to copy it. */
export const LIST_TEXT_LABEL = 'The list as text';

/**
 * The list as text for the clipboard: the caption, the sentence above the list, then one line per order, its fields
 * separated by tabs so that it pastes into a spreadsheet as columns; the ship date with its year and the whole order
 * id, so that each order can be found again in the product.
 */
export function allLostText(p: { shipment: string; orders: readonly Order[]; planningDate: string }): string {
  const H = ALL_LOST_HEADS;
  const lines = [
    `${allLostCaption(p.shipment)}.`,
    allLostSpan(p.orders, p.planningDate),
    [H.store, H.position, H.ships, H.baskets, H.shortOf, H.orderId].join('\t'),
    ...byShipDate(p.orders).map((o) =>
      [
        o.customerName,
        String(o.position),
        cellDate(o.committedShipDate),
        String(o.remainingBaskets),
        lacksOf(o),
        o.orderId,
      ].join('\t'),
    ),
  ];
  return `${lines.join('\n')}\n`;
}
