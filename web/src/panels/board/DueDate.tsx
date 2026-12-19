// The date cell's content: the committed ship date counted from the snapshot's day, then the date itself.
import { Hint } from '@/kit/components/Hint';
import { dateOf } from '@/api/format';
import type { DueCell } from './dueWords';
import './dueDate.css';

/**
 * "6 days overdue · 5 Dec": the relative words, then the day and month. A screen reader hears "6 days overdue, 5 Dec":
 * the dot is drawn only, and a comma is said in its place. The date in full opens on hover or a tap, as a detail: it is
 * not read with every row, and the cell is no tab stop, so the keyboard still goes from store name to store name.
 */
export function DueDate({
  cell,
  committedShipDate,
  position,
}: {
  cell: DueCell;
  committedShipDate: string;
  position: number;
}) {
  const content = (
    <span className="board-due" data-testid={`due-${position}`} data-when={cell.when ?? undefined}>
      {cell.date ? (
        <>
          <span className="board-due-words">{cell.words}</span>
          <span className="app-sr">, </span>
          <span className="board-due-dot" aria-hidden="true">
            {' · '}
          </span>
          <time dateTime={dateOf(committedShipDate)}>{cell.date}</time>
        </>
      ) : (
        <time dateTime={dateOf(committedShipDate)}>{cell.words}</time>
      )}
    </span>
  );
  return (
    <Hint label={cell.title} focusable={false} describes={false}>
      {content}
    </Hint>
  );
}
