import { useLayoutEffect, useRef, useState, type ReactNode } from 'react';

/** A rectangle in the map's own units: its left, top, width and height. */
export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

/**
 * Lays values out as rectangles that fill the box together, each with an area in exact proportion to its value, by the
 * squarified method: the values are taken largest first and laid in strips along the box's shorter side, a strip
 * growing while that keeps its rectangles nearer to squares. The rectangles come back in the order of the values
 * given. A value of zero or less gets an empty rectangle; no values give none.
 */
export function squarify(values: readonly number[], box: Rect): Rect[] {
  const out: Rect[] = values.map(() => ({ x: box.x, y: box.y, w: 0, h: 0 }));
  // Largest first; equal values keep the order they were given in.
  const order = values
    .map((_, i) => i)
    .filter((i) => values[i] > 0)
    .sort((a, b) => values[b] - values[a] || a - b);
  const total = order.reduce((n, i) => n + values[i], 0);
  if (!total || box.w <= 0 || box.h <= 0) return out;
  const scale = (box.w * box.h) / total;
  const area = (i: number) => values[i] * scale;
  let free = { ...box };

  // The worst ratio of long side to short side in a strip of this area along a side of this length.
  const worst = (sum: number, largest: number, smallest: number, side: number) =>
    Math.max((side * side * largest) / (sum * sum), (sum * sum) / (side * side * smallest));

  // A strip laid along the free space's shorter side; the last strip takes all the space left, so the rectangles
  // meet the box's edges exactly.
  const lay = (strip: number[], sum: number, last: boolean) => {
    if (free.w >= free.h) {
      const w = last ? free.w : sum / free.h;
      let y = free.y;
      strip.forEach((i, k) => {
        const h = k === strip.length - 1 ? free.y + free.h - y : area(i) / w;
        out[i] = { x: free.x, y, w, h };
        y += h;
      });
      free = { x: free.x + w, y: free.y, w: free.w - w, h: free.h };
    } else {
      const h = last ? free.h : sum / free.w;
      let x = free.x;
      strip.forEach((i, k) => {
        const w = k === strip.length - 1 ? free.x + free.w - x : area(i) / h;
        out[i] = { x, y: free.y, w, h };
        x += w;
      });
      free = { x: free.x, y: free.y + h, w: free.w, h: free.h - h };
    }
  };

  let strip: number[] = [];
  let sum = 0;
  for (const i of order) {
    const a = area(i);
    if (strip.length) {
      const side = Math.min(free.w, free.h);
      const largest = area(strip[0]);
      const smallest = area(strip[strip.length - 1]);
      if (worst(sum + a, largest, a, side) > worst(sum, largest, smallest, side)) {
        lay(strip, sum, false);
        strip = [];
        sum = 0;
      }
    }
    strip.push(i);
    sum += a;
  }
  lay(strip, sum, true);
  return out;
}

/**
 * Groups side by side, each a column as wide as its share of the whole, with a strip of the given height across its
 * top for its heading and its values laid out by `squarify` under it. As every column has the same height and the same
 * strip, every value's rectangle has the same area per unit in every group.
 */
export function groupedLayout(
  groups: readonly (readonly number[])[],
  box: Rect,
  heading = 0,
): { column: Rect; items: Rect[] }[] {
  const totals = groups.map((g) => g.reduce((n, v) => n + Math.max(0, v), 0));
  const total = totals.reduce((n, t) => n + t, 0);
  let x = box.x;
  return groups.map((values, g) => {
    const w = total ? (box.w * totals[g]) / total : 0;
    const column = { x, y: box.y, w, h: box.h };
    x += w;
    return {
      column,
      items: squarify(values, { x: column.x, y: box.y + heading, w, h: Math.max(0, box.h - heading) }),
    };
  });
}

/** The room a tile has, in pixels, once the gap is taken off its rectangle. */
export interface Room {
  width: number;
  height: number;
}

/**
 * A rectangle less the gap between tiles: half the gap off each side, but never more than half the rectangle on an axis,
 * so the tile always stays inside the rectangle it was given, however thin that is.
 */
export function inset(r: Rect, gap: number): Rect {
  const x = Math.min(gap / 2, Math.max(0, r.w) / 2);
  const y = Math.min(gap / 2, Math.max(0, r.h) / 2);
  return { x: r.x + x, y: r.y + y, w: Math.max(0, r.w - 2 * x), h: Math.max(0, r.h - 2 * y) };
}

/** An item with the room its tile has, and whether its tile is drawn in the map. */
export interface Placed<T> {
  item: T;
  room: Room;
  drawn: boolean;
}

export interface TreemapGroup<T> {
  key: string;
  /** The group's name for a screen reader; a group with no name is not marked as a group. */
  name?: string;
  /** What the group's heading strip shows at this width in pixels; it is not read, as the name says it. */
  heading?: (width: number) => ReactNode;
  items: readonly T[];
}

interface TreemapProps<T> {
  groups: readonly TreemapGroup<T>[];
  value: (item: T) => number;
  itemKey: (item: T) => string;
  /** One item's tile, given the room it has in pixels once the gap is taken off. */
  tile: (item: T, room: Room) => ReactNode;
  /**
   * Whether an item's tile is drawn, given its room: a tile too small for what it holds is left out of the map, for
   * `after` to list. By default every tile with any room is drawn.
   */
  drawn?: (item: T, room: Room) => boolean;
  /** What follows the map: given every item, in the order given, with its room and whether its tile was drawn. */
  after?: (placed: readonly Placed<T>[]) => ReactNode;
  /** The map's height in pixels; its width is the width it is given. */
  height: number;
  /** The height of each group's heading strip; none when 0. */
  headingHeight?: number;
  /** The space between two tiles, taken equally off every tile's sides. */
  gap?: number;
  className?: string;
  /** The map's name, or the id of the element that names it. */
  label?: string;
  labelledBy?: string;
  describedBy?: string;
  testId?: string;
}

/** The width laid out for until the map's own width is known (and where nothing is drawn, as in the unit tests). */
const UNMEASURED_WIDTH = 800;

/**
 * Values drawn as a map of tiles whose areas are in proportion to them, in groups side by side, each group under its
 * heading. Each tile is placed in the rectangle its value is given, less a thin gap that is the same for every tile
 * (less where the rectangle is thinner than the gap, so no tile leaves its rectangle); no tile is made larger than its
 * share, and a tile too small for what it holds is not drawn but handed to `after`. The tiles follow one another in the page in the order the groups and their
 * items are given, so the keyboard meets them in the order they are read.
 */
export function Treemap<T>({
  groups,
  value,
  itemKey,
  tile,
  drawn = (_, room) => room.width > 0 && room.height > 0,
  after,
  height,
  headingHeight = 0,
  gap = 2,
  className,
  label,
  labelledBy,
  describedBy,
  testId,
}: TreemapProps<T>) {
  const box = useRef<HTMLDivElement>(null);
  const [measured, setMeasured] = useState(0);
  const width = measured || UNMEASURED_WIDTH;
  const layout = groupedLayout(
    groups.map((g) => g.items.map(value)),
    { x: 0, y: 0, w: width, h: height },
    headingHeight,
  );
  const empty = layout.every((g) => !g.column.w);
  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    const measure = () => setMeasured(el.clientWidth);
    measure();
    if (typeof ResizeObserver === 'undefined') return;
    const watch = new ResizeObserver(measure);
    watch.observe(el);
    return () => watch.disconnect();
  }, [empty]);
  // Nothing to draw: no box is left standing empty.
  if (empty) return null;
  const placed = groups.map((g, n) =>
    g.items.map((item, i) => {
      const r = layout[n].items[i];
      const b = inset(r, gap);
      const room = { width: b.w, height: b.h };
      return { item, box: b, room, drawn: r.w > 0 && r.h > 0 && drawn(item, room) };
    }),
  );
  return (
    <>
      <div
        ref={box}
        role="group"
        aria-label={label}
        aria-labelledby={labelledBy}
        aria-describedby={describedBy}
        className={className}
        data-testid={testId}
        style={{ position: 'relative', height }}
      >
        {groups.map((g, n) => {
          const { column } = layout[n];
          if (!column.w) return null;
          const strip = inset({ ...column, h: headingHeight }, gap);
          return (
            <div key={g.key} role={g.name ? 'group' : undefined} aria-label={g.name || undefined}>
              {headingHeight > 0 && g.heading && strip.w > 0 ? (
                <div
                  aria-hidden="true"
                  data-treemap-heading=""
                  style={{
                    position: 'absolute',
                    left: strip.x,
                    width: strip.w,
                    top: 0,
                    height: headingHeight,
                    overflow: 'hidden',
                    whiteSpace: 'nowrap',
                  }}
                >
                  {g.heading(strip.w)}
                </div>
              ) : null}
              {placed[n].map(({ item, box: b, room, drawn: shown }) =>
                shown ? (
                  <div
                    key={itemKey(item)}
                    data-treemap-tile=""
                    style={{
                      position: 'absolute',
                      left: b.x,
                      width: b.w,
                      top: b.y,
                      height: b.h,
                      display: 'flex',
                    }}
                  >
                    {tile(item, room)}
                  </div>
                ) : null,
              )}
            </div>
          );
        })}
      </div>
      {after?.(placed.flat().map(({ item, room, drawn: shown }) => ({ item, room, drawn: shown })))}
    </>
  );
}
