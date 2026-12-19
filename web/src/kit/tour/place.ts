/**
 * Where a step's bubble stands beside what it names. Pure geometry on measured boxes, so it is the same in every
 * browser and testable without one: the sides are tried in the order given (right, left, below, above by default); on
 * a side the bubble starts level with the anchor's start and slides along the anchor, inside the free part of the
 * screen, past any box it must keep clear of (the numbered marks, a section that asks to be kept clear). It never meets
 * the anchor. With no side that has room, it stands in the corner of the free part of the screen that covers least of
 * the anchor and meets no box to keep clear of.
 */

export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
}

export type Side = 'right' | 'left' | 'bottom' | 'top';

export interface Place {
  /** The side of the anchor the bubble stands on, or `over` where no side had room. */
  side: Side | 'over';
  x: number;
  y: number;
  /** Where the arrow meets the bubble's edge, from the bubble's top (right, left) or left (bottom, top); null over. */
  arrow: number | null;
}

/** The room between the bubble and what it names. */
export const PLACE_GAP_PX = 12;
/** The room the bubble keeps from the edges of the free part of the screen. */
export const PLACE_MARGIN_PX = 8;
/** How far the arrow stays from the bubble's corners. */
const ARROW_INSET_PX = 20;

export const DEFAULT_ORDER: readonly Side[] = ['right', 'left', 'bottom', 'top'];

export function meets(a: Box, b: Box): boolean {
  return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

/** How much of `b` a box covers, in square pixels. */
export function overlap(a: Box, b: Box): number {
  const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x);
  const h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
  return w > 0 && h > 0 ? w * h : 0;
}

const clamp = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));

/**
 * The bubble's place: `anchor` is the box it names, `bubble` its size, `view` the free part of the screen (below a
 * sticky header), `avoid` the boxes it keeps clear of.
 */
export function choosePlace(
  anchor: Box,
  bubble: { w: number; h: number },
  view: Box,
  avoid: readonly Box[] = [],
  order: readonly Side[] = DEFAULT_ORDER,
): Place {
  const m = PLACE_MARGIN_PX;
  const g = PLACE_GAP_PX;
  const minX = view.x + m;
  const maxX = view.x + view.w - m - bubble.w;
  const minY = view.y + m;
  const maxY = view.y + view.h - m - bubble.h;
  const clear = (b: Box) => !meets(b, anchor) && avoid.every((a) => !meets(b, a));
  for (const side of order) {
    const across = side === 'right' || side === 'left';
    let fixed: number;
    if (side === 'right') fixed = anchor.x + anchor.w + g;
    else if (side === 'left') fixed = anchor.x - g - bubble.w;
    else if (side === 'bottom') fixed = anchor.y + anchor.h + g;
    else fixed = anchor.y - g - bubble.h;
    // The side has room on its own axis, or it is no place for the bubble.
    if (across ? fixed < minX || fixed > maxX : fixed < minY || fixed > maxY) continue;
    const lo = across ? minY : minX;
    const hi = across ? maxY : maxX;
    if (hi < lo) continue;
    const start = clamp(across ? anchor.y : anchor.x, lo, hi);
    const size = across ? bubble.h : bubble.w;
    // Where the bubble may slide to: its start, and just past either edge of each box in its way, nearest first.
    const stops = [start];
    for (const a of avoid) {
      stops.push(across ? a.y + a.h + g : a.x + a.w + g, (across ? a.y : a.x) - g - size);
    }
    const tries = stops
      .filter((s) => s >= lo && s <= hi)
      .sort((p, q) => Math.abs(p - start) - Math.abs(q - start));
    for (const s of tries) {
      const box = across ? { x: fixed, y: s, ...bubble } : { x: s, y: fixed, ...bubble };
      if (!clear(box)) continue;
      // The arrow points at the anchor's middle, as near as the bubble's corners allow.
      const mid = across ? anchor.y + anchor.h / 2 - s : anchor.x + anchor.w / 2 - s;
      const arrow = clamp(mid, ARROW_INSET_PX, size - ARROW_INSET_PX);
      return { side, x: box.x, y: box.y, arrow };
    }
  }
  // No side has room: a corner of the free part of the screen, the one that covers least of the anchor, and of those
  // the first that meets no box to keep clear of.
  const corners = [
    { x: maxX, y: maxY },
    { x: minX, y: maxY },
    { x: maxX, y: minY },
    { x: minX, y: minY },
  ].map((c) => ({ x: Math.max(minX, c.x), y: Math.max(minY, c.y), ...bubble }));
  const least = Math.min(...corners.map((b) => overlap(b, anchor)));
  const fewest = corners.filter((b) => overlap(b, anchor) === least);
  const best = fewest.find((b) => avoid.every((a) => !meets(b, a))) ?? fewest[0];
  return { side: 'over', x: best.x, y: best.y, arrow: null };
}

/** An element's box in the screen. */
export function boxOf(el: Element): Box {
  const r = el.getBoundingClientRect();
  return { x: r.left, y: r.top, w: r.width, h: r.height };
}
