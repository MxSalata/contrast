import { describe, expect, it } from 'vitest';
import {
  addDays,
  quantityWithUnit,
  packSize,
  unitsName,
  cellDate,
  clockTime,
  count,
  dateOf,
  dayMonth,
  minutesSeconds,
  percent,
  sentenceDate,
  shortPartName,
} from './format';

describe('formats', () => {
  it('writes a cell date with its year and a supplied date-time by its first ten characters', () => {
    expect(cellDate('2026-12-11')).toBe('Fri 11 Dec 2026');
    expect(cellDate('2026-12-09 09:00:00')).toBe('Wed 9 Dec 2026');
    expect(dateOf('2026-12-09 23:30:00')).toBe('2026-12-09');
  });

  it('writes a day and month alone, and counts days across a month and a year end', () => {
    expect(dayMonth('2026-12-11')).toBe('11 Dec');
    expect(addDays('2026-12-11', 7)).toBe('2026-12-18');
    expect(addDays('2026-12-28', 5)).toBe('2027-01-02');
  });

  it('drops the year inside a sentence only within the planning date week', () => {
    expect(sentenceDate('2026-12-09 09:00:00', '2026-12-11')).toBe('Wed 9 Dec');
    expect(sentenceDate('2026-12-07', '2026-12-11')).toBe('Mon 7 Dec');
    expect(sentenceDate('2026-12-13', '2026-12-11')).toBe('Sun 13 Dec');
    expect(sentenceDate('2026-12-14', '2026-12-11')).toBe('Mon 14 Dec 2026');
    expect(sentenceDate('2026-12-21', '2026-12-11')).toBe('Mon 21 Dec 2026');
    expect(sentenceDate('2026-12-06', '2026-12-11')).toBe('Sun 6 Dec 2026');
  });

  it('writes a minted moment in the warehouse time zone on a 24-hour clock', () => {
    expect(clockTime('2026-12-11T14:12:00Z', 'America/New_York')).toBe('09:12');
    expect(clockTime('2026-12-12T04:05:00Z', 'America/New_York')).toBe('23:05');
  });

  it('writes counts, percentages and the countdown', () => {
    expect(count(1080)).toBe('1,080');
    expect(count(97)).toBe('97');
    expect(percent({ numerator: 185, denominator: 276, tenths: 670 })).toBe('67.0%');
    expect(percent({ numerator: 0, denominator: 0, tenths: null })).toBe('no data (0 of 0)');
    expect(minutesSeconds(900)).toBe('15:00');
    expect(minutesSeconds(59.6)).toBe('00:59');
    expect(minutesSeconds(-3)).toBe('00:00');
  });

  it('shortens a part name and sets its case by its place in the sentence', () => {
    expect(shortPartName('Candy Canes (12 ct)', true)).toBe('Candy canes');
    expect(shortPartName('Candy Canes (12 ct)', false)).toBe('candy canes');
    expect(shortPartName('Dark Chocolate Santas', true)).toBe('Dark chocolate Santas');
    expect(shortPartName('Dark Chocolate Santas', false)).toBe('dark chocolate Santas');
    expect(shortPartName('Gingerbread House Kit', false)).toBe('gingerbread house kit');
  });
});

describe('a quantity says its unit once', () => {
  it('reads packs of the count the name gives, said where a view first shows a quantity', () => {
    expect(packSize('Candy Canes (12 ct)')).toBe(12);
    expect(packSize('Gingerbread Cookies (10 ct)')).toBe(10);
    expect(packSize('Peppermint Bark (8 oz)')).toBeNull();
    expect(quantityWithUnit(440, 'Candy Canes (12 ct)')).toBe('440 packs of candy canes');
    expect(quantityWithUnit(1, 'Candy Canes (12 ct)')).toBe('1 pack of candy canes');
    expect(quantityWithUnit(1560, 'Peppermint Bark (8 oz)')).toBe('1,560 peppermint bark');
    expect(unitsName('Candy Canes (12 ct)')).toBe('packs');
    expect(unitsName('Gingerbread House Kit')).toBe('kit');
  });
});
