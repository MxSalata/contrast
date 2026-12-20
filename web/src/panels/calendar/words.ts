// The calendar's own words, and those of the switch and the date filter beside the board's table. Every figure, date
// and name in them is passed in from the answer; none is typed here. The state names, "Overdue" and "Read again" are
// the board's own, from the page's words.
import { count, quantityWithUnit } from '@/api/format';

export const ORDER_VIEW = 'Order view';
export const TABLE = 'Table';
export const CALENDAR = 'Calendar';
export const CALENDAR_LABEL = 'Order calendar';
export const NOT_READ = 'The calendar could not be read.';
export const LOADING = 'Loading calendar';
export const BEYOND_WINDOW = 'Beyond window';
export const TODAY = 'Today';
export const INGREDIENT = 'Ingredient';
export const ALL_INGREDIENTS = 'All ingredients';
export const NO_OPEN_ORDERS = 'No open orders in this plan.';
export const SHIPMENTS_BY_DATE =
  'Undelivered shipments by expected date, or promised date when no expected date is given';
export const EARLIER_ARRIVALS = 'Earlier arrivals or date unknown:';
export const KEYS = 'Left and right move between days. Enter picks a day. Home goes to today.';
/** In the place of the keys on a screen with no keyboard and no pointer that hovers: a phone or a tablet. */
export const TAP_A_DAY = 'Tap a day to see its orders.';
export const COLUMN_KEY =
  'Each column: the orders due that day, stacked by state, with their count over the bar and the date under it; with an ingredient chosen, a ringed figure under the date counts those that wait for it.';
/**
 * The board's tab's days, marked by a line along the top of their columns: the calendar always draws the whole window,
 * so the tab says where to look rather than what is drawn. "Next 7 days: 12 Dec to 18 Dec, marked along the top."
 */
export const tabDays = (tab: string, range: string) => `${tab}: ${range}, marked along the top.`;
/** The key to the marks above the days: its heading, then each mark drawn beside its words. */
export const MARKS_ABOVE = 'Marks above the days:';
export const MARK_SHIPMENT = 'an undelivered shipment on its expected day';
export const MARK_SHORT = 'carries a short ingredient';
export const MARK_LATE = 'past its date and not received';
/** The line along the top of the board's tab's days, in the key beside the marks it sits over. */
export const MARK_TAB = "a line along the top: the board's tab's days";
export const DAY_YOU_PICKED = 'The day you picked';
export const SHIPMENTS_BY_DAY = 'Undelivered shipments for these ingredients expected by this day';
export const BY_STORE = 'By store';
export const STORES_CAPTION = 'Orders due by store and day, coloured by worst state';
export const STORE = 'Store';
export const DAYS_CAPTION = 'Calendar orders and baskets by day';
export const DAY = 'Day';
export const ORDERS = 'Orders';
export const BASKETS = 'Baskets';
export const WAITING_COLUMN = 'Orders waiting for this ingredient';
export const DATE_UNKNOWN = 'Date unknown';
export const NOT_STOCK = 'Expected shipments are not stock.';
export const DAY_NOT_READ = 'The orders for this day could not be read.';
export const PLAN_CHANGED = 'The plan changed. Read the board again.';
export const CLEAR_FILTER = ': clear the filter';
export const READING_DAY = 'Reading the orders for this day';
export const TILE_SIZE_BASKETS = 'Tile size: baskets.';
export const TILE_SIZE_PACKS = 'Tile size: packs.';
/** Under the day's map: the orders whose tiles are too small to show their stores' names whole. */
export const NAMED_BELOW = 'Tiles too small for their names:';
/** Under the day's shipments: those whose tiles are too small to draw. */
export const NOT_IN_MAP = 'Too small to draw in the map:';

/** A day, or the first and last day of a span, already written as dates. */
export const dayRange = (from: string, to: string) => (from === to ? from : `${from} to ${to}`);
const counted = (n: number, one: string, many: string) => `${count(n)} ${n === 1 ? one : many}`;
export const orders = (n: number) => counted(n, 'order', 'orders');
export const baskets = (n: number) => counted(n, 'basket', 'baskets');
export const ordersAndBaskets = (o: number, b: number) => `${orders(o)} · ${baskets(b)}`;
export const openOrders = (o: number, b: number) =>
  `${counted(o, 'open order', 'open orders')} · ${baskets(b)}`;
export const partLine = (p: {
  orders: number;
  partName: string;
  baskets: number;
  shipments: number;
  packs: number;
}) =>
  `${orders(p.orders)} waiting for ${p.partName} · ${baskets(p.baskets)} · ` +
  `${counted(p.shipments, 'undelivered shipment', 'undelivered shipments')} · ${quantityWithUnit(p.packs, p.partName)}`;
export const packs = (n: number) => counted(n, 'pack', 'packs');
/** A name as the start of a sentence of its own: its full stop added, unless the name ends with one (Co.). */
const named = (name: string) => (/[.!?]$/.test(name) ? name : `${name}.`);
export const shipmentHint = (
  supplierName: string,
  lines: { partName: string; quantity: number }[],
  day: string | null,
) =>
  `${named(supplierName)} ${lines.map((l) => quantityWithUnit(l.quantity, l.partName)).join('; ')}. ` +
  `${day ?? DATE_UNKNOWN}. ${NOT_STOCK}`;
export const lines = (items: { partName: string; quantity: number }[]) =>
  items.map((l) => quantityWithUnit(l.quantity, l.partName)).join(', ');
export const waiting = (n: number) => `${count(n)} waiting`;
export const dayWhen = (today: boolean, overdue: boolean) => (today ? ', today' : overdue ? ', overdue' : '');
export const dayLabel = (range: string, n: number, today: boolean, overdue: boolean, shipments = 0) =>
  `${range}: ${orders(n)}${dayWhen(today, overdue)}` +
  (shipments ? `; ${counted(shipments, 'undelivered shipment', 'undelivered shipments')} expected` : '');
export const dayPicked = (range: string) => `${DAY_YOU_PICKED}: ${range}`;
export const stateLine = (state: string, o: number, b: number) => `${state}: ${ordersAndBaskets(o, b)}`;
export const stateFigure = (state: string, n: number) => `${state}: ${count(n)}`;
export const waitFirst = (n: number, partName: string) =>
  `${orders(n)} ${n === 1 ? 'waits' : 'wait'} first for ${partName}`;
export const showThese = (n: number) => `Show ${n === 1 ? 'this 1' : `these ${count(n)}`} in the table`;
export const storeHint = (n: number, state: string) => `${orders(n)}. ${state}`;
export const stateOrders = (state: string) => `${state} orders`;
export const after = (date: string) => `After ${date}:`;
export const due = (range: string) => `Due ${range}`;
/** The day's map of orders: its name, and what a screen reader is told it is beside. */
export const dayMapLabel = (range: string) => `Orders due ${range}, by state`;
export const dayMapAlternative = (n: number) =>
  `Each tile is one order, sized by its baskets. "${showThese(n)}" lists the same orders with all their details.`;
/** A tile's name: the store, its baskets and its state, with its queue position where the store has two that day. */
export const orderTile = (store: string, position: number | null, n: number, state: string) =>
  `${store}${position === null ? '' : `, queue ${position}`}, ${baskets(n)}, ${state}`;
/** An order listed under the map: its store, its queue position where the store has two that day, and its baskets. */
export const namedOrder = (store: string, position: number | null, n: number) =>
  `${store}${position === null ? '' : `, queue ${position}`}, ${baskets(n)}`;
export const orderHint = (store: string, position: number, n: number, state: string) =>
  `${store}, queue ${position}. ${baskets(n)}. ${state}.`;
/** Whether an undelivered shipment is late, in words: the dashed border is never the only sign. */
export const shipmentLate = (pastCommitted: boolean, pastEta: boolean) =>
  pastCommitted ? 'past its promised date' : pastEta ? 'past its expected date' : null;
export const promised = (date: string | null) => (date ? `promised ${date}` : 'no promised date');
/** A shipment tile's name: the supplier, what it carries of the day's ingredients, its promised date and lateness. */
export const shipmentTile = (
  supplier: string,
  carried: string,
  promisedDate: string | null,
  late: string | null,
) => [supplier, carried, promised(promisedDate), ...(late ? [late] : [])].join(', ');
const sentence = (s: string) => `${s.charAt(0).toUpperCase()}${s.slice(1)}.`;
export const shipmentTileHint = (
  supplier: string,
  carried: string,
  promisedDate: string | null,
  expectedDate: string | null,
  late: string | null,
) =>
  [
    named(supplier),
    `${carried}.`,
    sentence(promised(promisedDate)),
    ...(expectedDate ? [`Expected ${expectedDate}.`] : []),
    ...(late ? [sentence(late)] : []),
    NOT_STOCK,
  ].join(' ');
