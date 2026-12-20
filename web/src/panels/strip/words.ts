// The words of the figures under the board, the supplier list and the dashboard's cell. Every figure in them is read
// from an answer (the board's figures or the workspace's rules and humidity); the strip types no number of its own.
import { actionTime, cellDate, count, dayMonth, percent } from '@/api/format';
import type { Percent } from '@/api/types';
import { CONTEST_TASK_WORDS } from '@/api/words';

export const STRIP_HEADING = 'Figures';
export const LOADING_FIGURES = 'Loading the figures with the board';
export const FIGURES_NOT_READ = 'The figures come with the board, and the board could not be read: ';
export const NO_FIGURES =
  'This answer holds no figures yet. They are calculated with the plan: try again to read the board once more.';

/** The tile titles, by figure id, used when an answer carries no label of its own. */
export const TILE_TITLES = {
  supplier_on_time: 'Suppliers on time',
  stock_inside_window: 'Stock too close to expiry to ship',
  orders_past_committed: 'Orders past their ship date',
  humidity: 'Humidity',
} as const;

export const LATE_DELIVERIES_BY_SUPPLIER = 'Late deliveries by supplier';
/** The humidity tile's link and the dashboard's link take the names of the contest's task rows. */
export const HUMIDITY_ALERTS = CONTEST_TASK_WORDS.humidity;
export const OLDER_THAN_THE_BOARD = 'older than the board';
export const NO_READINGS = 'no readings';
export const NO_FIGURE = 'not in this answer';
export const PAST_COMMITTED = 'past the committed date, released orders included';

/**
 * The yardsticks under each figure: what the figure is a part of, how it compares inside the data, and which way
 * is better. Every number in them is read from an answer; none is a target of its own.
 */
export const HIGHER_IS_BETTER = 'higher is better';
export const LOWER_IS_BETTER = 'lower is better';
/** "of 122,783 in stock", after the stock figure's units. */
export const ofInStock = (onHand: number): string => `of ${count(onHand)} in stock`;
/** "of 504 open orders", after the count of orders past their ship date. */
export const ofOpenOrders = (open: number): string => `of ${count(open)} open orders`;
/** "By supplier: 55.6% to 67.0%", the least and most often on time by the promised date. */
export const supplierRange = (worst: string, best: string): string => `By supplier: ${worst} to ${best}`;
/** "A damp spell: 80% or more for 3 h in a row", from the workspace's humidity rules. */
export const dampRule = (threshold: number, hours: number): string =>
  `A damp spell: ${threshold}% or more for ${count(hours)} h in a row`;

/** "5 in 10 units in stock expire too soon to ship": the stock figure's share out of ten, rounded half up. */
export const stockInTen = (n: number): string => `${n} in 10 units in stock expire too soon to ship`;

export const deliveries = (n: number): string => `${count(n)} deliveries`;
export const units = (n: number): string => `${count(n)} units`;
/** "51 lots expire by 31 Dec", the day and month kept together on one line. */
export const lotsExpire = (lots: number, by: string): string =>
  `${count(lots)} lots expire by ${dayMonth(by).replace(' ', '\u00a0')}`;
export const lateInTen = (n: number): string => `${n} in 10 late`;
export const lateInTenAgainstPromised = (n: number): string => `${lateInTen(n)} against the promised date`;
/**
 * "4 in 10 arrived late": the suppliers' tile's small line where the most often late supplier's line does not fit on
 * one line. The tile keeps "4 in 10 late against the promised date" as its explanation and description.
 */
export const lateInTenArrived = (n: number): string => `${n} in 10 arrived late`;
/**
 * The suppliers' tile's small line where the tile is wide enough for it on one line: the most often late supplier,
 * with its share late against the date it promised and against the date we asked for. Elsewhere the tile shows "4 in
 * 10 arrived late".
 */
export const mostOftenLateNote = (name: string, promised: string, asked: string): string =>
  `${name}: ${promised} after its promise · ${asked} after our date`;

/** "the 3-week rule" when the shelf life is a whole number of weeks, "the 10-day rule" otherwise. */
export function shelfRule(days: number): string {
  return days > 0 && days % 7 === 0 ? `the ${days / 7}-week rule` : `the ${days}-day rule`;
}

/** The two on-time lines of the suppliers' tile: the percentage, then what it is measured against and its count. */
export const BY_PROMISED = 'by the promised date';
export const BY_ASKED = 'by the date we asked';
export const onTimeFigure = (p: Percent): string => percent(p);
export const onTimeCount = (p: Percent): string => `(${count(p.numerator)})`;

/** "1 damp spell, 11 h, peak 86%", each part only when its figure is in the answer. */
export function humidityLine(spells: number | undefined, hours: number, peak: number | undefined): string {
  const parts: string[] = [];
  if (spells !== undefined) parts.push(`${count(spells)} damp ${spells === 1 ? 'spell' : 'spells'}`);
  parts.push(`${count(hours)} h`);
  if (peak !== undefined) parts.push(`peak ${peak}%`);
  return parts.join(', ');
}

/** The info button's accessible name. */
export const formulaButton = (title: string): string => `How ${title} is calculated`;

/**
 * The suppliers' formula in the tile's own names for its two dates, the figure the tile leads with first: the answer's
 * sentence says "the requested date" for what the tile calls the date we asked. Every other formula is the answer's own.
 */
export function tileFormula(id: string, formula: string, withPromised: boolean): string {
  if (id !== 'supplier_on_time') return formula;
  return withPromised
    ? 'Delivered shipments that arrived on or before the promised date, over delivered shipments; the second figure counts them against the date we asked'
    : 'Delivered shipments that arrived on or before the date we asked, over delivered shipments';
}

/** The popover's text: the formula, its id and the time it was calculated, in the warehouse's time zone. */
export function formulaText(
  formula: string,
  formulaId: string,
  calculatedAt: string,
  timeZone?: string,
): string {
  const sentence = formula.trim().replace(/\.$/, '');
  const when = timeZone ? `, calculated ${actionTime(calculatedAt, timeZone)}` : '';
  return `${sentence}. Formula ${formulaId}${when}.`;
}

// The dashboard's cell.
export const DASHBOARD = CONTEST_TASK_WORDS.dashboard;
export const PICTURE_CAPTION = 'Picture of the dashboard; install to open it';
export const PICTURE_TITLE = 'Picture of the IRIS BI dashboard';
export const PICTURE_ALT =
  'Picture of the IRIS BI dashboard Contrast warehouse: on-time deliveries by supplier, stock by time to expiry, ' +
  'ingredients short and damp spells.';
export const CLOSE = 'Close';

// The supplier list.
export const SUPPLIERS_SOURCE = 'Suppliers · from the supplied delivery history';
export const SUPPLIER_COLUMNS = [
  'Rank',
  'Supplier',
  'Delivered',
  'Late against the promised date',
  'Late against the date we asked for',
  'Overdue, not yet delivered',
] as const;
/** The columns in the order drawn, by their place above: wider than a phone, as named. */
export const COLUMN_ORDER = [0, 1, 2, 3, 4, 5] as const;
/** On a phone, late against the promised date straight after the supplier, before the count delivered. */
export const PHONE_COLUMN_ORDER = [0, 1, 3, 2, 4, 5] as const;

/**
 * The list's first line, from the all-suppliers row: the share of deliveries late against the promised date. The rows
 * come ranked by that share, most often late first (the API's description says so), so the first row is named too,
 * with both of its figures where the answer gives the second: late against the date it promised, and against the date
 * we asked for, since a supplier can be late by its own promise and on time by our date.
 */
export function allLateLine(
  allShare: string,
  worst: { name: string; share: string; requested?: string | null } | null,
): string {
  const line = `${allShare} of deliveries arrived after the supplier's promised date.`;
  if (!worst) return line;
  if (!worst.requested) return `${line} Most often late: ${worst.name}, ${worst.share}.`;
  return `${line} Most often late: ${worst.name}, ${worst.share} after the date it promised, ${worst.requested} after the date we asked for.`;
}

/** The list's subtitle: how many suppliers, how they are ranked, and the dates of the deliveries counted. */
export function suppliersSubtitle(suppliers: number, first: string, last: string): string {
  return (
    `The ${count(suppliers)} suppliers, ranked by the share of deliveries late against the date the supplier ` +
    `promised, most often late first. Delivered shipments from ${cellDate(first)} to ${cellDate(last)}.`
  );
}

export const MEANINGS: readonly { term: string; meaning: string }[] = [
  {
    term: 'Late against the promised date',
    meaning: 'delivered after the date the supplier promised to deliver.',
  },
  {
    term: 'Late against the date we asked for',
    meaning: 'delivered after the date we asked the supplier to deliver.',
  },
  {
    term: 'On time',
    meaning: 'delivered on that date or before it. A delivery on the day itself is on time.',
  },
  {
    term: 'Overdue, not yet delivered',
    meaning:
      'on its way, not received yet, and past the date the supplier promised to deliver, on the planning date.',
  },
];

/**
 * The foot: the ranking counts delivered shipments only, and the last column counts the overdue ones still on the
 * way. The count of shipments still on the way is said when the answer carries it; without it the sentence says the
 * same without a number, since the page never types one.
 */
/**
 * The list's last line: where its figures come from. Contrast counts the table from the product's supply shipment
 * records, and the product scores the same two figures with the two Business KPIs Contrast installs on its shipment
 * cube, whether or not their values are on the page.
 */
export const SOURCES_LINE =
  "Contrast counts these figures from Supply Chain Orchestrator's supply shipment records. Supply Chain Orchestrator " +
  'scores the same two figures with two Business KPIs, ContrastSupplierOnTimeCommitted and ' +
  'ContrastSupplierOnTimeRequested, on its cube SupplyShipmentCube.';

export function suppliersFoot(inTransit: number | undefined): string {
  const onTheWay = inTransit === undefined ? 'the shipments' : `the ${count(inTransit)}`;
  return (
    'The ranking counts delivered shipments only. ' +
    `Of ${onTheWay} still on the way, the last column counts those past the date the supplier promised. ` +
    'Each delivery is judged against the two dates on its own record.'
  );
}

/** A row's count of shipments still on the way past their promised date; empty when the answer does not carry it. */
export const overdueCell = (overdue: number | undefined): string =>
  overdue === undefined ? '' : count(overdue);

export const LOADING_SUPPLIERS = "Loading the suppliers' deliveries";
export const SUPPLIERS_NOT_BUILT =
  'The list is not in this answer yet: it is built with the plan. Close this, and open it again from the ' +
  'Suppliers on time card once the card shows its link.';
export const NO_SUPPLIERS =
  'No supplier has a delivered shipment in the supplied history, so nothing is ranked.';
export const ALL_SUPPLIERS = 'All suppliers';

/** Why Supply Chain Orchestrator's own figure could not be read, after "could not be read: ". */
export const PRODUCT_REASONS = {
  not_posted: 'the Business KPI is not set up in Supply Chain Orchestrator yet',
  no_answer: 'Supply Chain Orchestrator did not answer in time',
  product_error: 'Supply Chain Orchestrator answered with an error',
  no_deliveries: 'there are no delivered shipments to count',
} as const;

export type ProductReason = keyof typeof PRODUCT_REASONS;

/** One of the two Business KPI figures: its rounded value and when it was read, or why it was not. */
export interface ProductRead {
  value: number | null;
  readAt: string | null;
  reason: ProductReason | null;
}

// A reason this page does not know yet (added to the answer later) reads as an error, never as "undefined".
const reasonText = (r: ProductRead): string =>
  (r.reason ? PRODUCT_REASONS[r.reason as ProductReason] : undefined) ?? PRODUCT_REASONS.product_error;
const isRead = (r: ProductRead): r is ProductRead & { value: number; readAt: string } =>
  r.value !== null && r.readAt !== null;
const ROUNDING = 'Supply Chain Orchestrator shows whole percentages; Contrast shows one decimal.';

/**
 * The line under the meaning lines: Supply Chain Orchestrator's own Business KPIs for the same two figures, by the
 * promised date and by the date we asked, read when the board was read; when one or both could not be read, why.
 */
export function productLine(promised: ProductRead, asked: ProductRead, timeZone: string): string {
  const both = isRead(promised) && isRead(asked);
  if (both) {
    const at = promised.readAt > asked.readAt ? promised.readAt : asked.readAt;
    return (
      `Supply Chain Orchestrator's own Business KPIs: ${promised.value}% delivered by the promised date, ` +
      `${asked.value}% by the date we asked. Read at ${actionTime(at, timeZone)}. ${ROUNDING}`
    );
  }
  if (isRead(promised) || isRead(asked)) {
    const [read, other, readBy, otherBy] = isRead(promised)
      ? [promised, asked, 'the promised date', 'the date we asked']
      : [asked, promised, 'the date we asked', 'the promised date'];
    return (
      `Supply Chain Orchestrator's own Business KPIs: ${read.value}% delivered by ${readBy}. ` +
      `Read at ${actionTime(read.readAt as string, timeZone)}. ` +
      `The figure by ${otherBy} could not be read: ${reasonText(other)}. ${ROUNDING}`
    );
  }
  const head = "Supply Chain Orchestrator's own Business KPIs for the same two figures could not be read: ";
  if (reasonText(promised) === reasonText(asked)) return `${head}${reasonText(promised)}.`;
  return `${head}by the promised date, ${reasonText(promised)}; by the date we asked, ${reasonText(asked)}.`;
}

/** A late figure of the list: the count, then its percentage over the supplier's delivered count. */
export const lateCount = (p: Percent): string => count(p.numerator);
export const latePercent = (p: Percent): string => `(${percent(p)})`;

// One supplier's record, opened from its name in the list: its row's figures, then its shipments as the product's
// supply shipment records give them.
/** The name's accessible name in the list: what pressing it opens. */
export const openRecord = (name: string): string => `${name}: its deliveries`;
export const BACK_TO_RANKING = 'Back to the ranking';
export const LOADING_RECORD = "Loading the supplier's shipments";
export const RECORD_NOT_READ = "The supplier's shipments could not be read: ";
/** The record's figures, each the row's own, in the order the list's columns name them. */
export const RECORD_FIGURES = {
  delivered: 'Delivered',
  promised: 'Late against the promised date',
  asked: 'Late against the date we asked for',
  overdue: 'Overdue, not yet delivered',
} as const;
export const OVERDUE_HEADING = 'Overdue, not yet delivered';
export const NO_OVERDUE =
  'None: no shipment from this supplier is still on the way past the date it promised.';
export const DELIVERIES_HEADING = 'Deliveries, newest first';
export const SHIPMENT_COLUMNS = {
  shipment: 'Shipment',
  carried: 'Carried',
  asked: 'Date we asked for',
  promised: 'Date promised',
  delivered: 'Delivered',
  againstAsked: 'Against the date we asked for',
  againstPromised: 'Against the promised date',
  overdue: 'Days overdue',
} as const;
/** A shipment's id as the product's own sentences name it: its first eight characters ("43e9dae9"). */
export const shortShipmentId = (id: string): string => id.slice(0, 8);
/** Against one of the two dates: on time, or the days after it. */
export const againstDate = (daysLate: number): string =>
  daysLate === 0 ? 'on time' : `${count(daysLate)} ${daysLate === 1 ? 'day' : 'days'} late`;
export const daysOverdue = (days: number): string => `${count(days)} ${days === 1 ? 'day' : 'days'}`;
/** One line of a shipment: the quantity and the ingredient, by name where the data gives one. */
export const carriedLine = (quantity: number, partId: string, partName: string | null): string =>
  `${count(quantity)} × ${partName ?? partId}`;
/** Under the record: how it was read, and how many deliveries are listed when there are more than the answer holds. */
export function recordFoot(listed: number, total: number): string {
  const read =
    "Read from Supply Chain Orchestrator's supply shipment records by the rules the ranking counts by: each delivery " +
    'against the two dates on its own record, a delivery on the day itself on time.';
  return listed < total
    ? `${read} The newest ${count(listed)} of ${count(total)} deliveries are listed.`
    : read;
}
/** The record's heading figure lines: the count, and the share where the row gives one. */
export const recordShare = (p: Percent): string => `${count(p.numerator)} (${percent(p)})`;
