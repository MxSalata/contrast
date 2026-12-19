// The words of the date cell: each order's committed ship date counted from the snapshot's day, so a manager reads
// "6 days overdue" or "Today" without working it out, with the calendar date beside it.
import { cellDate, count, dateOf, daysBetween, dayMonth, shortDate } from '@/api/format';

/** How a date cell is drawn: past, the snapshot's day, the next seven days, later, or a released order's date. */
export type DueWhen = 'overdue' | 'today' | 'soon' | 'later' | 'released';

export interface DueCell {
  /** Null before the planning date is known: the cell then reads the date in full, as before. */
  when: DueWhen | null;
  /** The cell's first words: "6 days overdue", "Today", "In 3 days", or the calendar date itself. */
  words: string;
  /** The day and month after the relative words ("5 Dec"); empty where the words are the date. */
  date: string;
  /** The date in full and its distance from the snapshot's day, shown on hover or tap; null with no planning date. */
  title: string | null;
}

export const DUE_TODAY = 'Today';
export const DUE_TOMORROW = 'Tomorrow';
/** The days relative words reach: from the eighth day on, the date is written as a date, as the tabs divide them. */
export const RELATIVE_DAYS = 7;

const days = (n: number) => `${count(n)} ${n === 1 ? 'day' : 'days'}`;

/** "1 day overdue", "6 days overdue". */
export const overdueBy = (n: number) => `${days(n)} overdue`;
/** "In 2 days" to "In 7 days". */
export const inDays = (n: number) => `In ${days(n)}`;

/** The tooltip: "Sat 5 Dec 2026, 6 days before the snapshot's day"; "Fri 11 Dec 2026, the snapshot's day". */
export function dueTitle(date: string, n: number): string {
  if (n === 0) return `${cellDate(date)}, the snapshot's day`;
  return `${cellDate(date)}, ${days(Math.abs(n))} ${n < 0 ? 'before' : 'after'} the snapshot's day`;
}

/** A date with its year only where the year is not the planning date's own. */
const withYear = (short: string, date: string, planningDate: string) =>
  dateOf(date).slice(0, 4) === dateOf(planningDate).slice(0, 4)
    ? short
    : `${short} ${dateOf(date).slice(0, 4)}`;

/**
 * The date cell of an order: chosen from two facts only, whether the order is released and the whole days from the
 * snapshot's day to its committed ship date. A released order is already on its way to packing, so it shows its date
 * as a date and is never called overdue.
 */
export function dueCell(
  committedShipDate: string,
  planningDate: string | undefined,
  released: boolean,
): DueCell {
  if (!planningDate) return { when: null, words: cellDate(committedShipDate), date: '', title: null };
  const n = daysBetween(planningDate, committedShipDate);
  const title = dueTitle(committedShipDate, n);
  const calendar = withYear(shortDate(committedShipDate), committedShipDate, planningDate);
  if (released) return { when: 'released', words: calendar, date: '', title };
  if (n > RELATIVE_DAYS) return { when: 'later', words: calendar, date: '', title };
  const date = withYear(dayMonth(committedShipDate), committedShipDate, planningDate);
  if (n < 0) return { when: 'overdue', words: overdueBy(-n), date, title };
  if (n === 0) return { when: 'today', words: DUE_TODAY, date, title };
  return { when: 'soon', words: n === 1 ? DUE_TOMORROW : inDays(n), date, title };
}

/** The cell as it reads on the page: "6 days overdue · 5 Dec", "Sat 19 Dec". */
export const dueText = (cell: DueCell) => (cell.date ? `${cell.words} · ${cell.date}` : cell.words);
