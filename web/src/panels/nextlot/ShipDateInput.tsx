// The ship date of the next lot's request, as a day, a month by its name and a year. A browser's own date field writes
// and reads a date in the order of the reader's locale (12/11/2026 is 11 December in one country and 12 November in
// another), while the page writes every date as "Fri 11 Dec 2026". Three lists with the month named take and show a date
// the same way in every locale, and the request's line under the form names the whole date with its weekday.
import { Group, NativeSelect } from '@mantine/core';
import * as N from './words';

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
/** How far ahead a ship date may be asked: the route refuses one more than 3,650 days after the planning date. */
const YEARS_AHEAD = 10;

const two = (n: number) => String(n).padStart(2, '0');

/** The number of days in a month of a year (month 1 to 12). */
export function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

/**
 * The date a change of one list gives, as YYYY-MM-DD: a day the new month does not have becomes that month's last day,
 * so 31 Jan with February chosen asks for 28 or 29 Feb, never 3 Mar.
 */
export function shipDateOf(year: number, month: number, day: number): string {
  return `${year}-${two(month)}-${two(Math.min(day, daysInMonth(year, month)))}`;
}

export function ShipDateInput({
  value,
  planningDate,
  onAsk,
}: {
  /** The request's ship date, YYYY-MM-DD. */
  value: string;
  /** The planning date, YYYY-MM-DD: the first year offered is its year. */
  planningDate: string;
  onAsk(shipDate: string): void;
}) {
  const [year, month, day] = value.split('-').map(Number);
  const firstYear = Math.min(Number(planningDate.slice(0, 4)), year);
  const lastYear = Math.max(Number(planningDate.slice(0, 4)) + YEARS_AHEAD, year);
  const years = Array.from({ length: lastYear - firstYear + 1 }, (_, i) => String(firstYear + i));
  const days = Array.from({ length: daysInMonth(year, month) }, (_, i) => String(i + 1));
  return (
    <fieldset className="nl-date" data-testid="next-lot-ship-date" data-value={value}>
      <legend className="nl-date-legend">{N.SHIP_DATE}</legend>
      <Group gap={6} wrap="nowrap">
        <NativeSelect
          aria-label={N.SHIP_DAY}
          value={String(day)}
          onChange={(e) => onAsk(shipDateOf(year, month, Number(e.currentTarget.value)))}
          data={days}
          className="nl-date-day"
        />
        <NativeSelect
          aria-label={N.SHIP_MONTH}
          value={String(month)}
          onChange={(e) => onAsk(shipDateOf(year, Number(e.currentTarget.value), day))}
          data={MONTHS.map((m, i) => ({ value: String(i + 1), label: m }))}
          className="nl-date-month"
        />
        <NativeSelect
          aria-label={N.SHIP_YEAR}
          value={String(year)}
          onChange={(e) => onAsk(shipDateOf(Number(e.currentTarget.value), month, day))}
          data={years}
          className="nl-date-year"
        />
      </Group>
    </fieldset>
  );
}
