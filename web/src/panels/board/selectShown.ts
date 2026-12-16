// The box in the table's heading that ticks every order the table shows: which orders it counts, what it shows for
// them, and which ticks one press of it changes. An order the table does not draw (a search, a filter, a folded run,
// another tab) is never among them, so its tick stays as it is.
import type { BoardRow } from '@/api/types';

/** Whether an order's row has a tick box: only an order that is ready can be released. */
export const canTick = (row: BoardRow) => row.state === 'ready';

/** What the heading's box shows for the orders it counts: none of them ticked, some of them, or every one. */
export type ShownTicks = 'none' | 'some' | 'all';

/** The orders with a tick box among the rows the table draws. */
export const tickableShown = (drawn: readonly BoardRow[]) => drawn.filter(canTick);

export function shownTicks(tickable: readonly BoardRow[], ticked: ReadonlyMap<string, BoardRow>): ShownTicks {
  const n = tickable.filter((row) => ticked.has(row.orderId)).length;
  return n === 0 ? 'none' : n < tickable.length ? 'some' : 'all';
}

/**
 * The rows whose tick one press changes. With every one ticked, all of them: the press unticks them. Otherwise the
 * ones not ticked yet: the press ticks them, so a press on the mixed box ticks the rest and takes no tick away.
 */
export function rowsToToggle(
  tickable: readonly BoardRow[],
  ticked: ReadonlyMap<string, BoardRow>,
): BoardRow[] {
  const open = tickable.filter((row) => !ticked.has(row.orderId));
  return open.length === 0 ? [...tickable] : open;
}
