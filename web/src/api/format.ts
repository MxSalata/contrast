// How the page writes dates, times, counts, percentages and part names.

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const DAY_MS = 86_400_000;

/** The calendar date of a supplied date or date-time: its first ten characters, never shifted by a time zone. */
export const dateOf = (value: string): string => value.slice(0, 10);

function dayNumber(value: string): number {
  const [y, m, d] = dateOf(value).split('-').map(Number);
  return Date.UTC(y, m - 1, d) / DAY_MS;
}

/** Whole days from one date to a later one: 2 from Wed 9 Dec to Fri 11 Dec. */
export const daysBetween = (from: string, to: string): number => dayNumber(to) - dayNumber(from);

function named(value: string): { weekday: string; day: number; month: string; year: number } {
  const [y, m, d] = dateOf(value).split('-').map(Number);
  const weekday = WEEKDAYS[new Date(Date.UTC(y, m - 1, d)).getUTCDay()];
  return { weekday, day: d, month: MONTHS[m - 1], year: y };
}

/** A date in a table cell, with its year: "Fri 11 Dec 2026". */
export function cellDate(value: string): string {
  const n = named(value);
  return `${n.weekday} ${n.day} ${n.month} ${n.year}`;
}

/** A date with its weekday and month and no year: "Wed 9 Dec". */
export function shortDate(value: string): string {
  const n = named(value);
  return `${n.weekday} ${n.day} ${n.month}`;
}

/** A day and month with no weekday and no year: "11 Dec". */
export function dayMonth(value: string): string {
  const n = named(value);
  return `${n.day} ${n.month}`;
}

/** The calendar date a number of days after a date, as YYYY-MM-DD. */
export function addDays(value: string, days: number): string {
  return new Date((dayNumber(value) + days) * DAY_MS).toISOString().slice(0, 10);
}

/**
 * A date inside a sentence: no year when it falls in the Monday-to-Sunday week of the planning date ("Wed 9 Dec"),
 * else with the year ("Mon 21 Dec 2026").
 */
export function sentenceDate(value: string, planningDate: string): string {
  const p = dayNumber(planningDate);
  // 1 Jan 1970 was a Thursday: day 0 is weekday 4, so (p + 3) % 7 counts the days since that week's Monday.
  const monday = p - ((p + 3) % 7);
  const v = dayNumber(value);
  return v >= monday && v <= monday + 6 ? shortDate(value) : cellDate(value);
}

/** A moment the server minted (`...Z`), as HH:MM on a 24-hour clock in the warehouse's time zone. */
export function clockTime(instant: string, timeZone: string): string {
  return new Intl.DateTimeFormat('en-GB', {
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
    timeZone,
  }).format(new Date(instant));
}

/** A moment the server minted, as HH:MM:SS in the warehouse's time zone: when a record was read. */
export function clockSeconds(instant: string, timeZone: string): string {
  return new Intl.DateTimeFormat('en-GB', {
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
    timeZone,
  }).format(new Date(instant));
}

/**
 * The short name of the time zone at that moment, made from the zone the answer gives: "EST" for America/New_York in
 * December. Where no short name is known, the offset from UTC is given instead ("GMT+1").
 */
export function zoneName(instant: string, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('en-US', { timeZone, timeZoneName: 'short' }).formatToParts(
    new Date(instant),
  );
  return parts.find((p) => p.type === 'timeZoneName')?.value ?? timeZone;
}

/** The time of a person's own action, with the zone's short name after it: "18:09 EST". */
export const actionTime = (instant: string, timeZone: string): string =>
  `${clockTime(instant, timeZone)} ${zoneName(instant, timeZone)}`;

/** A moment in full, in the warehouse's time zone: "Fri 11 Dec 2026, 16:09 EST". */
export function fullDateTime(instant: string, timeZone: string): string {
  // The day in the warehouse's zone as YYYY-MM-DD, then in the board's own date form.
  const day = new Intl.DateTimeFormat('en-CA', { timeZone }).format(new Date(instant));
  return `${cellDate(day)}, ${clockTime(instant, timeZone)} ${zoneName(instant, timeZone)}`;
}

/** A count with a comma between thousands: 1080 as "1,080". */
export const count = (n: number): string => n.toLocaleString('en-US');

/** A percentage given in tenths, with one decimal: 670 as "67.0%"; no data as "no data (0 of 0)". */
export function percent(p: { numerator: number; denominator: number; tenths: number | null }): string {
  if (p.tenths === null) return `no data (${p.numerator} of ${p.denominator})`;
  return `${(p.tenths / 10).toFixed(1)}%`;
}

/** Minutes and seconds left: 899 seconds as "14:59". */
export function minutesSeconds(seconds: number): string {
  const s = Math.max(0, Math.floor(seconds));
  return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
}

/** Words of a part's name that are names of their own and keep their capital: "Dark chocolate Santas". */
const PROPER_WORDS = new Set(['santa', 'santas']);

/**
 * The short name of a part: its name without the pack size in brackets, in sentence case. "Candy Canes (12 ct)" is
 * "Candy canes" at the start of a sentence and "candy canes" inside one; a name of its own keeps its capital ("dark
 * chocolate Santas").
 */
export function shortPartName(partName: string, atStart: boolean): string {
  const bare = partName
    .replace(/\s*\([^)]*\)\s*$/, '')
    .trim()
    .toLowerCase()
    .split(' ')
    .map((w) => (PROPER_WORDS.has(w) ? w.charAt(0).toUpperCase() + w.slice(1) : w))
    .join(' ');
  return atStart ? bare.charAt(0).toUpperCase() + bare.slice(1) : bare;
}

/**
 * How many pieces one unit of an ingredient holds, where its name gives a count: 12 for "Candy Canes (12 ct)", whose
 * units are packs of 12. Null where the name gives none.
 */
export function packSize(partName: string): number | null {
  const m = /\((\d+)\s*ct\)\s*$/i.exec(partName);
  return m ? Number(m[1]) : null;
}

/** The word for an ingredient's units: "packs" where its name gives a count, else the last word of its short name. */
export function unitsName(partName: string): string {
  return packSize(partName) !== null ? 'packs' : (shortPartName(partName, false).split(' ').pop() ?? '');
}

/**
 * A quantity of an ingredient with its unit: "440 packs of candy canes", "1 pack of candy canes"; "440 toffee" where the
 * name gives no count. Every figure of an ingredient in a sentence says it, so a later mention never reads as pieces.
 */
export function quantityWithUnit(quantity: number, partName: string): string {
  const name = shortPartName(partName, false);
  if (packSize(partName) === null) return `${count(quantity)} ${name}`;
  return `${count(quantity)} ${quantity === 1 ? 'pack' : 'packs'} of ${name}`;
}
