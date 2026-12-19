import { describe, expect, it } from 'vitest';
import { practiceStep } from './practiceFit';

// The three sentences as drawn at the body's size: about 200, 290 and 150 px.
const SENTENCES = [200, 290, 150];

describe("the practice line's form on a one-row second line", () => {
  it('stays whole where the row has room for all three sentences', () => {
    expect(practiceStep(700, SENTENCES)).toBe(0);
    expect(practiceStep(648, SENTENCES)).toBe(0);
  });

  it('leaves the middle sentence out first, then the last one', () => {
    expect(practiceStep(647, SENTENCES)).toBe(1);
    expect(practiceStep(358, SENTENCES)).toBe(1);
    expect(practiceStep(357, SENTENCES)).toBe(2);
    expect(practiceStep(208, SENTENCES)).toBe(2);
  });

  it('goes from whole to the first sentence alone where the line has no last sentence', () => {
    expect(practiceStep(498, [200, 290])).toBe(0);
    expect(practiceStep(497, [200, 290])).toBe(2);
  });

  it('wraps where not even the first sentence fits, and stays whole while nothing is measured yet', () => {
    expect(practiceStep(207, SENTENCES)).toBe('wrap');
    expect(practiceStep(-40, SENTENCES)).toBe('wrap');
    expect(practiceStep(207, [200, 290])).toBe('wrap');
    expect(practiceStep(900, [])).toBe(0);
    expect(practiceStep(900, [0, 0, 0])).toBe(0);
  });
});
