// One list of orders, as the shortage's answer and a receipt's preview give it: each order's store, its place in the
// queue, its ship date and its baskets, with "Show on the board" where the list can open an order, and how many more
// there are past the list's limit.
import { Button } from '@mantine/core';
import { cellDate, shortDate, shortPartName } from '@/api/format';
import type { OrderList } from '@/api/types';
import * as W from '@/api/words';
import * as R from './receiptWords';

/** A ship date in the planning date's year without its year ("Fri 25 Dec"), any other with it. */
export const listDate = (date: string, planningDate: string) =>
  date.slice(0, 4) === planningDate.slice(0, 4) ? shortDate(date) : cellDate(date);

export function OrderListView({
  list,
  planningDate,
  label,
  testId,
  withShortOf = false,
  allDueLater = false,
  onShow,
}: {
  list: OrderList;
  planningDate: string;
  /** The list's name for a reader. */
  label: string;
  testId: string;
  /** Each order says what it becomes short of (a list whose heading does not say it). */
  withShortOf?: boolean;
  /** The orders past the limit are all due later, so the last line says so. */
  allDueLater?: boolean;
  /** Opens an order on the board; none where the list cannot leave its place (a dialog). */
  onShow?: (order: OrderList['orders'][number]) => void;
}) {
  return (
    <ul className="sh-orders" aria-label={label} data-testid={testId}>
      {list.orders.map((o) => (
        <li key={o.orderId} className="sh-orders-row" data-testid={`${testId}-${o.position}`}>
          <span>
            {W.orderListRow(o, listDate(o.committedShipDate, planningDate))}
            {withShortOf && o.shortOf.length > 0
              ? `, ${R.shortOfLine(o.shortOf.map((p) => shortPartName(p.partName, false)))}`
              : ''}
          </span>
          {onShow ? (
            <Button
              variant="subtle"
              size="compact-xs"
              className="sh-orders-show"
              aria-label={W.showOnBoardName(o.customerName, o.position)}
              onClick={() => onShow(o)}
            >
              {W.SHOW_ON_BOARD}
            </Button>
          ) : null}
        </li>
      ))}
      {list.more > 0 ? (
        <li className="sh-orders-more" data-testid={`${testId}-more`}>
          {W.andMoreOrders(list.more, allDueLater)}
        </li>
      ) : null}
    </ul>
  );
}
