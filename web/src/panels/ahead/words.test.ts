import { describe, expect, it } from 'vitest';
import type { DayAheadResponse } from '@/api/types';
import {
  costSentence,
  linkName,
  longDate,
  nextRow,
  nextWorkingDay,
  sheetTitle,
  todayRow,
  weekdayName,
} from './words';

const day = (date: string, due: number, ready: number, short: number) => ({
  date,
  due,
  ready,
  short,
  noLastingStock: 0,
  released: 0,
});

const answer = (
  orders: number,
  parts: { partId: string; partName: string; orders: number }[],
): DayAheadResponse =>
  ({
    context: {} as DayAheadResponse['context'],
    today: day('2026-12-11', 97, 94, 3),
    next: day('2026-12-14', 140, 117, 23),
    becomeShort: { orders, orderIds: [], parts },
    recorded: false,
  }) as DayAheadResponse;

describe('the next working day', () => {
  it('skips Saturday and Sunday', () => {
    expect(nextWorkingDay('2026-12-11')).toBe('2026-12-14');
    expect(nextWorkingDay('2026-12-12')).toBe('2026-12-14');
    expect(nextWorkingDay('2026-12-13')).toBe('2026-12-14');
    expect(nextWorkingDay('2026-12-14')).toBe('2026-12-15');
    expect(nextWorkingDay('2026-12-31')).toBe('2027-01-01');
  });

  it('names the link after that day', () => {
    expect(linkName('2026-12-11')).toBe('See Monday');
    expect(linkName('2026-12-14')).toBe('See Tuesday');
  });

  it('writes dates with the weekday and month in full', () => {
    expect(weekdayName('2026-12-14')).toBe('Monday');
    expect(longDate('2026-12-11')).toBe('Friday 11 December');
    expect(todayRow('2026-12-11')).toBe('Friday 11 December (today)');
    expect(nextRow('2026-12-14')).toBe('Monday 14 December, nothing received');
    expect(sheetTitle('2026-12-14')).toBe('Monday 14 December, before anything arrives');
  });
});

describe('what waiting costs', () => {
  it('names the orders and the ingredient, then says nothing is recorded', () => {
    expect(
      costSentence(answer(11, [{ partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)', orders: 11 }])),
    ).toBe(
      "Waiting until Monday costs 11 of today's ready orders their gingerbread cookies; Monday's row also counts the 43 more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.",
    );
  });

  it('says one order in the singular', () => {
    expect(costSentence(answer(1, [{ partId: 'PART001', partName: 'Candy Canes (12 ct)', orders: 1 }]))).toBe(
      "Waiting until Monday costs 1 of today's ready orders its candy canes; Monday's row also counts the 43 more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.",
    );
  });

  it('lists several ingredients as a sentence does', () => {
    expect(
      costSentence(
        answer(5, [
          { partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)', orders: 4 },
          { partId: 'PART001', partName: 'Candy Canes (12 ct)', orders: 2 },
          { partId: 'PART011', partName: 'Honey Roasted Cashews (8 oz)', orders: 1 },
        ]),
      ),
    ).toBe(
      "Waiting until Monday costs 5 of today's ready orders their gingerbread cookies, candy canes or honey roasted cashews; Monday's row also counts the 43 more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.",
    );
  });

  it('says their ingredients when the answer names none', () => {
    expect(costSentence(answer(3, []))).toBe(
      "Waiting until Monday costs 3 of today's ready orders their ingredients; Monday's row also counts the 43 more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.",
    );
  });

  it('says so when waiting makes no ready order short', () => {
    expect(costSentence(answer(0, []))).toBe(
      'Waiting until Monday makes no order that is ready today short. Nothing here is recorded; the snapshot stays Friday 11 December.',
    );
  });
});
