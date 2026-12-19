import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { choosePlace, meets, PLACE_GAP_PX, PLACE_MARGIN_PX, type Box } from './place';

// The board's boxes as a browser measured them on the first screen (the Start here row, queue 93; the Release box in
// the right column), under the sticky header, with the window's scroll bar taken off its width.
const BOARD = {
  '1280 by 800': {
    view: { x: 0, y: 83, w: 1265, h: 800 - 83 },
    row: { x: 35, y: 610, w: 827, h: 36 },
    release: { x: 885, y: 89, w: 360, h: 138 },
  },
  '1366 by 768': {
    view: { x: 0, y: 83, w: 1351, h: 768 - 83 },
    row: { x: 35, y: 610, w: 913, h: 36 },
    release: { x: 971, y: 89, w: 360, h: 138 },
  },
} satisfies Record<string, { view: Box; row: Box; release: Box }>;
const BUBBLE = { w: 340, h: 300 };

const inside = (b: Box, view: Box) =>
  b.x >= view.x + PLACE_MARGIN_PX &&
  b.y >= view.y + PLACE_MARGIN_PX &&
  b.x + b.w <= view.x + view.w - PLACE_MARGIN_PX &&
  b.y + b.h <= view.y + view.h - PLACE_MARGIN_PX;

describe('choosePlace', () => {
  for (const [size, { view, row, release }] of Object.entries(BOARD)) {
    it(`stands right of the Start here row at ${size}, clear of the row and the Release box, inside the screen`, () => {
      const place = choosePlace(row, BUBBLE, view, [release]);
      const box = { x: place.x, y: place.y, ...BUBBLE };
      expect(place.side).toBe('right');
      expect(box.x).toBe(row.x + row.w + PLACE_GAP_PX);
      expect(meets(box, row)).toBe(false);
      expect(meets(box, release)).toBe(false);
      expect(inside(box, view)).toBe(true);
      // The arrow stays on the bubble's edge.
      expect(place.arrow).toBeGreaterThan(0);
      expect(place.arrow).toBeLessThan(BUBBLE.h);
    });
  }

  it('slides along the side past a box it keeps clear of', () => {
    const view = { x: 0, y: 0, w: 1000, h: 800 };
    const anchor = { x: 100, y: 100, w: 300, h: 40 };
    const mark = { x: 420, y: 90, w: 20, h: 20 };
    const place = choosePlace(anchor, { w: 300, h: 200 }, view, [mark]);
    expect(place.side).toBe('right');
    expect(meets({ x: place.x, y: place.y, w: 300, h: 200 }, mark)).toBe(false);
    expect(place.y).toBe(mark.y + mark.h + PLACE_GAP_PX);
  });

  it('takes the next side in its order where one has no room: left, then below, then above', () => {
    const view = { x: 0, y: 0, w: 1000, h: 800 };
    expect(choosePlace({ x: 700, y: 100, w: 200, h: 40 }, BUBBLE, view).side).toBe('left');
    expect(choosePlace({ x: 20, y: 100, w: 960, h: 40 }, BUBBLE, view).side).toBe('bottom');
    expect(choosePlace({ x: 20, y: 600, w: 960, h: 40 }, BUBBLE, view).side).toBe('top');
  });

  it('with no side that has room, stands in a corner clear of the target and of a box it keeps clear of', () => {
    const view = { x: 0, y: 83, w: 1265, h: 717 };
    // A target as wide as the screen, in its upper half: no side has room for the bubble.
    const anchor = { x: 10, y: 200, w: 1245, h: 290 };
    const keep = { x: 900, y: 600, w: 360, h: 180 };
    const place = choosePlace(anchor, BUBBLE, view, [keep]);
    const box = { x: place.x, y: place.y, ...BUBBLE };
    expect(place.side).toBe('over');
    expect(meets(box, anchor)).toBe(false);
    expect(meets(box, keep)).toBe(false);
    expect(inside(box, view)).toBe(true);
  });

  it('where every place covers the target, covers the least of it', () => {
    const view = { x: 0, y: 0, w: 1000, h: 800 };
    const anchor = { x: 0, y: 100, w: 1000, h: 500 };
    const place = choosePlace(anchor, BUBBLE, view);
    expect(place.side).toBe('over');
    // The lower corners cover 108 px of the target's height, the upper ones 208.
    expect(place.y).toBe(800 - PLACE_MARGIN_PX - BUBBLE.h);
  });
});

describe("the bubble's width", () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(`${process.cwd()}/src/kit/tour/tour.css`, 'utf8');
  /** Every rule of the style sheet that sets a width of 340 px, by its selector. */
  const narrow = [...css.matchAll(/([^{}]+)\{[^}]*\bwidth: 340px;[^}]*\}/g)].map((m) =>
    m[1].trim().split('\n').pop(),
  );

  it("is the floating bubble's only: a card in the flow or in a dock keeps the width it is given", () => {
    expect(narrow).toEqual(['.kit-tour-at > .kit-tour-card']);
  });
});
