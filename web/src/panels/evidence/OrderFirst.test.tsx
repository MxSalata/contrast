import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getOrderEvidence } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { OrderEvidence } from '@/api/types';
import fixture from '@/devmock/orderFirst.json';
import { lookOrders } from '@/devmock/orderFirst';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { axeViolations } from '@/test/a11y';
import type { OrderFirstLook } from './firstTypes';
import * as F from './firstWords';
import * as R from '@/panels/shortage/packsWords';
import { EvidencePanel } from './index';
import { forgetLooks, goingFirstHelps, OrderFirst } from './OrderFirst';

// The looks a real start answered, kept by the mock: every figure and name below is read from them or from the mock.
const LOOKS = (fixture as unknown as { looks: Omit<OrderFirstLook, 'context'>[] }).looks;
const lookOf = (orderId: string) => LOOKS.find((l) => l.order.orderId === orderId)!;
const byName = (name: string, pick: (l: Omit<OrderFirstLook, 'context'>) => boolean = () => true) =>
  LOOKS.find((l) => l.order.customerName === name && pick(l))!;
const LAKEVIEW = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';

beforeEach(() => forgetLooks());
afterEach(() => vi.unstubAllGlobals());

async function boardFigures() {
  const b = await getBoard({ tab: 'due_now' });
  return { planId: b.context.planId, openOrders: b.summary.openOrders, runOut: b.runOut };
}

function show(
  orderId: string,
  board: Awaited<ReturnType<typeof boardFigures>>,
  scheme: 'light' | 'dark' = 'light',
) {
  const client = createQueryClient();
  return render(
    <MantineProvider theme={theme} forceColorScheme={scheme}>
      <QueryClientProvider client={client}>
        <EvidencePanel
          orderId={orderId}
          board={board}
          view={{ kind: 'evidence' }}
          onView={vi.fn()}
          onPlanMismatch={vi.fn()}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

const firstCalls = (calls: Request[]) =>
  calls.filter((c) => /\/orders\/[^/]+\/first$/.test(new URL(c.url).pathname));

describe('What if this order went first?', () => {
  it('offers the look under the first lines of a short order, and says who becomes ready and who pays', async () => {
    const { calls } = mockApi();
    const board = await boardFigures();
    show(LAKEVIEW, board);
    const button = await screen.findByTestId('order-first-button');
    expect(button).toHaveTextContent(F.FIRST_BUTTON);
    expect(firstCalls(calls)).toHaveLength(0);
    // It sits under the sentence that says why, inside the order's column.
    const first = screen.getByTestId('evidence-first-line');
    expect(first.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    await userEvent.click(button);
    const result = await screen.findByTestId('order-first-result');
    const look = lookOf(LAKEVIEW);
    const day = look.rulesInForce.planningDate;
    expect(within(result).getByTestId('order-first-line')).toHaveTextContent(
      `At the front of the queue, Lakeview Supermarket's order could be packed: ${look.order.remainingBaskets} baskets.`,
    );
    const lost = look.lost.orders.map((o) => F.namedOrder(o, day));
    expect(lost.length).toBeGreaterThan(0);
    // Who pays: each order as a row of the shape the packs control draws, under one line that counts them.
    const pays = within(result).getByTestId('order-first-lost');
    expect(pays).toHaveTextContent(F.lostHead(look.lost.total));
    const o = look.lost.orders[0];
    const row = within(pays).getByTestId(`order-first-lost-${o.position}`);
    expect(row).toHaveClass('pk-row');
    expect(row).toHaveTextContent(
      [
        o.customerName,
        `queue ${o.position}`,
        R.rowDue(o.committedShipDate),
        R.BECOMES_SHORT,
        ...(o.shortOf.length ? [R.rowLacks(o.shortOf)] : []),
        R.rowBaskets(o.remainingBaskets),
      ].join(', '),
    );
    expect(within(row).getByText(R.BECOMES_SHORT).closest('.pk-tag')!.querySelector('svg')).not.toBeNull();
    const balance = within(result).getByTestId('order-first-balance');
    expect(balance).toHaveTextContent(`Gained ${look.ordersGained} order`);
    expect(balance).toHaveTextContent(`lost ${look.ordersLost} order`);
    expect(balance).toHaveTextContent('Net:');
    expect(balance).toHaveTextContent(F.NOTHING_RECORDED);
    // The net carries the look's weight: its own words in weight 600.
    const net = within(balance).getByTestId('order-first-net');
    expect(net).toHaveTextContent(/^Net: .+\.$/);
    expect(net).toHaveTextContent(F.balanceNet(look));
    expect(net).toHaveStyle({ fontWeight: '600' });
    expect(within(result).getByTestId('order-first-rules')).toHaveTextContent(
      'This order first, then committed ship date, then date placed. Shelf life: 21 days, last day',
    );
    // Its ship date is the planning date's, so no ship-date clause.
    expect(result).not.toHaveTextContent('keeps its ship date');
    expect(firstCalls(calls)).toHaveLength(1);
  });

  it('says an order due after the planning date keeps its ship date for the shelf-life check, and names the other order it frees', async () => {
    mockApi();
    const board = await boardFigures();
    const look = byName('Snowcap Outfitters', (l) => l.order.keepsShipDate);
    show(look.order.orderId, board);
    await userEvent.click(await screen.findByTestId('order-first-button'));
    const line = await screen.findByTestId('order-first-line');
    expect(line).toHaveTextContent(
      F.firstLine(look.order, look.rulesInForce.planningDate).replace(/\s+/g, ' '),
    );
    expect(line).toHaveTextContent("At the front of the queue, Snowcap Outfitters' order could be packed");
    expect(line).toHaveTextContent('It keeps its ship date of');
    expect(line).toHaveTextContent('for the shelf-life check.');
    const others = look.gained.orders.filter((o) => o.orderId !== look.order.orderId);
    expect(others.length).toBeGreaterThan(0);
    expect(line).toHaveTextContent(others[0].customerName);
  });

  it('shows no button for an order whose stock does not last, and says before any press that going first would not help', async () => {
    const { calls } = mockApi();
    const board = await boardFigures();
    const look = byName('Hilltop General Store');
    show(look.order.orderId, board);
    const line = await screen.findByTestId('order-first-not-helped');
    expect(line).toHaveTextContent(
      'Going first would not help: even at the front of the queue, not enough of the',
    );
    expect(line).toHaveTextContent('lasts long enough for its ship date.');
    expect(screen.queryByTestId('order-first-button')).toBeNull();
    expect(firstCalls(calls)).toHaveLength(0);
    // The real start agrees: first in the queue it is still not ready.
    expect(look.order.helps).toBe(false);
    expect(look.order.stateFirst).not.toBe('ready');
  });

  it('shows nothing for a ready order', async () => {
    mockApi();
    const board = await boardFigures();
    const b = await getBoard({ tab: 'due_now' });
    const ready = b.items.find((r) => r.state === 'ready')!;
    show(ready.orderId, board);
    await screen.findByTestId('evidence-heading');
    await waitFor(() => expect(screen.getByTestId('evidence-panel')).not.toHaveTextContent('Loading'));
    expect(screen.queryByTestId('order-first')).toBeNull();
  });

  it('decides the button from the evidence alone: every blocker taken by earlier orders', async () => {
    mockApi();
    const ev = await getOrderEvidence(LAKEVIEW);
    expect(goingFirstHelps(ev)).toBe(true);
    const lasting: OrderEvidence = { ...ev, blockers: [{ ...ev.blockers[0], cause: 'shelf_life' }] };
    expect(goingFirstHelps(lasting)).toBe(false);
    // Short for both reasons: an ingredient taken by earlier orders and another whose stock does not last. Going first
    // frees the one and not the other, so no button, and the sentence names only the ingredient that does not last.
    const both: OrderEvidence = {
      ...ev,
      blockers: [
        { ...ev.blockers[0], cause: 'taken_by_earlier_orders', partName: 'Candy Canes (12 ct)' },
        { ...ev.blockers[0], cause: 'shelf_life', partName: 'Peppermint Bark (8 oz)' },
      ],
    };
    expect(goingFirstHelps(both)).toBe(false);
    expect(F.notHelpedLine(both.blockers)).toBe(
      'Going first would not help: even at the front of the queue, not enough of the peppermint bark in stock lasts long enough for its ship date.',
    );
    const none: OrderEvidence = { ...ev, blockers: [{ ...ev.blockers[0], cause: 'no_free_stock' }] };
    expect(goingFirstHelps(none)).toBe(false);
    expect(F.notHelpedLine(none.blockers)).toBe(
      `Going first would not help: even at the front of the queue, there is not enough free stock of ${F.partsInWords([ev.blockers[0].partName])}.`,
    );
    expect(F.partsInWords(['Candy Canes (12 ct)', 'Peppermint Bark (8 oz)'])).toBe(
      'candy canes and peppermint bark',
    );
    expect(F.partsInWords(['A', 'B', 'C', 'D', 'E'])).toBe('a, b, c and 2 more ingredients');
    const ready: OrderEvidence = { ...ev, order: { ...ev.order, state: 'ready' }, blockers: [] };
    expect(goingFirstHelps(ready)).toBe(false);
  });

  it('the mock holds a look for each order it names, with its own context', async () => {
    mockApi();
    for (const id of lookOrders()) {
      const r = await fetch(`http://localhost/contrast/api/v1/orders/${id}/first`);
      expect(r.status).toBe(200);
      const body = (await r.json()) as OrderFirstLook;
      expect(body.order.orderId).toBe(id);
      expect(body.recorded).toBe(false);
    }
  });

  it.each(['light', 'dark'] as const)(
    'has no accessibility violation before and after the press (%s)',
    async (scheme) => {
      mockApi();
      const board = await boardFigures();
      const view = show(LAKEVIEW, board, scheme);
      await screen.findByTestId('order-first-button');
      expect(await axeViolations(view.container)).toEqual([]);
      await userEvent.click(screen.getByTestId('order-first-button'));
      await screen.findByTestId('order-first-result');
      expect(await axeViolations(view.container)).toEqual([]);
    },
  );
});

describe('a look of another plan is never left on screen', () => {
  const context = (planId: string) => ({
    workspaceId: 'base',
    kind: 'base',
    scenario: 'friday',
    state: 'active',
    generation: 1,
    revision: 0,
    planId,
    planRevision: Number(planId.split('-')[2]),
    planningDate: '2026-12-11',
    rulesHash: 'x',
    snapshotId: 'crunchco-2026-12-11',
    readOnly: false,
    expiresAt: null,
  });

  /** A fetch that answers the look with the plan id and the lost orders the test sets. */
  function answering() {
    const state = {
      planId: 'pl-1-1',
      lostTotal: lookOf(LAKEVIEW).lost.total,
      gate: Promise.resolve(),
      calls: 0,
    };
    vi.stubGlobal('fetch', async (input: RequestInfo | URL) => {
      state.calls += 1;
      await state.gate;
      const look = lookOf(LAKEVIEW);
      const lost = state.lostTotal === 0 ? { total: 0, orders: [], more: 0 } : look.lost;
      const body = { ...look, context: context(state.planId), lost, ordersLost: state.lostTotal };
      void input;
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    return state;
  }

  async function evidence() {
    mockApi();
    const ev = await getOrderEvidence(LAKEVIEW);
    vi.unstubAllGlobals();
    return ev;
  }

  function mount(ev: OrderEvidence, planId: string) {
    const client = createQueryClient();
    const ui = (p: string) => (
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <OrderFirst evidence={ev} planId={p} />
        </QueryClientProvider>
      </MantineProvider>
    );
    const view = render(ui(planId));
    return { ...view, client, plan: (p: string) => view.rerender(ui(p)) };
  }

  it('works the look out again by itself when the plan changes, and shows the old one meanwhile never', async () => {
    const ev = await evidence();
    const state = answering();
    const view = mount(ev, 'pl-1-1');
    await userEvent.click(screen.getByTestId('order-first-button'));
    expect(await screen.findByTestId('order-first-result')).toHaveAttribute('data-plan-id', 'pl-1-1');
    expect(screen.getByTestId('order-first-lost')).not.toHaveTextContent('No ready order');
    // The plan moves on: until the new look is in, the old one is gone and the block says it is worked out again.
    let open!: () => void;
    state.gate = new Promise<void>((done) => (open = done));
    state.planId = 'pl-1-2';
    state.lostTotal = 0;
    view.plan('pl-1-2');
    expect(screen.queryByTestId('order-first-result')).toBeNull();
    expect(await screen.findByTestId('order-first-working')).toHaveTextContent(F.FIRST_AGAIN);
    open();
    expect(await screen.findByTestId('order-first-result')).toHaveAttribute('data-plan-id', 'pl-1-2');
    expect(screen.getByTestId('order-first-lost')).toHaveTextContent('No ready order would become short.');
    expect(state.calls).toBe(2);
  });

  it('does not show an answer worked out on a newer plan than the board shows: it reads the board again once, and asks the look no more', async () => {
    const ev = await evidence();
    const state = answering();
    // The plan moved on in another window after this page read the board: the look answers on the newer plan.
    state.planId = 'pl-1-2';
    const view = mount(ev, 'pl-1-1');
    const readAgain = vi.spyOn(view.client, 'invalidateQueries');
    await userEvent.click(screen.getByTestId('order-first-button'));
    await waitFor(() => expect(readAgain).toHaveBeenCalledWith({ queryKey: ['board'] }));
    expect(readAgain).toHaveBeenCalledWith({ queryKey: ['evidence'] });
    expect(screen.queryByTestId('order-first-result')).toBeNull();
    expect(screen.getByTestId('order-first-working')).toHaveTextContent(F.FIRST_AGAIN);
    // Some time later the look has still been asked once only, and the board was read again once.
    await new Promise((done) => setTimeout(done, 300));
    expect(state.calls).toBe(1);
    expect(readAgain.mock.calls.filter(([f]) => JSON.stringify(f) === '{"queryKey":["board"]}')).toHaveLength(
      1,
    );
    // The board comes back on the newer plan: the answer in hand is shown, with no look asked again.
    view.plan('pl-1-2');
    expect(await screen.findByTestId('order-first-result')).toHaveAttribute('data-plan-id', 'pl-1-2');
    expect(state.calls).toBe(1);
  });
});
