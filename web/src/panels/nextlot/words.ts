// The next lot's own words. Every figure, date, id and name in them comes from the answer of GET /lots/next or the
// workspace's rules; none is typed here.
import { cellDate, count, shortPartName } from '@/api/format';
import type { LotView } from '@/api/types';
import * as W from '@/api/words';

export const HEADING = 'Next lot to use';
export const SOURCE = 'Stock · first to expire first';
export const CLOSE = 'Close';
export const LOADING = 'Asking for the next lot';
export const LOADING_INGREDIENTS = 'Loading the ingredients';
/** When neither the workspace nor the start order's evidence names an ingredient to ask about. */
export const NO_INGREDIENTS = 'No ingredient is listed for this workspace.';

/** "1 Jan 2027": a lot's expiry date, without its weekday or time. */
export const expiryDate = (expiry: string) => cellDate(expiry).replace(/^\w+ /, '');
/** The first eight characters of a lot's id; the whole id is its title text. */
export const shortLot = (lotId: string) => lotId.slice(0, 8);
const units = (n: number) => `${count(n)} ${n === 1 ? 'unit' : 'units'}`;

/** The request: "Gingerbread Cookies (10 ct) · 1 unit · ship Fri 11 Dec 2026", and the date asked when it was raised. */
export function requestLine(
  partName: string,
  quantity: number,
  shipDate: string,
  asked: string | null,
): string {
  const raised = asked ? ` (asked for ${cellDate(asked)}; an earlier date counts as the planning date)` : '';
  return `${partName} · ${units(quantity)} · ship ${cellDate(shipDate)}${raised}`;
}

/** The answer for one lot: "Use lot 7c6c1fec next: expires 4 Jan 2027, 29 units free in it." */
export const oneLot = (lotId: string, expiry: string, free: number) =>
  `Use lot ${shortLot(lotId)} next: expires ${expiryDate(expiry)}, ${units(free)} free in it.`;
/** The answer for a request that takes more than one lot. */
export const severalLots = (n: number) => `Use ${count(n)} lots, in this order:`;
/** One lot of that list: "Lot <lot>: <units> units from it, expires <date>". */
export const fromLot = (lotId: string, quantity: number, expiry: string) =>
  `Lot ${shortLot(lotId)}: ${units(quantity)} from it, expires ${expiryDate(expiry)}`;
/** The answer when the lots that may still ship hold some units, but fewer than asked. */
export const notEnough = (free: number, shortfall: number, quantity: number) =>
  `Not enough: the lots that may still ship hold ${units(free)}, ${count(shortfall)} short of ${count(quantity)}.`;
/** The answer when no lot may still ship, with the reason. */
export const noLot = (reason: string) => `No lot may still ship for this request: ${reason}.`;
export const NO_STOCK = 'there is no stock of this ingredient';

/** Why that lot: the first to expire among those that last long enough, and what those lots hold in all. */
export const whyFirst = (
  boundary: string,
  shelfLifeDays: number,
  freeEligible: number,
  lastDay: W.LastDay = 'counts',
) =>
  `First to expire among the lots that last ${lastDay === 'too_soon' ? 'past' : 'to'} ${expiryDate(boundary)} ` +
  `(${W.shelfLifeLabel(shelfLifeDays, lastDay)}). ` +
  `Those lots hold ${units(freeEligible)} free in all.`;
/** "21st": a day's number as an ordinal. */
export function ordinal(n: number): string {
  const tens = n % 100;
  const end = tens >= 11 && tens <= 13 ? 'th' : (['th', 'st', 'nd', 'rd'][n % 10] ?? 'th');
  return `${count(n)}${end}`;
}

/**
 * The two readings of the shelf life's last day side by side, where they take other lots: "Each reading of the 21st
 * day", a row each with the lot it takes and its expiry, the reading in force marked, and the lot that expires on
 * that day marked. Some read the rule one way and some the other, so whoever worked the answer out the other way finds
 * their lot here.
 */
export const readingsHeading = (shelfLifeDays: number) => `Each reading of the ${ordinal(shelfLifeDays)} day`;
export const READINGS_COLUMNS = ['Reading', 'Lot to use', 'Expires'] as const;
export const readingName = (r: W.LastDay) => (r === 'counts' ? 'Last day counts' : 'Last day does not count');
export const IN_FORCE = 'in force';
/** The mark on a lot whose expiry date is the last day itself. */
export const onTheLastDay = (shelfLifeDays: number) => `expires on the ${ordinal(shelfLifeDays)} day`;
/** A lot a reading takes, as the answer gives it. */
type ReadingLot = { lotId: string; expiry?: string | null };
/**
 * What a reading takes, lot by lot, so a mark can follow the lot it is about: its lots in order, each after a
 * comma but the first; with too few, the first and then how many short; with none, that none may. `lot` is the lot an
 * item names, or null for the words after it.
 */
export function readingLotItems(r: {
  result: 'covered' | 'not_enough' | 'none_free';
  lot: ReadingLot | null;
  picks: ReadingLot[];
  shortfall: number;
}): { lot: ReadingLot | null; text: string }[] {
  if (r.result === 'covered' && r.picks.length > 1)
    return r.picks.map((p, i) => ({ lot: p, text: `${i ? ', ' : ''}${shortLot(p.lotId)}` }));
  if (!r.lot) return [{ lot: null, text: 'No lot may still ship' }];
  const first = { lot: r.lot, text: shortLot(r.lot.lotId) };
  return r.result === 'not_enough' ? [first, { lot: null, text: `, ${count(r.shortfall)} short` }] : [first];
}
/** What a reading takes, as one line: "d205327a, 7c6c1fec", "7c6c1fec, 67 short" or "No lot may still ship". */
export const readingLots = (r: Parameters<typeof readingLotItems>[0]): string =>
  readingLotItems(r)
    .map((i) => i.text)
    .join('');
/** The first lot's expiry; "1 Jan 2027 first" where the reading takes several lots. */
export const readingExpiry = (expiry: string, several: boolean) =>
  several ? `${expiryDate(expiry)} first` : expiryDate(expiry);

/**
 * How the answer's free units agree with the board, for an ingredient an open shortage names: "Free means not reserved
 * by a release. Today's plan uses all 70 usable candy canes by queue position 89; later orders that need them
 * are short." Without the board's usable count the count is left out.
 */
export const freeMeans = (r: { partName: string; position: number; usableUnits: number | null }) =>
  'Free means not reserved by a release. ' +
  `Today's plan uses all ${r.usableUnits === null ? '' : `${count(r.usableUnits)} `}usable ` +
  `${shortPartName(r.partName, false)} by queue position ${count(r.position)}; later orders that need them are short.`;
/** Which lots may still ship, for an answer that has none or too few. */
export const lastTo = (boundary: string, shelfLifeDays: number, lastDay: W.LastDay = 'counts') =>
  `A lot may still ship if it lasts ${lastDay === 'too_soon' ? 'past' : 'to'} ${expiryDate(boundary)} ` +
  `(${W.shelfLifeLabel(shelfLifeDays, lastDay)}).`;

/** A count of lots passed over for one reason, inside the "no lot" sentence: "3 lots too close to expiry to ship". */
const REASONS: Partial<Record<LotView['status'], string>> = {
  expired: 'expired',
  no_expiry: 'with no expiry date',
  shelf_life_too_short: 'too close to expiry to ship',
  empty: 'empty',
  fully_reserved: 'reserved for released orders',
};
export const reasonCount = (status: LotView['status'], n: number) =>
  `${count(n)} ${n === 1 ? 'lot' : 'lots'} ${REASONS[status] ?? status}`;

/** The lots passed over: their heading, columns and the line when there are none. */
export const PASSED_OVER = 'Lots passed over';
export const PASSED_OVER_ORDER = 'first to expire first';
export const PASSED_OVER_COLUMNS = [
  'Expires · lot',
  'On the shelf',
  'Free',
  'Why it was passed over',
] as const;
export const NONE_PASSED_OVER = 'No lot of this ingredient was passed over.';
/** An expired lot's units, in place of its free units. */
export const expiredUnits = (n: number) => `${count(n)} expired`;
/** The one folded line that counts the empty lots passed over, and each of them once it is opened. */
export const emptyLots = (n: number) => `${count(n)} empty ${n === 1 ? 'lot' : 'lots'}`;
export const emptyLot = (lotId: string, expiry: string | null) =>
  expiry ? `Lot ${shortLot(lotId)}, expires ${expiryDate(expiry)}` : `Lot ${shortLot(lotId)}, no expiry date`;

/** The form for another request. */
export const ANOTHER_REQUEST = 'Another request';
export const INGREDIENT = 'Ingredient';
export const QUANTITY = 'Quantity';
export const SHIP_DATE = 'Ship date';
export const SHIP_DAY = 'Ship date: day';
export const SHIP_MONTH = 'Ship date: month';
export const SHIP_YEAR = 'Ship date: year';

/** The address of the same answer on the API. */
export const SAME_FROM_API = 'The same answer from the API:';
/** Beside that address: the same call on the instance's API page, which names each field of the answer. */
export const OPEN_IN_API_PAGE = 'Open in the API page';
