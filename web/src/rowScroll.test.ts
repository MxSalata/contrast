import { describe, expect, it } from 'vitest';
import { rowScroll, type RowPlace } from '@/rowScroll';

/** A desktop window of 1280 by 800, the page's header ending at 93 and the table's head 36 tall under it. */
const desk = (p: Partial<RowPlace>): RowPlace => ({
  top: 400,
  bottom: 436,
  pageHeader: 93,
  tableHead: 36,
  width: 1280,
  height: 800,
  scrollY: 0,
  ...p,
});

describe("the row of the order the answer's window shows", () => {
  it('stays where it is when it is already whole on the screen, under the header and the table head', () => {
    expect(rowScroll(desk({}))).toBeNull();
    // Near the foot of the screen, and of the board, at scroll 200: the page does not move to its end.
    expect(rowScroll(desk({ top: 760, bottom: 796, scrollY: 200 }))).toBeNull();
  });

  it('comes 120 px under the header and the table head when it is out of sight', () => {
    expect(rowScroll(desk({ top: 900, bottom: 936, scrollY: 100 }))).toBe(100 + 900 - (93 + 36 + 120));
    // Cut by the screen's foot: brought up the same way (the browser stops at the page's end).
    expect(rowScroll(desk({ top: 780, bottom: 816, scrollY: 200 }))).toBe(200 + 780 - (93 + 36 + 120));
    // Under the table's head: brought down to the same place.
    expect(rowScroll(desk({ top: 100, bottom: 136, scrollY: 1000 }))).toBe(1000 + 100 - (93 + 36 + 120));
    // Above the top of the page: the page's top.
    expect(rowScroll(desk({ top: -50, bottom: -14, scrollY: 40 }))).toBe(0);
  });

  it('goes just under the header on a phone, above the sheet that covers the lower 60% of the screen', () => {
    const phone = (p: Partial<RowPlace>) => desk({ width: 390, height: 844, pageHeader: 103, ...p });
    expect(rowScroll(phone({ top: 120, bottom: 156 }))).toBeNull();
    expect(rowScroll(phone({ top: 600, bottom: 636, scrollY: 300 }))).toBe(300 + 600 - 111);
  });
});
