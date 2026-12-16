// The folded board: the first three rows stay, and the run of ready rows straight after them becomes one row, so the
// first rows that are not ready, and their reasons, reach the first screen. A short part's run-out line is never
// folded away and never sits between two folds: it ends the fold above it, and the ready rows after it stay rows
// unless there are enough of them to fold on their own. A fold always hides at least four rows. On the Released tab
// the first ten rows stay and the rest become one row. Positions are the queue's own and are never changed.
import type { BoardRow, RunOut } from '@/api/types';

/** How many rows at the head of the tab stay visible above the fold. */
export const KEPT_ROWS = 3;
/** How many released rows stay visible above the Released tab's fold. */
export const KEPT_RELEASED_ROWS = 10;
/** The fewest rows a fold hides: a shorter run is shown as rows, since a fold row would save almost nothing. */
export const MIN_FOLDED_ROWS = 4;

/** A run-out with the position where it falls. */
export type RunOutAt = RunOut & { position: number };

export type BoardLine =
  | { kind: 'row'; row: BoardRow }
  | { kind: 'fold'; first: number; last: number; count: number; baskets: number; released: boolean }
  | { kind: 'runOut'; runOut: RunOutAt };

/**
 * The lines of the table: each row, the folds, and a run-out line after the row at each run-out position the rows
 * hold. Nothing is folded once the person has opened the tab's fold and a run shorter than four rows stays as rows. The
 * selected order's row is never folded: it cuts the run, and the part before it and the part after it fold on their own,
 * so the selected row is always on the page and near the top of the tab however deep in the queue it is.
 */
export function foldRows(
  rows: BoardRow[],
  options: {
    open: boolean;
    selectedOrderId: string | null;
    runOut?: RunOut[] | null;
    released?: boolean;
    /** How many rows stay visible above the first fold of a tab of open orders; KEPT_ROWS where it is not given. */
    kept?: number;
  },
): BoardLine[] {
  const held = new Set(rows.map((r) => r.position));
  const lines = new Map<number, RunOutAt[]>();
  for (const r of options.runOut ?? []) {
    if (r.position === null || !held.has(r.position)) continue;
    const at = { ...r, position: r.position };
    lines.set(r.position, [...(lines.get(r.position) ?? []), at]);
  }

  // The candidate run, as [start, end) indices of the rows, cut after every run-out position inside it. Each part
  // folds on its own when it is long enough.
  const folds: [number, number][] = [];
  if (!options.open) {
    let start: number;
    let end: number;
    if (options.released) {
      start = KEPT_RELEASED_ROWS;
      end = rows.length;
    } else {
      start = options.kept ?? KEPT_ROWS;
      end = start;
      while (end < rows.length && rows[end].state === 'ready') end += 1;
    }
    const foldable = (from: number, to: number) =>
      to - from >= MIN_FOLDED_ROWS &&
      !rows.slice(from, to).some((r) => r.orderId === options.selectedOrderId);
    let from = start;
    let afterFoldedLine = false;
    for (let i = start; i < end; i += 1) {
      if (rows[i].orderId === options.selectedOrderId) {
        if (afterFoldedLine && foldable(from, i)) from += 1;
        if (foldable(from, i)) folds.push([from, i]);
        afterFoldedLine = false;
        from = i + 1;
        continue;
      }
      const cut = lines.has(rows[i].position);
      if (i !== end - 1 && !cut) continue;
      const to = i + 1;
      // A part that starts straight after a run-out line whose fold ends above it keeps its first row, so the line
      // has a row under it and never sits between two folds.
      if (afterFoldedLine && foldable(from, to)) from += 1;
      const folded = foldable(from, to);
      if (folded) folds.push([from, to]);
      afterFoldedLine = cut && folded;
      from = to;
    }
  }

  const out: BoardLine[] = [];
  let i = 0;
  while (i < rows.length) {
    const fold = folds.find(([s]) => s === i);
    let last: BoardRow;
    if (fold) {
      const part = rows.slice(fold[0], fold[1]);
      last = part[part.length - 1];
      out.push({
        kind: 'fold',
        first: part[0].position,
        last: last.position,
        count: part.length,
        baskets: part.reduce((n, r) => n + r.remainingBaskets, 0),
        released: !!options.released,
      });
      i = fold[1];
    } else {
      last = rows[i];
      out.push({ kind: 'row', row: last });
      i += 1;
    }
    for (const r of lines.get(last.position) ?? []) out.push({ kind: 'runOut', runOut: r });
  }
  return out;
}
