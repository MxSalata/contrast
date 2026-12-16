import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { groupedLayout, inset, squarify, Treemap, type Placed, type Rect } from './Treemap';

const BOX: Rect = { x: 0, y: 0, w: 1000, h: 180 };
const area = (r: Rect) => r.w * r.h;
const overlap = (a: Rect, b: Rect) =>
  Math.max(0, Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x)) *
  Math.max(0, Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y));
const inside = (r: Rect, box: Rect) =>
  r.x >= box.x - 1e-9 &&
  r.y >= box.y - 1e-9 &&
  r.x + r.w <= box.x + box.w + 1e-9 &&
  r.y + r.h <= box.y + box.h + 1e-9;

// Thirteen orders of one to four baskets, as a busy day holds them, and a day of sixty.
const DAY = [2, 1, 3, 2, 4, 1, 1, 2, 3, 1, 2, 2, 1];
const BUSY = Array.from({ length: 60 }, (_, i) => 1 + ((i * 7) % 4));

function holds(values: number[], box: Rect) {
  const rects = squarify(values, box);
  expect(rects).toHaveLength(values.length);
  const total = values.reduce((n, v) => n + v, 0);
  values.forEach((v, i) => {
    // The area is the value's share of the box, exactly.
    expect(area(rects[i])).toBeCloseTo((v / total) * area(box), 6);
    expect(inside(rects[i], box)).toBe(true);
  });
  // The tiles fill the box: their areas add up to it, and no two share any of it.
  expect(rects.reduce((n, r) => n + area(r), 0)).toBeCloseTo(area(box), 6);
  for (let i = 0; i < rects.length; i += 1)
    for (let j = i + 1; j < rects.length; j += 1) expect(overlap(rects[i], rects[j])).toBeLessThan(1e-6);
  return rects;
}

describe('squarify', () => {
  it('gives each value an area in exact proportion to it, fills the box and overlaps nothing', () => {
    holds(DAY, BOX);
    holds(BUSY, BOX);
    holds([440, 280, 210, 150, 117, 160, 260, 430, 151], { x: 0, y: 0, w: 1000, h: 90 });
    holds(DAY, { x: 10, y: 20, w: 120, h: 400 });
  });

  it('fills the whole box with a single value', () => {
    expect(squarify([3], BOX)).toEqual([BOX]);
  });

  it('gives equal values equal areas', () => {
    const rects = holds([2, 2, 2, 2, 2, 2, 2], BOX);
    for (const r of rects) expect(area(r)).toBeCloseTo(area(rects[0]), 6);
  });

  it('draws nothing for no values, and an empty rectangle for a value of zero', () => {
    expect(squarify([], BOX)).toEqual([]);
    const rects = squarify([0, 2, 0], BOX);
    expect(area(rects[0])).toBe(0);
    expect(area(rects[2])).toBe(0);
    expect(rects[1]).toEqual(BOX);
  });

  it('keeps tiles nearer to squares than a single strip would', () => {
    const rects = holds(DAY, BOX);
    const ratio = (r: Rect) => Math.max(r.w / r.h, r.h / r.w);
    // One strip of thirteen across a box 1000 by 180 would give the smallest a ratio above 7.
    expect(Math.max(...rects.map(ratio))).toBeLessThan(4);
  });

  it('returns the rectangles in the order the values were given, the largest laid first', () => {
    const rects = squarify([1, 4], BOX);
    expect(rects[1].x).toBe(0);
    expect(rects[0].x).toBeCloseTo(800, 6);
  });
});

describe('groupedLayout', () => {
  it('keeps one area per unit in every group, under a heading strip of the same height', () => {
    const groups = [[2, 1, 3, 2, 1], [4, 2, 2, 3, 1, 2, 1, 1], [], [1]];
    const layout = groupedLayout(groups, BOX, 18);
    const all = groups.flat();
    const unit = (BOX.w * (BOX.h - 18)) / all.reduce((n, v) => n + v, 0);
    groups.forEach((values, g) => {
      values.forEach((v, i) => expect(area(layout[g].items[i])).toBeCloseTo(v * unit, 6));
      for (const r of layout[g].items) {
        expect(inside(r, layout[g].column)).toBe(true);
        expect(r.y).toBeGreaterThanOrEqual(18);
      }
    });
    expect(layout[2].column.w).toBe(0);
    expect(layout.reduce((n, g) => n + g.column.w, 0)).toBeCloseTo(BOX.w, 6);
    const rects = layout.flatMap((g) => g.items);
    for (let i = 0; i < rects.length; i += 1)
      for (let j = i + 1; j < rects.length; j += 1) expect(overlap(rects[i], rects[j])).toBeLessThan(1e-6);
  });
});

describe('Treemap', () => {
  const draw = (groups: { key: string; name?: string; items: number[] }[]) =>
    render(
      <Treemap
        label="Map"
        groups={groups}
        value={(v) => v}
        itemKey={(v) => String(v)}
        height={180}
        tile={(v, room) => (
          <button type="button" data-room={`${Math.round(room.width)}x${Math.round(room.height)}`}>
            {v}
          </button>
        )}
      />,
    );

  it('draws one tile an item, in the order given, within named groups', () => {
    draw([
      { key: 'a', name: 'First', items: [3, 1] },
      { key: 'b', name: 'Second', items: [4] },
    ]);
    expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual(['3', '1', '4']);
    expect(screen.getByRole('group', { name: 'First' })).toHaveTextContent('31');
    expect(screen.getByRole('group', { name: 'Second' })).toHaveTextContent('4');
  });

  it('takes the same gap off every tile', () => {
    draw([{ key: 'a', items: [1] }]);
    // Unmeasured, the map is laid out 800 wide: a single tile has the whole box less the gap.
    expect(screen.getByRole('button')).toHaveAttribute('data-room', '798x178');
  });

  it('draws nothing for no items', () => {
    const { container } = draw([{ key: 'a', items: [] }]);
    expect(container).toBeEmptyDOMElement();
  });

  it('keeps every tile and heading inside the map when one value dwarfs another, and leaves out a tile with no room', () => {
    // A map 288 px wide whose two groups total 10,000 and 1: the second group's column is under a thirtieth of a pixel,
    // thinner than the gap. Its tile is not drawn, and the list after the map is given it.
    const own = Object.getOwnPropertyDescriptor(HTMLElement.prototype, 'clientWidth');
    Object.defineProperty(HTMLElement.prototype, 'clientWidth', { configurable: true, get: () => 288 });
    let placed: readonly Placed<number>[] = [];
    try {
      const { container } = render(
        <Treemap
          label="Map"
          groups={[
            { key: 'a', name: 'Large', heading: () => 'Large', items: [10000] },
            { key: 'b', name: 'Small', heading: () => 'Small', items: [1] },
          ]}
          value={(v) => v}
          itemKey={(v) => String(v)}
          height={180}
          headingHeight={20}
          tile={(v) => <button type="button">{v}</button>}
          after={(p) => {
            placed = p;
            return null;
          }}
        />,
      );
      const boxes = Array.from(
        container.querySelectorAll<HTMLElement>('[data-treemap-tile], [data-treemap-heading]'),
      );
      expect(boxes.length).toBeGreaterThan(0);
      for (const el of boxes) {
        const left = parseFloat(el.style.left);
        const width = parseFloat(el.style.width);
        expect(left).toBeGreaterThanOrEqual(0);
        expect(width).toBeGreaterThanOrEqual(0);
        expect(left + width).toBeLessThanOrEqual(288);
        const top = parseFloat(el.style.top);
        expect(top + parseFloat(el.style.height)).toBeLessThanOrEqual(180);
      }
      expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual(['10000']);
      expect(placed.map((p) => [p.item, p.drawn])).toEqual([
        [10000, true],
        [1, false],
      ]);
      expect(placed[1].room.width).toBeLessThan(0.03);
    } finally {
      if (own) Object.defineProperty(HTMLElement.prototype, 'clientWidth', own);
      else delete (HTMLElement.prototype as { clientWidth?: number }).clientWidth;
    }
  });

  it('leaves out a tile its own test finds too small, and hands it to the list after the map', () => {
    let placed: readonly Placed<number>[] = [];
    render(
      <Treemap
        label="Map"
        groups={[{ key: 'a', items: [10000, 1] }]}
        value={(v) => v}
        itemKey={(v) => String(v)}
        height={180}
        tile={(v) => <button type="button">{v}</button>}
        drawn={(_, room) => room.width >= 12 && room.height >= 12}
        after={(p) => {
          placed = p;
          return null;
        }}
      />,
    );
    expect(screen.getAllByRole('button').map((b) => b.textContent)).toEqual(['10000']);
    expect(placed.map((p) => p.drawn)).toEqual([true, false]);
  });
});

describe('inset', () => {
  it('takes half the gap off each side, and never more than half a rectangle thinner than the gap', () => {
    expect(inset({ x: 10, y: 20, w: 100, h: 50 }, 2)).toEqual({ x: 11, y: 21, w: 98, h: 48 });
    const thin = { x: 287.97, y: 0, w: 0.03, h: 180 };
    const b = inset(thin, 2);
    expect(b.x).toBeGreaterThanOrEqual(thin.x);
    expect(b.x + b.w).toBeLessThanOrEqual(thin.x + thin.w + 1e-9);
    expect(b.w).toBe(0);
    expect(b.h).toBe(178);
  });
});
