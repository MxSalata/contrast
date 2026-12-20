import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes, useParams } from 'react-router';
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
/** A name read from an answer, made safe to stand inside a pattern as itself. */
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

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
    // The button stands in the late shipment's row, under its count of ready orders made short, which carries the
    // warning's icon; the row of the shipment that costs none has neither.
    const button = screen.getByRole('button', {
      name: O.whyThisOrderName(e.ordersLost!, first.customerName),
    });
    expect(button).toHaveTextContent(O.WHY_THIS_ORDER);
    // It is the cell's first button; "All 9" stands beside it.
    expect(within(screen.getByTestId('result-lost')).getAllByRole('button')[0]).toBe(button);
    expect(within(screen.getByTestId('result-lost')).getAllByRole('button')).toHaveLength(2);
    expect(within(screen.getByTestId('result-lost')).getByText(String(e.ordersLost))).toBeInTheDocument();
    expect(screen.getByTestId('result-lost').querySelector('.cmp-warn')).not.toBeNull();
    expect(within(screen.getByTestId('lead-lost')).queryByRole('button')).toBeNull();
    expect(screen.getByTestId('lead-lost').querySelector('.cmp-warn')).toBeNull();
    // Nothing is read for it until it is pressed.
    expect(button).toHaveAttribute('aria-expanded', 'false');
    expect(reads(calls, first.orderId, full)).toEqual([]);
    // Before any press, the order it opens is named between the count and the button, from the shortage's own answer:
    // its store, its ship day and what it is short of; and again under the table, for a table too narrow to hold it.
    const line = O.oneInView(
      first.customerName,
      first.committedShipDate,
      first.shortOf.map((p) => p.partName),
    );
    expect(line).toMatch(
      new RegExp(`^${escape(first.customerName)} · ships \\w{3} \\d{1,2} \\w{3} · short of `),
    );
    const named = within(screen.getByTestId('result-lost')).getByTestId('result-all-dates-one');
    expect(named).toHaveTextContent(line);
    expect(named.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(
      screen.getByTestId('result-lost').querySelector('.cmp-fig')!.compareDocumentPosition(named) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(screen.getByTestId('result-all-dates-one-below')).toHaveTextContent(
      `One of the ${e.ordersLost}: ${line}`,
    );
    expect(screen.queryByTestId('lead-all-dates-one')).toBeNull();
    expect(screen.queryByTestId('lead-all-dates-one-below')).toBeNull();

    await user.click(button);
    expect(button).toHaveAttribute('aria-expanded', 'true');
    const panel = screen.getByTestId('show-one');
    expect(button).toHaveAttribute('aria-controls', panel.id);
    // At once: the order, its place and its day, from the shortage's own list.
    expect(screen.getByTestId('show-one-order')).toHaveTextContent(
      O.showOneHead(first.customerName, first.position, first.committedShipDate),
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
      `${O.oneNeeds(needs.needed, needs.partName)} ${O.oneLeft(needs.availableAtTurn)}`,
    );
    // After: what it lacks once the whole shipment is in, and the orders that take it first, as the packs answer at the
    // full quantity gives them.
    const packs = await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full });
    const lacking = packs.at.lost.orders
      .find((o) => o.orderId === first.orderId)!
      .shortOf.find((p) => p.partId === part.partId)!;
    const taken = lacking.takenBy;
    const after = await screen.findByTestId('show-one-after', {}, WAIT);
    expect(after).toHaveTextContent(
      `${O.oneMissing(lacking.shortfall, part.partName)} ${O.oneLeft(lacking.availableAtTurn)}`,
    );
    expect(screen.getByTestId('show-one-takers')).toHaveTextContent(
      `${taken.total} orders the packs make ready come earlier in the queue and take the gingerbread cookies first, the nearest ${taken.orders[0].customerName} (queue ${taken.orders[0].position}).`,
    );
    expect(screen.getByTestId('show-one-with-all')).toHaveTextContent(
      O.oneWithAll(full, detail.shortage.partName),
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
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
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
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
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
    expect(screen.getByRole('button', { name: /^Why this order\?/ })).toHaveAttribute(
      'aria-expanded',
      'false',
    );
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
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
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
    await user.click(
      screen.getByRole('button', {
        name: O.whyThisOrderName(lost.total, late.whatItFrees.lostOrders!.orders[0].customerName),
      }),
    );
    expect(screen.getByTestId('show-one-order')).toHaveTextContent(
      O.showOneHead(first.customerName, first.position, first.committedShipDate),
    );
    const needs = (await getOrderEvidence(first.orderId)).parts.find((p) => p.partId === part.partId)!;
    expect(await screen.findByTestId('show-one-before', {}, WAIT)).toHaveTextContent(
      `${O.oneNeeds(needs.needed, needs.partName)} ${O.oneLeft(needs.availableAtTurn)}`,
    );
    expect(screen.getByTestId('show-one-with-all')).toHaveTextContent(`With all ${full} packs received`);
    expect(screen.getByTestId('show-one-after')).toHaveTextContent('Lacks gingerbread cookies.');
    expect(screen.getByTestId('show-one-takers')).toHaveTextContent(
      `${part.takenBy.total} orders the packs make ready come earlier in the queue and take the gingerbread cookies first, the nearest ${part.takenBy.orders[0].customerName} (queue ${part.takenBy.orders[0].position}).`,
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
    expect(screen.queryByRole('button', { name: /^Why this order\?/ })).toBeNull();
    expect(document.querySelector('.cmp-warn')).toBeNull();
    expect(screen.queryByTestId('show-one-why')).toBeNull();
  });

  it('brings the order it opens into view and says which order opened, the focus staying on the button', async () => {
    const scrolled = vi.fn();
    const was = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = scrolled;
    try {
      const user = userEvent.setup();
      const { detail } = await show();
      const first = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees.lostOrders!
        .orders[0];
      const button = screen.getByRole('button', { name: /^Why this order\?/ });
      // Its words are one piece under one underline, the chevron beside them.
      expect(button.querySelector('.cmp-show-one-words')!.textContent).toBe(O.WHY_THIS_ORDER);
      const said = screen.getByTestId('show-one-said');
      expect(said).toHaveAttribute('role', 'status');
      expect(said).toBeEmptyDOMElement();
      expect(scrolled).not.toHaveBeenCalled();
      await user.click(button);
      const panel = screen.getByTestId('show-one');
      await waitFor(() => expect(scrolled).toHaveBeenCalledTimes(1));
      expect(scrolled.mock.contexts[0]).toBe(panel);
      expect(scrolled.mock.calls[0][0]).toMatchObject({ block: 'nearest' });
      expect(said).toHaveTextContent(
        O.showOneHead(first.customerName, first.position, first.committedShipDate),
      );
      expect(button).toHaveFocus();
      await user.click(button);
      expect(screen.queryByTestId('show-one')).toBeNull();
      expect(said).toBeEmptyDOMElement();
      expect(scrolled).toHaveBeenCalledTimes(1);
    } finally {
      Element.prototype.scrollIntoView = was;
    }
  });
});

describe('the words of Show me one', () => {
  it('names the order under the count by its store, day and ingredients, and under the table as one of them', () => {
    const one = O.oneInView('Hilltop General Store', '2026-12-24', ['Gingerbread Cookies (6 ct)']);
    expect(one).toBe('Hilltop General Store · ships Thu 24 Dec · short of gingerbread cookies');
    expect(O.oneInView('Hilltop General Store', '2026-12-24', [])).toBe(
      'Hilltop General Store · ships Thu 24 Dec',
    );
    expect(O.oneInViewBelow(9, one)).toBe(
      'One of the 9: Hilltop General Store · ships Thu 24 Dec · short of gingerbread cookies',
    );
    expect(O.oneInViewBelow(1, one)).toBe(
      'The one made short: Hilltop General Store · ships Thu 24 Dec · short of gingerbread cookies',
    );
    expect(O.whyThisOrderName(9, 'Hilltop General Store')).toBe(
      'Why this order? Hilltop General Store is one of the 9 ready orders made short',
    );
    expect(O.whyThisOrderName(1, 'Hilltop General Store')).toBe(
      'Why this order? Hilltop General Store is the ready order made short',
    );
  });

  it('says each line from its figures, in the singular too', () => {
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

describe('the table before the board answers', () => {
  it('keeps the cell of the orders due now in its place, waiting, until the board fills it in', async () => {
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
    // Both shipments' rows: the one the rules lead with and the one picked in the picture.
    const tiles = ['lead-due-now', 'result-due-now'];
    for (const id of tiles) {
      const frame = screen.getByTestId(`${id}-wait`);
      expect(frame).toHaveAttribute('aria-busy', 'true');
      expect(frame).toHaveTextContent(P.RESULT_DUE_NOW_WAITING);
      // In the column of the orders due now, under its head.
      expect(frame.tagName).toBe('TD');
      expect(frame.parentElement!.children[1]).toBe(frame);
      expect(screen.queryByTestId(id)).toBeNull();
    }
    expect(screen.getAllByRole('columnheader')[2]).toHaveTextContent(P.RESULT_DUE_NOW);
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
      await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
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
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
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

describe('Show me one as before and after', () => {
  it('opens the order as two cells, Now and With all the packs received, with the takers and the why under them', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const first = late.whatItFrees.lostOrders!.orders[0];
    const part = first.shortOf[0];
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const panel = screen.getByRole('region', { name: O.showOneName(`the late ${full}`) });
    expect(panel).toBe(screen.getByTestId('show-one'));
    // The head: the store, its place and its day, from the shortage's own list.
    expect(within(panel).getByTestId('show-one-order').textContent).toBe(
      O.showOneHead(first.customerName, first.position, first.committedShipDate),
    );
    // Now: ready, what it needs and what is left at its turn, as the order's evidence gives them.
    const now = within(panel).getByTestId('show-one-now');
    expect(now.firstElementChild!.textContent).toBe(O.ONE_NOW);
    const ready = now.querySelector('.one-state')!;
    expect(ready).toHaveAttribute('data-state', 'ready');
    expect(ready.textContent).toBe('Ready');
    expect(ready.querySelector('svg')).not.toBeNull();
    const needs = (await getOrderEvidence(first.orderId)).parts.find((p) => p.partId === part.partId)!;
    const before = await within(now).findByTestId('show-one-before', {}, WAIT);
    expect([...before.querySelectorAll('.one-line')].map((l) => l.textContent)).toEqual([
      O.oneNeeds(needs.needed, needs.partName),
      O.oneLeft(needs.availableAtTurn),
    ]);
    // With all the packs received: short, what it misses and what is left at its turn, as the packs answer at the
    // full quantity gives them.
    const withAll = within(panel).getByTestId('show-one-with-all');
    expect(withAll.firstElementChild!.textContent).toBe(`With all ${full} packs received`);
    const short = withAll.querySelector('.one-state')!;
    expect(short).toHaveAttribute('data-state', 'short');
    expect(short.textContent).toBe('Short');
    const lacking = (await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full })).at.lost.orders
      .find((o) => o.orderId === first.orderId)!
      .shortOf.find((p) => p.partId === part.partId)!;
    expect(lacking.shortfall).toBeGreaterThanOrEqual(1);
    expect(lacking.shortfall).toBe(lacking.needed - lacking.availableAtTurn);
    const after = await within(withAll).findByTestId('show-one-after', {}, WAIT);
    expect([...after.querySelectorAll('.one-line')].map((l) => l.textContent)).toEqual([
      `Missing ${lacking.shortfall} ${lacking.shortfall === 1 ? 'pack' : 'packs'} of gingerbread cookies.`,
      lacking.availableAtTurn === 0
        ? 'None are left at its turn.'
        : `${lacking.availableAtTurn} ${lacking.availableAtTurn === 1 ? 'is' : 'are'} left at its turn.`,
    ]);
    // The two cells side by side in one container that a reader of words hears when its reads arrive.
    const sides = within(panel).getByTestId('show-one-sides');
    expect(sides).toHaveAttribute('aria-live', 'polite');
    expect(sides).toContainElement(now);
    expect(sides).toContainElement(withAll);
    expect(now.compareDocumentPosition(withAll) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // Under them: how many orders take the ingredient first, and the nearest, from the packs answer at the full quantity.
    const packs = await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full });
    const taken = packs.at.lost.orders
      .find((o) => o.orderId === first.orderId)!
      .shortOf.find((p) => p.partId === part.partId)!.takenBy;
    const takers = within(panel).getByTestId('show-one-takers');
    expect(takers).toHaveTextContent(new RegExp(`^${taken.total} orders `));
    expect(takers).toHaveTextContent(
      `the nearest ${taken.orders[0].customerName} (queue ${taken.orders[0].position}).`,
    );
    expect(sides.compareDocumentPosition(takers) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // Why, open without a press.
    const why = within(panel).getByTestId('show-one-why');
    expect(why).toBeVisible();
    expect(why.closest('details')).toBeNull();
    expect(panel).toHaveAttribute('aria-busy', 'false');
  });

  it('says it is busy while either read is held, and not once both have answered', async () => {
    const user = userEvent.setup();
    await show();
    let releaseEvidence = () => {};
    let releasePacks = () => {};
    const evidenceHeld = new Promise<void>((done) => (releaseEvidence = done));
    const packsHeld = new Promise<void>((done) => (releasePacks = done));
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const u = new URL(url, 'http://localhost');
      if (u.pathname.endsWith('/evidence')) await evidenceHeld;
      if (u.searchParams.has('quantity')) await packsHeld;
      return inner(input, init);
    });
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const panel = screen.getByTestId('show-one');
    expect(panel).toHaveAttribute('aria-busy', 'true');
    releaseEvidence();
    await within(panel).findByTestId('show-one-before', {}, WAIT);
    // One read in, the other still held.
    expect(panel).toHaveAttribute('aria-busy', 'true');
    releasePacks();
    await within(panel).findByTestId('show-one-after', {}, WAIT);
    await waitFor(() => expect(panel).toHaveAttribute('aria-busy', 'false'), WAIT);
  });

  it('opens the order on the board from "Show on the board", as before', async () => {
    const user = userEvent.setup();
    mockApi();
    const detail = await getShortage(EPISODE);
    const board = await getBoard();
    const client = createQueryClient();
    client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
    renderUi(
      <QueryClientProvider client={client}>
        <Routes>
          <Route
            path="/"
            element={<FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />}
          />
          <Route path="/orders/:orderId" element={<OrderOpened />} />
        </Routes>
      </QueryClientProvider>,
    );
    const first = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees.lostOrders!
      .orders[0];
    await user.click(await screen.findByRole('button', { name: /^Why this order\?/ }, WAIT));
    await user.click(screen.getByTestId('show-one-board'));
    expect(await screen.findByTestId('order-opened', {}, WAIT)).toHaveTextContent(first.orderId);
  });
});

/** Stands for the order's page in the test of "Show on the board": the order it was opened for. */
function OrderOpened() {
  const { orderId } = useParams();
  return <p data-testid="order-opened">{orderId}</p>;
}

describe('what the order misses, where the answer does not say', () => {
  it('says only what it lacks when the packs answer gives no quantity', async () => {
    const user = userEvent.setup();
    mockApi();
    const base = await getShortage(EPISODE);
    const late = base.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    const without = structuredClone(await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full }));
    for (const order of without.at.lost.orders)
      order.shortOf = order.shortOf.map(
        ({ partId, partName, takenBy }) => ({ partId, partName, takenBy }) as never,
      );
    await show(undefined, (client, d) =>
      client.setQueryData(packsKey(EPISODE, d.context.planId, LATE, null, full), without),
    );
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const after = await screen.findByTestId('show-one-after', {}, WAIT);
    expect(after.textContent).toBe('Lacks gingerbread cookies.');
    expect(after).not.toHaveTextContent('Missing');
  });

  it('says what it misses, not what it needs, where some of it is left at its turn', async () => {
    const user = userEvent.setup();
    mockApi();
    const base = await getShortage(EPISODE);
    const late = base.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    const some = structuredClone(await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full }));
    // The first order made short needs 3 and has 2 left at its turn, as a real answer at 120 packs gives it.
    const order = some.at.lost.orders[0];
    order.shortOf = [
      { ...order.shortOf[0], needed: 3, availableAtTurn: 2, shortfall: 1 },
      ...order.shortOf.slice(1),
    ];
    await show(undefined, (client, d) =>
      client.setQueryData(packsKey(EPISODE, d.context.planId, LATE, null, full), some),
    );
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const after = await screen.findByTestId('show-one-after', {}, WAIT);
    expect([...after.querySelectorAll('.one-line')].map((l) => l.textContent)).toEqual([
      'Missing 1 pack of gingerbread cookies.',
      '2 are left at its turn.',
    ]);
  });
});

describe('Show those orders', () => {
  it('lists the nearest of the orders that take the ingredient first, then how many more', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const first = late.whatItFrees.lostOrders!.orders[0];
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    const taken = (await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full })).at.lost.orders
      .find((o) => o.orderId === first.orderId)!
      .shortOf.find((p) => p.partId === first.shortOf[0].partId)!.takenBy;
    expect(taken.total).toBeGreaterThan(10);
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const those = await screen.findByRole('button', { name: `Show those ${taken.total} orders` }, WAIT);
    expect(those).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('show-one-those')).toBeNull();
    // Among the card's actions, before "Show on the board".
    expect(
      those.compareDocumentPosition(screen.getByTestId('show-one-board')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    await user.click(those);
    expect(those).toHaveAttribute('aria-expanded', 'true');
    const list = screen.getByTestId('show-one-those');
    expect(those).toHaveAttribute('aria-controls', list.id);
    const items = within(list)
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    const shown = Math.min(10, taken.orders.length);
    expect(items).toEqual([
      ...taken.orders.slice(0, shown).map((o) => `${o.customerName}, queue ${o.position}`),
      `and ${taken.total - shown} more`,
    ]);
    await user.click(those);
    expect(those).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('show-one-those')).toBeNull();
  });

  it('says "Show that order" for one, and lists it alone', async () => {
    const user = userEvent.setup();
    mockApi();
    const base = await getShortage(EPISODE);
    const late = base.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const full = late.lines.filter((l) => l.partId === 'PART001').reduce((n, l) => n + l.quantity, 0);
    const answer = await getShortagePacks(EPISODE, { shipmentId: LATE, quantity: full });
    const one = structuredClone(answer);
    const first = late.whatItFrees.lostOrders!.orders[0];
    const entry = one.at.lost.orders.find((o) => o.orderId === first.orderId)!.shortOf[0];
    entry.takenBy = { total: 1, more: 0, orders: entry.takenBy.orders.slice(0, 1) };
    await show(undefined, (client, d) =>
      client.setQueryData(packsKey(EPISODE, d.context.planId, LATE, null, full), one),
    );
    await user.click(screen.getByRole('button', { name: /^Why this order\?/ }));
    const that = await screen.findByRole('button', { name: 'Show that order' }, WAIT);
    await user.click(that);
    const items = within(screen.getByTestId('show-one-those'))
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    expect(items).toEqual([
      `${entry.takenBy.orders[0].customerName}, queue ${entry.takenBy.orders[0].position}`,
    ]);
    expect(screen.getByTestId('show-one-takers')).toHaveTextContent(
      `1 order the packs make ready comes earlier in the queue and takes the gingerbread cookies first: ${entry.takenBy.orders[0].customerName} (queue ${entry.takenBy.orders[0].position}).`,
    );
  });
});

describe('the words of the order as before and after', () => {
  it('says each line from its figures, in the singular and with none too', () => {
    expect(O.showOneHead('Hilltop General Store', 250, '2026-12-24')).toBe(
      'Hilltop General Store · queue 250 · due Thu 24 Dec',
    );
    expect(O.ONE_NOW).toBe('Now');
    expect(O.oneWithAll(440, 'Candy Canes (12 ct)')).toBe('With all 440 packs received');
    expect(O.oneWithAll(1, 'Candy Canes (12 ct)')).toBe('With all 1 pack received');
    expect(O.oneNeeds(2, 'Gingerbread Cookies (10 ct)')).toBe('Needs 2 packs of gingerbread cookies.');
    expect(O.oneNeeds(1, 'Gingerbread Cookies (10 ct)')).toBe('Needs 1 pack of gingerbread cookies.');
    expect(O.oneLeft(64)).toBe('64 are left at its turn.');
    expect(O.oneLeft(1)).toBe('1 is left at its turn.');
    expect(O.oneLeft(0)).toBe('None are left at its turn.');
    expect(O.oneLacks('Gingerbread Cookies (10 ct)')).toBe('Lacks gingerbread cookies.');
    expect(O.oneMissing(2, 'Gingerbread Cookies (10 ct)')).toBe('Missing 2 packs of gingerbread cookies.');
    expect(O.oneMissing(1, 'Gingerbread Cookies (10 ct)')).toBe('Missing 1 pack of gingerbread cookies.');
    const takers = (total: number | null) =>
      O.oneTakers({
        receivedPart: 'Candy Canes (12 ct)',
        partName: 'Gingerbread Cookies (10 ct)',
        takenBy:
          total === null ? null : { total, orders: [{ customerName: 'Riverbend Pharmacy', position: 241 }] },
      });
    expect(takers(53)).toBe(
      '53 orders the packs make ready come earlier in the queue and take the gingerbread cookies first, the nearest Riverbend Pharmacy (queue 241).',
    );
    expect(takers(1)).toBe(
      '1 order the packs make ready comes earlier in the queue and takes the gingerbread cookies first: Riverbend Pharmacy (queue 241).',
    );
    expect(takers(0)).toBeNull();
    expect(takers(null)).toBeNull();
    expect(O.showThose(53)).toBe('Show those 53 orders');
    expect(O.showThose(1)).toBe('Show that order');
    expect(O.thoseItem('Riverbend Pharmacy', 241)).toBe('Riverbend Pharmacy, queue 241');
  });
});
