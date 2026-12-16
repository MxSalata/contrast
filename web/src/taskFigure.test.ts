// A contest task's figure, split for the row that shows its number large: never a clock time's hour.
import { describe, expect, it } from 'vitest';
import { splitFigure } from './taskFigure';

describe("a contest task's figure", () => {
  it('takes no number from a clock time, so live weather with no damp spell has no large figure', () => {
    expect(splitFigure('no damp spell (live, 20:00)')).toBeNull();
    expect(splitFigure('no damp spell (live, 08:30)')).toBeNull();
    expect(splitFigure('no damp spell (live, 9:05)')).toBeNull();
  });

  it('still takes the hours of a damp spell beside its source', () => {
    expect(splitFigure('damp spell, 11 hours (replay)')).toEqual({
      before: 'damp spell',
      join: ', ',
      number: '11 hours',
      after: ' (replay)',
    });
    expect(splitFigure('damp spell now, 1 hour (live, 20:00)')).toEqual({
      before: 'damp spell now',
      join: ', ',
      number: '1 hour',
      after: ' (live, 20:00)',
    });
  });

  it('still takes a percentage with its decimals', () => {
    expect(splitFigure('40.4% late against the promised date')).toEqual({
      before: '',
      join: '',
      number: '40.4%',
      after: ' late against the promised date',
    });
    expect(splitFigure('1,234 orders')).toEqual({ before: '', join: '', number: '1,234', after: ' orders' });
  });
});
