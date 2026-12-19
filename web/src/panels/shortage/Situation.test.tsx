import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { useState } from 'react';
import { QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, it, vi } from 'vitest';
import { getBoard, getShortage } from '@/api/client';
import { count } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import { pressOwnAction } from '@/api/ownChange';
import type { ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { FixBlock, firstLateShipment } from './FixBlock';
import { ShortagePanel } from './ShortagePanel';
import { Situation } from './Situation';
import { suggestedShipment } from './inbound';
import * as P from './words';

const episode = 'se-1-PART001-1';
/** The stock bar's sentence on the start's own data. */
const STOCK = /70 packs of candy canes usable in all; the last order to get any is at queue position 89\./;
afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

async function show(change?: (detail: ShortageDetail) => void, open = true) {
  mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  change?.(detail);
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  // The picture and the working sentence stand under the view's closed headings: the tests read them opened.
  if (open) for (const d of view.container.querySelectorAll('details')) d.open = true;
  return { ...view, detail };
}

it('reads every shipment on one scale and updates its accessible description and net sentence', async () => {
  const user = userEvent.setup();
  const { detail, container } = await show();
  const scale = Math.max(
    ...detail.evidence.inbound.map((s) =>
      Math.max(s.whatItFrees.ordersGained ?? 0, s.whatItFrees.ordersLost ?? 0),
    ),
  );
  expect(screen.getByText(STOCK)).toBeVisible();
  expect(screen.getByText(/532 packs.*249 orders blocked; 3 orders due now/)).toBeVisible();
  // Four chips, the marked row's shipment among them, then the button for the other six.
  expect(container.querySelectorAll('.sh-shipment-chips button')).toHaveLength(5);
  await user.click(screen.getByRole('button', { name: '+6 more' }));
  for (const ship of detail.evidence.inbound) {
    const button = screen.getByRole('button', {
      name: P.shipmentChip(ship, detail),
    });
    await user.click(button);
    expect(button).toHaveAttribute('aria-pressed', 'true');
    const e = ship.whatItFrees;
    expect(screen.getByRole('img')).toHaveAccessibleName(P.balanceName(ship));
    // Beside the gain and the cost under the bar, the net, as the answer gives it.
    expect(container.querySelector('.sh-balance-labels .sh-balance-net')).toHaveTextContent(
      P.balanceNet(e.netOrders!),
    );
    expect(container.querySelector('.sh-balance .sh-picture-ready')).toHaveStyle({
      width: `${(e.ordersGained! / scale) * 100}%`,
    });
    expect(screen.getByTestId('fix-effect-line')).toHaveTextContent(
      `Net: ${count(e.netOrders!)} more orders ready, ${count(e.netBaskets!)} baskets.`,
    );
  }
});

it('stands under its closed heading on every opening, opens from it, and keeps the result in view above', async () => {
  const user = userEvent.setup();
  const view = await show(undefined, false);
  const fold = screen.getByTestId('fold-stock') as HTMLDetailsElement;
  expect(fold.open).toBe(false);
  // The result stays in view above the closed picture.
  expect(screen.getByTestId('shortage-result')).toBeVisible();
  expect(screen.getByTestId('result-gained')).toHaveTextContent(/^\+\d+$/);
  expect(screen.getByTestId('result-lost').querySelector('.cmp-fig')).toHaveTextContent(/^\d+$/);
  expect(screen.getByTestId('result-net')).toHaveTextContent(/^\+\d+$/);
  await user.click(screen.getByTestId('fold-stock-summary'));
  expect(fold.open).toBe(true);
  expect(screen.getByRole('img')).toBeVisible();
  // Nothing is kept: the next opening of the view finds it closed again.
  view.unmount();
  await show(undefined, false);
  expect((screen.getByTestId('fold-stock') as HTMLDetailsElement).open).toBe(false);
});

it('draws an outline without a balance when an effect is unavailable', async () => {
  const { container } = await show((d) => {
    for (const s of d.evidence.inbound) s.whatItFrees.computed = false;
  });
  expect(container.querySelector('.sh-picture-unknown')).toBeVisible();
  expect(container.querySelector('.sh-balance')).toBeNull();
});

it('keeps the figures and notes in a table with proportional bars', async () => {
  mockApi();
  renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <ShortagePanel episodeId={episode} />
    </QueryClientProvider>,
  );
  const table = await screen.findByRole('table', { name: 'Orders it blocks' });
  const rows = within(table).getAllByRole('row');
  for (const [i, n] of [3, 48, 198].entries()) {
    expect(rows[i + 1]).toHaveTextContent(String(n));
    expect(rows[i + 1].querySelector('.sh-picture-short')).toHaveStyle({ width: `${(n / 249) * 100}%` });
  }
  expect(rows[4]).toHaveTextContent('249');
});

it('does not draw usable stock from another plan', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), {
    pages: [{ ...board, context: { ...board.context, planId: 'another-plan' } }],
    pageParams: [null],
  });
  const { container } = renderUi(
    <QueryClientProvider client={client}>
      <Situation detail={detail} ship={detail.evidence.inbound[0]} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  expect(container.querySelector('.sh-stock-bar')).toBeNull();
  expect(screen.queryByText(/the last order to get any/)).toBeNull();
  expect(await screen.findByText(STOCK)).toBeVisible();
  expect(container.querySelector('.sh-stock-bar')).toBeVisible();
});

it('says when an effect is still being calculated without drawing zero orders', async () => {
  const { container } = await show((d) => {
    for (const s of d.evidence.inbound) {
      s.whatItFrees.computed = false;
      s.whatItFrees.calculating = true;
    }
  });
  expect(screen.getByText('If it is received: calculating.')).toBeVisible();
  expect(container.querySelector('.sh-balance')).toBeNull();
});

it('reads usable stock when opened with nothing held', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const { container } = renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <Situation detail={detail} ship={detail.evidence.inbound[0]} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  expect(container.querySelector('.sh-stock-bar')).toBeNull();
  expect(screen.queryByText(/the last order to get any/)).toBeNull();
  const sentence = await screen.findByText(STOCK);
  expect(sentence).toBeVisible();
  expect(container.querySelector('.sh-stock-bar')).toBeVisible();
  // The sentence stands on its own line under the bar, never across the bar's two colours.
  const bar = screen.getByTestId('stock-bar');
  expect(bar).not.toContainElement(sentence);
  expect(bar.compareDocumentPosition(sentence) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
});

it('names one order and its ingredient in the balance', () => {
  expect(P.balanceCost(1, 3, [{ partId: 'p', partName: 'Gingerbread Cookies', orders: 1, baskets: 3 }])).toBe(
    '1 ready order becomes short of gingerbread cookies · 3 baskets',
  );
  expect(P.balanceGain(1, 1)).toBe('1 order becomes ready · 1 basket');
  expect(P.balanceNet(103)).toBe('net +103 orders');
  expect(P.balanceNet(-1)).toBe('net -1 order');
  expect(P.balanceNet(0)).toBe('net 0 orders');
});

it('keeps only the short stock line when the board read fails', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const fetch = globalThis.fetch;
  vi.spyOn(globalThis, 'fetch').mockImplementation((input, init) =>
    String(input).includes('/board') ? Promise.reject(new Error('Unavailable')) : fetch(input, init),
  );
  const client = createQueryClient();
  client.setQueryDefaults(keys.board('due_now'), { retry: false });
  const { container } = renderUi(
    <QueryClientProvider client={client}>
      <Situation detail={detail} ship={detail.evidence.inbound[0]} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  await waitFor(() => expect(client.getQueryState(keys.board('due_now'))?.status).toBe('error'));
  expect(container.querySelector('.sh-stock-bar')).toBeNull();
  expect(screen.queryByText(/the last order to get any/)).toBeNull();
  expect(screen.getByText(/532 packs.*249 orders blocked/)).toBeVisible();
});

it('keeps successive keyboard choices in table order, with the marked shipment, and appends a choice outside them', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const user = userEvent.setup();
  const inbound = detail.evidence.inbound;
  // On the start's own data the table's marked row is the fifth: it takes the fourth chip's place.
  expect(suggestedShipment(inbound)).toBe(inbound[4]);
  const shown = [inbound[0], inbound[1], inbound[2], inbound[4]];
  function Choices() {
    const [ship, select] = useState(inbound[5]);
    return (
      <Situation
        detail={detail}
        ship={ship}
        onSelect={(id) => select(inbound.find((s) => s.shipmentId === id)!)}
      />
    );
  }
  const { container } = renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <Choices />
    </QueryClientProvider>,
  );
  const chips = () => Array.from(container.querySelectorAll('.sh-shipment-chips button'));
  expect(
    chips()
      .slice(0, 5)
      .map((b) => b.textContent),
  ).toEqual([...shown, inbound[5]].map((s) => P.shipmentChip(s, detail)));
  for (const ship of shown) {
    await user.tab();
    const button = screen.getByRole('button', { name: P.shipmentChip(ship, detail) });
    expect(button).toHaveFocus();
    await user.keyboard('{Enter}');
    expect(button).toHaveFocus();
    expect(button).toHaveAttribute('aria-pressed', 'true');
    expect(
      chips()
        .slice(0, 4)
        .map((b) => b.textContent),
    ).toEqual(shown.map((s) => P.shipmentChip(s, detail)));
  }
});

it('keeps the shipment the marked row names among the chips in view, not behind the more button', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const marked = suggestedShipment(detail.evidence.inbound)!;
  // On the start's own data the marked shipment is fifth in the table, after the four chips shown first.
  expect(detail.evidence.inbound.indexOf(marked)).toBeGreaterThanOrEqual(4);
  const { container } = renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <Situation detail={detail} ship={detail.evidence.inbound[0]} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  const chips = Array.from(container.querySelectorAll('.sh-shipment-chips button')).map((b) => b.textContent);
  expect(chips).toContain(P.shipmentChip(marked, detail));
  // Still four chips and the button for the rest, so the chips keep their width.
  expect(chips).toHaveLength(5);
  expect(chips.at(-1)).toBe(P.moreShipmentChips(detail.evidence.inbound.length - 4));
});

it('gives each shipment chip at least 36 px on a touch screen, so a chip alone on its row stays off the one above', () => {
  const css = readFileSync(join(process.cwd(), 'src/app.css'), 'utf8');
  const touch = css.slice(css.indexOf('(pointer: coarse)'));
  expect(touch).toMatch(/:root \.sh-shipment-chips \.mantine-Button-root \{[^}]*min-height: 36px;/);
});

it('describes three usable packs when one order needs four', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  const stock = board.runOut!.find((r) => r.partId === detail.shortage.partId)!;
  stock.usableUnits = 3;
  detail.shortage.figures.unitsShort = 1;
  detail.shortage.figures.blockedOrders = { total: 1, today: 1, overdue: 0, next_7_days: 0, later: 0 };
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  renderUi(
    <QueryClientProvider client={client}>
      <Situation detail={detail} ship={null} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  // The position is the last order that gets any of the part; it does not say the three are used up, and here they
  // cannot be, since the one order blocked needs four.
  expect(
    screen.getByText(
      `3 packs of candy canes usable in all; the last order to get any is at queue position ${stock.position}.`,
    ),
  ).toBeVisible();
  expect(screen.queryByText(/all taken|used up/)).toBeNull();
  expect(
    screen.getByText('1 pack of candy canes short, over the 1 order blocked; 1 order due now.'),
  ).toBeVisible();
});

it('uses a singular unit and a short expected status on a chip', async () => {
  mockApi();
  const detail = await getShortage(episode);
  const ship = detail.evidence.inbound[0];
  ship.lines = [{ ...ship.lines[0], partId: detail.shortage.partId, quantity: 1 }];
  ship.pastCommitted = false;
  ship.pastEta = true;
  ship.committed = '2030-01-01';
  expect(P.shipmentChip(ship, detail)).toBe(ship.supplierName + ': 1 pack · past its expected date');
});

it.each([0, 1, 10])('draws the cost number only for a positive cost of %i orders', async (cost) => {
  const { container } = await show((d) => {
    for (const s of d.evidence.inbound) {
      s.whatItFrees.ordersLost = cost;
      s.whatItFrees.ordersGained = 113;
    }
  });
  const label = container.querySelector('.sh-cost-number');
  if (cost === 0) expect(label).toBeNull();
  else expect(label).toHaveTextContent('-' + cost);
});

it('leaves the board read held after the reader changes the plan', async () => {
  const { calls } = mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), {
    pages: [{ ...board, context: { ...board.context, planId: 'earlier-plan' } }],
    pageParams: [null],
  });
  pressOwnAction(client, { kind: 'plan', line: 'Planning again.', reads: [['board']] });
  const before = calls.length;
  const { container } = renderUi(
    <QueryClientProvider client={client}>
      <Situation detail={detail} ship={detail.evidence.inbound[0]} onSelect={() => {}} />
    </QueryClientProvider>,
  );
  expect(container.querySelector('.sh-stock-bar')).toBeNull();
  expect(calls.slice(before).filter((r) => new URL(r.url).pathname.endsWith('/board'))).toHaveLength(0);
});

it('takes the orders due now that the receipt makes short off the count after it, and gives no count while the list is cut', async () => {
  const lostDueNow = (d: ShortageDetail, more: number) => {
    const e = firstLateShipment(d)!.whatItFrees;
    const orders = e.lostOrders!.orders.map((o, i) => ({
      ...o,
      dueGroup: i === 0 ? ('overdue' as const) : ('later' as const),
    }));
    e.lostOrders = { total: orders.length + more, more, orders };
    e.ordersLost = orders.length + more;
  };
  const { detail, unmount } = await show((d) => lostDueNow(d, 0));
  const tile = screen.getByTestId('result-due-now');
  const figures = tile.querySelectorAll('.cmp-num');
  const [before, after] = [...figures].map((n) => Number(n.textContent));
  // The count after adds the orders due now the receipt makes ready and takes off the one due now it makes short.
  expect(after).toBe(before + firstLateShipment(detail)!.whatItFrees.gainedDueNow! - 1);
  expect(tile).toHaveTextContent(P.resultDueNowName(before, after));
  unmount();
  // With orders the list leaves out, the page cannot tell how many of them are due now: no count after the receipt.
  await show((d) => lostDueNow(d, 1));
  expect(screen.getByTestId('result-lost')).toBeVisible();
  expect(screen.queryByTestId('result-due-now')).toBeNull();
});
