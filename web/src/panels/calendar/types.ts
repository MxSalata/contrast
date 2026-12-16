import type { operations } from '@/api/schema';

export type CalendarResponse = operations['getCalendar']['responses'][200]['content']['application/json'];
export type CalendarDay = CalendarResponse['days'][number];
/** A span of days by its first and last date. */
export interface DayFilter {
  from: string;
  to: string;
}
export const states = ['ready', 'short', 'no_lasting_stock', 'released'] as const;
