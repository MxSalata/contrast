import { QueryClientProvider } from '@tanstack/react-query';
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useLocation } from 'react-router';
import { describe, expect, it } from 'vitest';
import { getShortage } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { OrderList, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { endRowAsked, rowAskedWithin } from '@/routes';
import { renderUi } from '@/test/render';
import { FixBlock, firstLateShipment } from './FixBlock';
import { listDate, OrderListView } from './OrderListView';

function Where() {
  return <output data-testid="where">{useLocation().pathname}</output>;
}

function show(detail: ShortageDetail) {
  return renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" held={false} />
      <Where />
    </QueryClientProvider>,
  );
}

const FRIDAY_LINE =
  'If it is received: 104 more orders become ready, and 9 that are ready now become short of gingerbread ' +
  'cookies, because the gingerbread that keeps long enough for them is now used up by orders ahead of them in ' +
  'the queue. Net: 95 more orders ready, 210 baskets.';

describe('which orders: the orders a receipt would cost', () => {
  it('opens the orders from "9 that are ready now" under the sentence, whose words do not change', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const lost = firstLateShipment(d)!.whatItFrees.lostOrders!;
    // The answer lists the nine by queue position, as the reference's figures place them.
    expect(lost.total).toBe(9);
    expect(lost.more).toBe(0);
    expect(lost.orders.map((o) => o.position)).toEqual([250, 251, 254, 255, 257, 261, 273, 281, 287]);
    show(d);
    expect(screen.getByTestId('fix-effect-line').textContent).toBe(FRIDAY_LINE);
    const open = screen.getByRole('button', { name: '9 that are ready now' });
    expect(open).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('fix-lost-list')).toBeNull();
    await userEvent.click(open);
    expect(open).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByTestId('fix-lost-heading').textContent).toBe(
      'Ready now; short of gingerbread cookies if this shipment is received',
    );
    const list = screen.getByRole('list', {
      name: 'Ready now; short of gingerbread cookies if this shipment is received',
    });
    const rows = within(list).getAllByRole('listitem');
    expect(rows).toHaveLength(lost.total);
    const first = lost.orders[0];
    expect(rows[0].textContent).toBe(
      `${first.customerName} · position ${first.position} · ships ${listDate(first.committedShipDate, d.context.planningDate)} · ` +
        `${first.remainingBaskets} ${first.remainingBaskets === 1 ? 'basket' : 'baskets'}${W.SHOW_ON_BOARD}`,
    );
    // The sentence is the same with the list open.
    expect(screen.getByTestId('fix-effect-line').textContent).toBe(FRIDAY_LINE);
    // "Show on the board" opens that order on the board, with its "Why not?".
    await userEvent.click(
      within(rows[0]).getByRole('button', {
        name: `Show on the board: ${first.customerName}, position ${first.position}`,
      }),
    );
    expect(screen.getByTestId('where').textContent).toBe(`/orders/${first.orderId}`);
    // The board is asked to open on the tab that holds the order, which is due later.
    expect(rowAskedWithin(60_000)).toMatchObject({ orderId: first.orderId, tab: 'later' });
    endRowAsked();
  });

  it('keeps the count plain text where the answer gives no list, and says nothing when nothing is lost', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const ship = firstLateShipment(d)!;
    show({
      ...d,
      evidence: {
        ...d.evidence,
        inbound: d.evidence.inbound.map((s) =>
          s === ship ? { ...s, whatItFrees: { ...s.whatItFrees, lostOrders: null } } : s,
        ),
      },
    });
    expect(screen.getByTestId('fix-effect-line').textContent).toBe(FRIDAY_LINE);
    expect(screen.queryByRole('button', { name: '9 that are ready now' })).toBeNull();
    expect(
      W.fixEffectParts({ ordersGained: 56, ordersLost: 0, netOrders: 56, netBaskets: 121 }).count,
    ).toBeNull();
    expect(W.fixEffectParts({ ordersGained: 5, ordersLost: 1, netOrders: 4, netBaskets: 9 }).count).toBe(
      '1 that is ready now',
    );
  });

  it('says how many more past the limit, and "all due later" only when the rest are known to be', () => {
    const order = (position: number) => ({
      orderId: `00000000-0000-4000-8000-${String(position).padStart(12, '0')}`,
      position,
      customerName: `Store ${position}`,
      committedShipDate: '2027-01-04',
      dueGroup: 'later' as const,
      remainingBaskets: 2,
      shortOf: [{ partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)' }],
    });
    const list: OrderList = {
      total: 63,
      more: 13,
      orders: Array.from({ length: 50 }, (_, i) => order(i + 1)),
    };
    const { rerender } = renderUi(
      <OrderListView list={list} planningDate="2026-12-11" label="Orders" testId="l" withShortOf />,
    );
    expect(screen.getByTestId('l-1').textContent).toBe(
      'Store 1 · position 1 · ships Mon 4 Jan 2027 · 2 baskets, short of gingerbread cookies',
    );
    expect(screen.getByTestId('l-more').textContent).toBe('and 13 more');
    // A list in a dialog offers no way off it.
    expect(screen.queryByRole('button', { name: /Show on the board/ })).toBeNull();
    rerender(<OrderListView list={list} planningDate="2026-12-11" label="Orders" testId="l" allDueLater />);
    expect(screen.getByTestId('l-more').textContent).toBe('and 13 more, all due later');
    expect(listDate('2026-12-25', '2026-12-11')).toBe('Fri 25 Dec');
  });
});
