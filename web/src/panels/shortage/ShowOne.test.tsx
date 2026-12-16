import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getOrderEvidence, getShortage, getShortagePacks } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import {
  lostByPartOf,
  type BoardResponse,
  type InboundView,
  type ShortageDetail,
  type ShortagePacks,
} from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { FixBlock, recommendedAimOf } from './FixBlock';
import { packsKey } from './packs';
import * as O from './showOneWords';
import * as P from './words';
import counted from './packs-counts.json';

const EPISODE = 'se-1-PART001-1';
/** The late shipment, 440 packs of candy canes from Cocoa Ridge Chocolatiers. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const WAIT = { timeout: 5_000 };

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

/** What a real start answered for the late shipment under CONTRAST_SHELF_LIFE_LAST_DAY=counts, its lists cut. */
const other = counted as unknown as {
  packs: ShortagePacks['packs'];
  order: ShortagePacks['order'];
  at: ShortagePacks['at'][];
};
const otherAt = (n: number) => other.at.find((a) => a.quantity === n)!;

/** The late shipment's effect as the other reading gives it, from that reading's answer at the full quantity. */
function underCounts(detail: ShortageDetail) {
  const ship = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
  const at = otherAt(other.packs.fullQuantity);
  ship.whatItFrees = {
    ...ship.whatItFrees,
    ordersGained: at.ordersGained,
    gainedDueNow: at.gainedDueNow,
    basketsGained: at.basketsGained,
    ordersLost: at.ordersLost,
    basketsLost: at.basketsLost,
    netOrders: at.netOrders,
    netBaskets: at.netBaskets,
    lostByPart: at.lostByPart,
    lostOrders: {
      total: at.lost.total,
      more: at.lost.more,
      orders: at.lost.orders.map((o) => ({
        orderId: o.orderId,
        position: o.position,
        customerName: o.customerName,
        committedShipDate: o.committedShipDate,
        dueGroup: o.dueGroup,
        remainingBaskets: o.remainingBaskets,
        shortOf: o.shortOf.map((p) => ({ partId: p.partId, partName: p.partName })),
      })),
    },
  };
}

async function show(
  change?: (detail: ShortageDetail) => void,
  prime?: (client: QueryClient, detail: ShortageDetail) => void,
) {
  const mock = mockApi();
  const detail = await getShortage(EPISODE);
  const board = await getBoard();
  change?.(detail);
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  prime?.(client, detail);
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  await screen.findByTestId('shortage-result', {}, WAIT);
  return { ...view, ...mock, detail, board: board as BoardResponse };
}

/** The reads made so far of the order's evidence and of the packs at one quantity. */
const reads = (calls: Request[], orderId: string, quantity: number) =>
  calls.filter((r) => {
    const u = new URL(r.url);
    return (
      u.pathname.endsWith(`/orders/${orderId}/evidence`) ||
      (u.pathname.endsWith('/packs') && u.searchParams.get('quantity') === String(quantity))
    );
  });

describe('Show me one', () => {
  it('opens the first ready order the late shipment makes short, with what it needs now and who takes it after', async () => {
    const user = userEvent.setup();
    const { detail, board, calls, container } = await show();
    const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const e = late.whatItFrees;
    const first = e.lostOrders!.orders[0];
    const part = first.shortOf[0];
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    // The button stands on the late shipment's tile, after its count of ready orders made short, which carries the
    // warning's icon; the tile of the shipment that costs none has neither.
    const button = screen.getByRole('button', { name: O.showMeOneName(e.ordersLost!) });
    expect(button).toHaveTextContent(O.SHOW_ME_ONE);
    expect(within(screen.getByTestId('result-all-dates')).getByRole('button')).toBe(button);
    expect(
      within(screen.getByTestId('result-all-dates')).getByText(String(e.ordersLost)),
    ).toBeInTheDocument();
    expect(screen.getByTestId('result-all-dates').querySelector('.sh-result-warn')).not.toBeNull();
    expect(within(screen.getByTestId('lead-all-dates')).queryByRole('button')).toBeNull();
    expect(screen.getByTestId('lead-all-dates').querySelector('.sh-result-warn')).toBeNull();
    // Nothing is read for it until it is pressed.
    expect(button).toHaveAttribute('aria-expanded', 'false');
    expect(reads(calls, first.orderId, full)).toEqual([]);

    await user.click(button);
    expect(button).toHaveAttribute('aria-expanded', 'true');
    const panel = screen.getByTestId('show-one');
    expect(button).toHaveAttribute('aria-controls', panel.id);
    // At once: the order, its place and its day, from the shortage's own list.
    expect(screen.getByTestId('show-one-order')).toHaveTextContent(
      O.showOneOrder(first.customerName, first.position, first.committedShipDate),
    );
    expect(lostByPartOf(e)).toHaveLength(1);
    expect(screen.getByTestId('show-one-why')).toHaveTextContent(
      O.showOneWhy({
        lost: e.ordersLost!,
        receivedPart: detail.shortage.partName,
        partName: part.partName,
        openOrders: board.summary.openOrders,
      }),
    );
    // Before: what the order needs and what is left at its turn, as its evidence gives them.
    const evidence = await getOrderEvidence(first.orderId);
    const needs = evidence.parts.find((p) => p.partId === part.partId)!;
    expect(await screen.findByTestId('show-one-before', {}, WAIT)).toHaveTextContent(
      O.showOneBefore(needs.needed, needs.partName, needs.availableAtTurn),
    );
    // After: what it lacks once the whole shipment is in, and the orders that take it first, as the packs answer at the
    // full quantity gives them.
    const packs = await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full });
    const taken = packs.at.lost.orders
      .find((o) => o.orderId === first.orderId)!
      .shortOf.find((p) => p.partId === part.partId)!.takenBy;
    const after = await screen.findByTestId('show-one-after', {}, WAIT);
    expect(after).toHaveTextContent(
      O.showOneAfter({
        full,
        receivedPart: detail.shortage.partName,
        partName: part.partName,
        takenBy: taken,
      }),
    );
    expect(after).toHaveTextContent(
      `${taken.total} orders the packs make ready come earlier in the queue and take it first, the nearest ${taken.orders[0].customerName} (queue ${taken.orders[0].position}).`,
    );
    expect(screen.getByTestId('show-one-queue')).toHaveTextContent(
      "More stock frees more orders; the queue's order decides who gets the gingerbread cookies.",
    );
    expect(screen.getByTestId('show-one-board')).toHaveAccessibleName(
      `Show on the board: ${first.customerName}, position ${first.position}`,
    );
    // The two reads, made on the press.
    expect(new Set(reads(calls, first.orderId, full).map((r) => new URL(r.url).pathname)).size).toBe(2);
    expect(await axeViolations(container)).toEqual([]);

    // Pressed again, it closes.
    await user.click(button);
    expect(button).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('show-one')).toBeNull();
  });

  it('shows the order at once, then a line that waits for each read', async () => {
    const user = userEvent.setup();
    await show();
    // The order's evidence and the packs at a quantity answer only when the test lets them.
    let release = () => {};
    const held = new Promise<void>((done) => (release = done));
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const u = new URL(url, 'http://localhost');
      if (u.pathname.endsWith('/evidence') || u.searchParams.has('quantity')) await held;
      return inner(input, init);
    });
    await user.click(screen.getByRole('button', { name: /^Show me one/ }));
    const panel = screen.getByTestId('show-one');
    expect(within(panel).getByTestId('show-one-order')).toBeInTheDocument();
    expect(within(panel).getByTestId('show-one-before-wait')).toHaveTextContent(O.SHOW_ONE_COUNTING);
    expect(within(panel).getByTestId('show-one-after-wait')).toHaveTextContent(O.SHOW_ONE_CHECKING);
    release();
    await waitFor(() => expect(within(panel).queryByRole('status')).toBeNull(), WAIT);
    expect(within(panel).getByTestId('show-one-before')).toBeInTheDocument();
    expect(within(panel).getByTestId('show-one-after')).toBeInTheDocument();
  });

  it('closes when another shipment is picked in the picture', async () => {
    const user = userEvent.setup();
    await show();
    await user.click(screen.getByRole('button', { name: /^Show me one/ }));
    expect(screen.getByTestId('show-one')).toBeInTheDocument();
    const chips = document.querySelector<HTMLElement>('.sh-shipment-chips')!;
    const another = within(chips)
      .getAllByRole('button', { pressed: false })
      .find((b) => !b.hasAttribute('aria-expanded'))!;
    const late = within(chips).getByRole('button', { pressed: true });
    await user.click(another);
    expect(screen.queryByTestId('show-one')).toBeNull();
    // Picking the late shipment back finds it closed, until it is pressed again.
    await user.click(late);
    expect(late).toHaveAttribute('aria-pressed', 'true');
    expect(screen.queryByTestId('show-one')).toBeNull();
    expect(screen.getByRole('button', { name: /^Show me one/ })).toHaveAttribute('aria-expanded', 'false');
  });

  it('names the ingredient for all the ready orders made short only where they all lack that one', async () => {
    const user = userEvent.setup();
    const { detail } = await show((d) => {
      const late = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      const one = lostByPartOf(late.whatItFrees)![0];
      late.whatItFrees = {
        ...late.whatItFrees,
        lostByPart: [one, { ...one, partId: 'PART009', partName: 'Peppermint Bark' }],
      };
    });
    const e = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees;
    await user.click(screen.getByRole('button', { name: /^Show me one/ }));
    expect(screen.getByTestId('show-one-why')).toHaveTextContent(
      `These ${e.ordersLost} were ready: the packs make orders earlier in the queue ready, and those take what these need first.`,
    );
    expect(screen.getByTestId('show-one-queue')).toHaveTextContent(
      "More stock frees more orders; the queue's order decides who gets each ingredient.",
    );
  });

  it('names the first order and its takers from the other reading of the 21st day', async () => {
    const user = userEvent.setup();
    const full = other.packs.fullQuantity;
    const { detail, board } = await show(underCounts, (client, d) =>
      client.setQueryData(packsKey(EPISODE, d.context.planId, LATE, null, full), {
        context: d.context,
        packs: other.packs,
        order: null,
        at: otherAt(full),
      } satisfies ShortagePacks),
    );
    const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const lost = otherAt(full).lost;
    const first = lost.orders[0];
    const part = first.shortOf[0];
    await user.click(screen.getByRole('button', { name: O.showMeOneName(lost.total) }));
    expect(screen.getByTestId('show-one-order')).toHaveTextContent(
      O.showOneOrder(first.customerName, first.position, first.committedShipDate),
    );
    const needs = (await getOrderEvidence(first.orderId)).parts.find((p) => p.partId === part.partId)!;
    expect(await screen.findByTestId('show-one-before', {}, WAIT)).toHaveTextContent(
      O.showOneBefore(needs.needed, needs.partName, needs.availableAtTurn),
    );
    expect(screen.getByTestId('show-one-after')).toHaveTextContent(
      `With all ${full} packs received: short of gingerbread cookies. ${part.takenBy.total} orders the packs make ready come earlier in the queue and take it first, the nearest ${part.takenBy.orders[0].customerName} (queue ${part.takenBy.orders[0].position}).`,
    );
    expect(screen.getByTestId('show-one-why')).toHaveTextContent(
      `These ${late.whatItFrees.ordersLost} were ready: the packs make orders earlier in the queue ready, and those take the gingerbread cookies first. Counted over all ${board.summary.openOrders} open orders, not only this week's.`,
    );
  });

  it('stands only where the shipment makes a ready order short', async () => {
    await show((d) => {
      const late = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      late.whatItFrees = {
        ...late.whatItFrees,
        ordersLost: 0,
        basketsLost: 0,
        netOrders: late.whatItFrees.ordersGained,
        lostByPart: [],
        lostOrders: { total: 0, more: 0, orders: [] },
      };
    });
    expect(screen.queryByRole('button', { name: /^Show me one/ })).toBeNull();
    expect(document.querySelector('.sh-result-warn')).toBeNull();
    expect(screen.queryByTestId('show-one-why')).toBeNull();
  });
});

describe('the words of Show me one', () => {
  it('says each line from its figures, in the singular too', () => {
    expect(O.showOneOrder('Evergreen Grocers', 255, '2026-12-25')).toBe(
      'Evergreen Grocers, queue 255, due Fri 25 Dec: ready now.',
    );
    expect(O.showOneBefore(2, 'Gingerbread Cookies (10 ct)', 64)).toBe(
      'It needs 2 packs of gingerbread cookies; 64 are left at its turn.',
    );
    expect(O.showOneBefore(1, 'Gingerbread Cookies (10 ct)', 1)).toBe(
      'It needs 1 pack of gingerbread cookies; 1 is left at its turn.',
    );
    const t = (total: number) => ({
      total,
      orders: [{ customerName: 'Main Street Market', position: 249 }],
    });
    const after = (takenBy: ReturnType<typeof t> | null) =>
      O.showOneAfter({
        full: 440,
        receivedPart: 'Candy Canes (12 ct)',
        partName: 'Gingerbread Cookies (10 ct)',
        takenBy,
      });
    expect(after(t(58))).toBe(
      'With all 440 packs received: short of gingerbread cookies. 58 orders the packs make ready come earlier in the queue and take it first, the nearest Main Street Market (queue 249).',
    );
    expect(after(t(1))).toBe(
      'With all 440 packs received: short of gingerbread cookies. 1 order the packs make ready comes earlier in the queue and takes it first: Main Street Market (queue 249).',
    );
    expect(after(null)).toBe('With all 440 packs received: short of gingerbread cookies.');
    expect(
      O.showOneWhy({
        lost: 1,
        receivedPart: 'Candy Canes (12 ct)',
        partName: 'Dark Chocolate Santas',
        openOrders: null,
      }),
    ).toBe(
      "This one was ready: the packs make orders earlier in the queue ready, and those take the dark chocolate Santas first. Counted over all open orders, not only this week's.",
    );
    expect(
      O.showOneWhy({ lost: 2, receivedPart: 'Candy Canes (12 ct)', partName: null, openOrders: 504 }),
    ).toBe(
      "These 2 were ready: the packs make orders earlier in the queue ready, and those take what these need first. Counted over all 504 open orders, not only this week's.",
    );
    expect(O.showOneQueue(null)).toBe(
      "More stock frees more orders; the queue's order decides who gets each ingredient.",
    );
  });
});

describe("the recommendation's aim, under what to do first", () => {
  const aim = () => screen.queryByTestId('shortage-aim');

  it('says why the rules recommend their shipment where the late one frees more in all, under either reading', async () => {
    for (const change of [undefined, underCounts]) {
      const { detail, unmount } = await show(change);
      const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees;
      const net = late.ordersGained! - late.ordersLost!;
      const b = detail.shortage.figures.blockedOrders;
      expect(aim()).toHaveTextContent(
        `They free all ${b.overdue + b.today} orders due now with none lost. The late 440 free more overall (net +${net}) but lose ${late.ordersLost} ready orders.`,
      );
      expect(within(screen.getByTestId('shortage-action')).getByTestId('shortage-aim')).toBe(aim());
      unmount();
    }
  });

  it('says nothing once a decision is in force, with one shipment, or where the rules fall back on the late one', async () => {
    const base = await (async () => {
      mockApi();
      return getShortage(EPISODE);
    })();
    expect(recommendedAimOf(base)).not.toBeNull();
    // A decision made.
    const decided = structuredClone(base);
    decided.shortage.decisionIssue!.state = 'decided';
    expect(recommendedAimOf(decided)).toBeNull();
    // One shipment only: the rules' own.
    const one = structuredClone(base);
    const lead = one.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    one.evidence.inbound = one.evidence.inbound.filter((s: InboundView) => s.shipmentId === lead.shipmentId);
    expect(recommendedAimOf(one)).toBeNull();
    // The fallback: the rules ask the dock about the late shipment itself, which makes ready orders short.
    const fallback = structuredClone(base);
    fallback.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!.shipmentId = LATE;
    expect(recommendedAimOf(fallback)).toBeNull();
    // The late shipment's net no larger than the rules' shipment's.
    const smaller = structuredClone(base);
    const late = smaller.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees;
    late.ordersGained = 56;
    expect(recommendedAimOf(smaller)).toBeNull();
    // Drawn: nothing under what to do first once the decision is made.
    await show((d) => {
      d.shortage.decisionIssue!.state = 'decided';
    });
    expect(aim()).toBeNull();
  });
});

describe('the tiles before the board answers', () => {
  it('keep the tile of the orders due now in its place, waiting, until the board fills it in', async () => {
    mockApi();
    const detail = await getShortage(EPISODE);
    const board = await getBoard();
    const client = createQueryClient();
    renderUi(
      <QueryClientProvider client={client}>
        <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
      </QueryClientProvider>,
    );
    await screen.findByTestId('shortage-result', {}, WAIT);
    // Both shipments' tiles: the one the rules lead with and the one picked in the picture.
    const tiles = ['lead-due-now', 'result-due-now'];
    for (const id of tiles) {
      const frame = screen.getByTestId(`${id}-wait`);
      expect(frame).toHaveAttribute('aria-busy', 'true');
      expect(frame).toHaveTextContent(P.RESULT_DUE_NOW);
      expect(frame).toHaveTextContent(P.RESULT_DUE_NOW_WAITING);
      expect(frame).toHaveClass('sh-result-tile-due');
      expect(screen.queryByTestId(id)).toBeNull();
    }
    act(() => {
      client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
    });
    const ready = board.summary.dueNow.ready.orders;
    for (const id of tiles) {
      const tile = await screen.findByTestId(id, {}, WAIT);
      expect(within(tile).getAllByText(String(ready))[0]).toBeInTheDocument();
      expect(screen.queryByTestId(`${id}-wait`)).toBeNull();
    }
  });
});

describe('Show me one leads to 119 and 120', () => {
  it('ends with "Compare 119 and 120 packs" where the control shows the same shipment, and it lands there', async () => {
    const user = userEvent.setup();
    const before = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = function () {};
    try {
      await show();
      const first = (await getShortagePacks(EPISODE, { shipmentId: LATE, orderId: null })).packs.firstLoss!;
      await user.click(screen.getByRole('button', { name: /^Show me one/ }));
      const link = await within(screen.getByTestId('show-one')).findByRole(
        'button',
        { name: `Compare ${first - 1} and ${first} packs` },
        WAIT,
      );
      // Beside "Show on the board".
      expect(link.previousElementSibling).toBe(screen.getByTestId('show-one-board'));
      const slider = await screen.findByRole(
        'slider',
        { name: /^Packs of candy canes received from / },
        WAIT,
      );
      await user.click(screen.getByTestId('packs-stop-whole'));
      await user.click(link);
      expect(slider).toHaveValue(String(first - 1));
      expect(screen.getByTestId('packs-stop-loss')).toHaveFocus();
      await user.keyboard('{Enter}');
      expect(slider).toHaveValue(String(first));
    } finally {
      Element.prototype.scrollIntoView = before;
    }
  });

  it('has no such link where the control shows another shipment', async () => {
    const user = userEvent.setup();
    await show();
    await user.click(screen.getByRole('button', { name: /^Show me one/ }));
    await screen.findByTestId('show-one-compare', {}, WAIT);
    // Another shipment picked for the control, the one the rules lead with, whose tiles have no Show me one: the panel
    // of the late shipment stays only through its own tile, so the link goes with the control's shipment.
    const chips = document.querySelector<HTMLElement>('.sh-shipment-chips')!;
    const another = within(chips)
      .getAllByRole('button', { pressed: false })
      .find((b) => !b.hasAttribute('aria-expanded'))!;
    await user.click(another);
    await waitFor(() => expect(screen.queryByTestId('show-one-compare')).toBeNull());
  });
});
