// The words of "See Monday": the link in the right column and the sheet it opens. Every figure and date in them comes
// from the answer of GET /days/next, or from the planning date the page already holds.
import { count, shortPartName } from '@/api/format';
import type { DayAheadResponse } from '@/api/types';

const WEEKDAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const MONTH_NAMES = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

function utcDay(date: string): Date {
  const [y, m, d] = date.slice(0, 10).split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d));
}

/** The weekday of a date, written in full: "Monday" for 2026-12-14. */
export const weekdayName = (date: string): string => WEEKDAY_NAMES[utcDay(date).getUTCDay()];

/** A date with its weekday and month in full and no year: "Friday 11 December". */
export function longDate(date: string): string {
  const day = utcDay(date);
  return `${WEEKDAY_NAMES[day.getUTCDay()]} ${day.getUTCDate()} ${MONTH_NAMES[day.getUTCMonth()]}`;
}

/**
 * The next working day after a date, as YYYY-MM-DD: the next day from Monday to Friday, as the server counts it. It
 * names the link before anything is asked; the sheet itself shows the date the answer gives.
 */
export function nextWorkingDay(date: string): string {
  const day = utcDay(date);
  do day.setUTCDate(day.getUTCDate() + 1);
  while (day.getUTCDay() === 0 || day.getUTCDay() === 6);
  return day.toISOString().slice(0, 10);
}

/** The link's words: "See Monday". */
export const linkName = (planningDate: string): string => `See ${weekdayName(nextWorkingDay(planningDate))}`;

/** The quiet line under the link. */
export const LINK_SUB = 'What waiting a day costs. Nothing is recorded.';

/** The sheet's title: "Monday 14 December, before anything arrives". */
export const sheetTitle = (date: string): string => `${longDate(date)}, before anything arrives`;

/** The line under the title. */
export const SHEET_LEAD =
  "Worked out now from this workspace's data, as it stands, for the planning date and for the next working day with nothing received in between.";

/** The table's caption, for a screen reader. */
export const TABLE_CAPTION = 'Orders due on each day: overdue or due that day.';

/** The column headings. */
export const COLUMNS = {
  day: 'Day',
  due: 'Due',
  ready: 'Ready',
  short: 'Short',
  noLastingStock: 'Stock expires too soon',
  released: 'Released',
} as const;

/** The first row's name: "Friday 11 December (today)". */
export const todayRow = (date: string): string => `${longDate(date)} (today)`;

/** The second row's name: "Monday 14 December, nothing received". */
export const nextRow = (date: string): string => `${longDate(date)}, nothing received`;

/** Names joined as a sentence lists them: "a", "a or b", "a, b or c". */
function either(names: string[]): string {
  if (names.length <= 1) return names.join('');
  return `${names.slice(0, -1).join(', ')} or ${names[names.length - 1]}`;
}

/** After the cost: the orders that fall due by the next day, which its row counts as well. */
function moreDue(answer: DayAheadResponse, day: string): string {
  const more = answer.next.due - answer.today.due;
  if (more <= 0) return '';
  return `; ${day}'s row also counts the ${count(more)} more ${more === 1 ? 'order that falls' : 'orders that fall'} due by then`;
}

/**
 * The sentence of what waiting costs, with the answer's figures, ending with what stays as it is: "Waiting until Monday
 * costs 11 of today's ready orders their gingerbread cookies; Monday's row also counts the 43 more orders that fall due
 * by then. Nothing here is recorded; the snapshot stays Friday 11 December." The second clause says why the next day's
 * Ready can be higher than today's although waiting costs ready orders.
 */
export function costSentence(answer: DayAheadResponse): string {
  const day = weekdayName(answer.next.date);
  const lost = answer.becomeShort;
  const parts = either(lost.parts.map((p) => shortPartName(p.partName, false))) || 'ingredients';
  const cost =
    lost.orders === 0
      ? `Waiting until ${day} makes no order that is ready today short.`
      : `Waiting until ${day} costs ${count(lost.orders)} of today's ready ${lost.orders === 1 ? 'orders its' : 'orders their'} ${parts}${moreDue(answer, day)}.`;
  return `${cost} Nothing here is recorded; the snapshot stays ${longDate(answer.today.date)}.`;
}

/** While the answer is worked out. */
export const WORKING = 'Working out the next working day';

/** When the answer did not come. */
export const NOT_WORKED_OUT = 'The next working day could not be worked out just now.';

/** The button that asks again. */
export const TRY_AGAIN = 'Try again';

/** The close button's name. */
export const CLOSE = 'Close';
