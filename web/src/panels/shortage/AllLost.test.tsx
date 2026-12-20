import { QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getCalendar, getShortage } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { BoardResponse, ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import * as L from './allLostWords';
import { FixBlock } from './FixBlock';
import { listDate } from './OrderListView';
import { controlShipment } from './packsWords';
import * as O from './showOneWords';

const EPISODE = 'se-1-PART001-1';
/** The late shipment, 440 packs of candy canes from Cocoa Ridge Chocolatiers. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const WAIT = { timeout: 5_000 };

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

/** The clipboard the browser offers: one that takes the text, or one that refuses it. */
function clipboard(refuse = false) {
  const writeText = vi.fn(async (_text: string) => {
    if (refuse) throw new DOMException('Write permission denied.', 'NotAllowedError');
  });
  Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true });
  // Where the clipboard refuses, the page's other way (a selection copied by the document) is refused as well.
  document.execCommand = vi.fn(() => !refuse) as typeof document.execCommand;
  return writeText;
}

async function show(change?: (detail: ShortageDetail) => void) {
  mockApi();
  const detail = await getShortage(EPISODE);
  const board = (await getBoard()) as BoardResponse;
  change?.(detail);
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  await screen.findByTestId('shortage-result', {}, WAIT);
  const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
  return { ...view, detail, late, client };
}

describe('All 9: every ready order the late shipment makes short', () => {
  it('stands beside "Why this order?", closed, and opens the orders under the table in ship-date order', async () => {
    const user = userEvent.setup();
    const { detail, late, container } = await show();
    const lost = late.whatItFrees.lostOrders!;
    expect(lost.total).toBe(9);
    const cell = screen.getByTestId('result-lost');
    const open = within(cell).getByRole('button', { name: L.allLostName(9) });
    expect(open).toHaveTextContent(/^All 9$/);
    // Beside "Why this order?", after it in the cell; the row that makes none short has neither.
    const showOne = within(cell).getByRole('button', {
      name: O.whyThisOrderName(9, lost.orders[0].customerName),
    });
    expect(showOne.compareDocumentPosition(open) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(within(screen.getByTestId('lead-lost')).queryByRole('button')).toBeNull();
    // Closed until pressed.
    expect(open).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('all-lost')).toBeNull();

    await user.click(open);
    expect(open).toHaveAttribute('aria-expanded', 'true');
    expect(open).toHaveFocus();
    const shipment = controlShipment(detail, late);
    const region = screen.getByRole('region', { name: L.allLostCaption(shipment) });
    expect(open).toHaveAttribute('aria-controls', region.id);
    // Under the table, in the block that holds it, never inside the table: the table keeps its rows.
    expect(screen.getByTestId('shortage-result')).toContainElement(region);
    expect(screen.getByTestId('compare-table')).not.toContainElement(region);
    expect(within(screen.getByTestId('compare-table')).getAllByRole('row')).toHaveLength(4);
    // The sentence above the list, from the orders' own dates and due groups.
    expect(screen.getByTestId('all-lost-span').textContent).toBe(
      L.allLostSpan(lost.orders, detail.context.planningDate),
    );
    expect(screen.getByTestId('all-lost-span').textContent).toMatch(
      /^The 9 ship from .+ to .+\. None is due now\.$/,
    );
    // A table with a caption and a head per column; a row per order, its store as the row's head.
    const table = within(region).getByRole('table', { name: L.allLostCaption(shipment) });
    expect(
      within(table)
        .getAllByRole('columnheader')
        .map((h) => h.textContent),
    ).toEqual(['Store', 'Queue', 'Ships', 'Baskets', 'Short of', 'Order id']);
    const rows = within(table).getAllByRole('row').slice(1);
    expect(rows).toHaveLength(9);
    const sorted = [...lost.orders].sort(
      (a, b) => a.committedShipDate.localeCompare(b.committedShipDate) || a.position - b.position,
    );
    rows.forEach((row, i) => {
      const o = sorted[i];
      expect(within(row).getByRole('rowheader').textContent).toBe(o.customerName);
      expect(
        within(row)
          .getAllByRole('cell')
          .map((c) => c.textContent),
      ).toEqual([
        String(o.position),
        listDate(o.committedShipDate, detail.context.planningDate),
        String(o.remainingBaskets),
        'Gingerbread cookies',
        o.orderId.slice(0, 8),
      ]);
    });
    // The dates never go backwards down the list.
    const dates = sorted.map((o) => o.committedShipDate);
    expect(dates).toEqual([...dates].sort());
    expect(await axeViolations(container)).toEqual([]);

    // Pressed again, it closes, the focus staying on it.
    await user.click(open);
    expect(open).toHaveAttribute('aria-expanded', 'false');
    expect(open).toHaveFocus();
    expect(screen.queryByTestId('all-lost')).toBeNull();
  });

  it('opens and closes by the keys, and stands beside an open "Why this order?"', async () => {
    const user = userEvent.setup();
    const { late } = await show();
    const showOne = screen.getByRole('button', {
      name: O.whyThisOrderName(9, late.whatItFrees.lostOrders!.orders[0].customerName),
    });
    const open = screen.getByRole('button', { name: L.allLostName(9) });
    await user.click(showOne);
    expect(await screen.findByTestId('show-one')).toBeInTheDocument();
    open.focus();
    await user.keyboard('{Enter}');
    expect(open).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByTestId('all-lost')).toBeInTheDocument();
    // Both stand open together.
    expect(screen.getByTestId('show-one')).toBeInTheDocument();
    await user.keyboard(' ');
    expect(open).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('all-lost')).toBeNull();
    expect(screen.getByTestId('show-one')).toBeInTheDocument();
  });

  it('names the box that scrolls sideways on a narrow phone apart from the list', async () => {
    // jsdom lays nothing out and has no ResizeObserver: the observer is a stand-in, and the box around the table is
    // made wider inside than out, as it is on a phone 360 wide.
    vi.stubGlobal(
      'ResizeObserver',
      class {
        observe() {}
        disconnect() {}
      },
    );
    function sized(width: number) {
      return function (this: HTMLElement) {
        return this.classList.contains('all-lost-wrap') ? width : 0;
      };
    }
    const scroll = vi.spyOn(HTMLElement.prototype, 'scrollWidth', 'get').mockImplementation(sized(584));
    const client = vi.spyOn(HTMLElement.prototype, 'clientWidth', 'get').mockImplementation(sized(312));
    try {
      const user = userEvent.setup();
      const { detail, late, container } = await show();
      await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
      const box = await screen.findByRole('region', { name: L.ALL_LOST_BOX });
      expect(box).toHaveClass('all-lost-wrap');
      expect(box).toHaveAttribute('tabindex', '0');
      // The list keeps the caption as its name, and no other region in the result carries it.
      const caption = L.allLostCaption(controlShipment(detail, late));
      expect(screen.getAllByRole('region', { name: caption })).toHaveLength(1);
      expect(screen.getByRole('region', { name: caption })).toContainElement(box);
      expect(await axeViolations(container)).toEqual([]);
    } finally {
      scroll.mockRestore();
      client.mockRestore();
    }
  });

  it('copies the list as text through the copy helper and says so', async () => {
    const user = userEvent.setup();
    const writeText = clipboard();
    const { detail, late } = await show();
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    expect(screen.getByTestId('all-lost-status').textContent).toBe('');
    await user.click(screen.getByRole('button', { name: L.COPY_LIST }));
    const text = L.allLostText({
      shipment: controlShipment(detail, late),
      orders: late.whatItFrees.lostOrders!.orders,
      planningDate: detail.context.planningDate,
    });
    expect(writeText).toHaveBeenCalledWith(text);
    // Nine order lines, each with its whole id.
    const lines = text.trimEnd().split('\n');
    expect(lines).toHaveLength(12);
    for (const o of late.whatItFrees.lostOrders!.orders)
      expect(lines.filter((l) => l.endsWith(`\t${o.orderId}`))).toHaveLength(1);
    expect(screen.getByTestId('all-lost-status').textContent).toBe(L.LIST_COPIED);
    expect(screen.queryByTestId('all-lost-text')).toBeNull();
  });

  it('shows the list selected where the browser refuses to copy', async () => {
    const user = userEvent.setup();
    clipboard(true);
    const { detail, late } = await show();
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    await user.click(screen.getByRole('button', { name: L.COPY_LIST }));
    expect(await screen.findByText(L.LIST_COPY_REFUSED)).toBeInTheDocument();
    const area = screen.getByRole('textbox', { name: L.LIST_TEXT_LABEL });
    expect(area).toHaveValue(
      L.allLostText({
        shipment: controlShipment(detail, late),
        orders: late.whatItFrees.lostOrders!.orders,
        planningDate: detail.context.planningDate,
      }),
    );
    expect(area).toHaveFocus();
  });

  it('is not offered where the answer lists only some of the orders, or none', async () => {
    const { late } = await show((d) => {
      const ship = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      const list = ship.whatItFrees.lostOrders!;
      ship.whatItFrees = {
        ...ship.whatItFrees,
        lostOrders: { ...list, more: 1, orders: list.orders.slice(1) },
      };
    });
    expect(
      screen.getByRole('button', {
        name: O.whyThisOrderName(9, late.whatItFrees.lostOrders!.orders[0].customerName),
      }),
    ).toBeInTheDocument();
    expect(screen.queryByTestId('all-lost-open')).toBeNull();
  });

  it('says when one of them is due now', async () => {
    const user = userEvent.setup();
    const { detail } = await show((d) => {
      const ship = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      const list = ship.whatItFrees.lostOrders!;
      ship.whatItFrees = {
        ...ship.whatItFrees,
        lostOrders: {
          ...list,
          orders: list.orders.map((o, i) =>
            i === 0 ? { ...o, dueGroup: 'today', committedShipDate: d.context.planningDate } : o,
          ),
        },
      };
    });
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    expect(screen.getByTestId('all-lost-span').textContent).toMatch(
      new RegExp(
        `^The 9 ship from ${listDate(detail.context.planningDate, detail.context.planningDate)} to .+\\. 1 is due now\\.$`,
      ),
    );
  });

  it('says above the list when the first of them ships and what of the ingredient they lack is expected before then', async () => {
    const user = userEvent.setup();
    const { detail, late } = await show();
    const orders = late.whatItFrees.lostOrders!.orders;
    const first = L.byShipDate(orders)[0];
    const part = L.lackedPart(orders)!;
    expect(part.partName).toMatch(/^Gingerbread/);
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    const region = screen.getByTestId('all-lost');
    const firstLine = within(region).getByTestId('all-lost-first');
    expect(firstLine.textContent).toBe(
      `The first of these 9 ships on ${listDate(first.committedShipDate, detail.context.planningDate)}.`,
    );
    // The deliveries, from the calendar's own answer for that ingredient, by the day each is expected.
    const calendar = await getCalendar(detail.context.planId, part.partId);
    const expected = L.expectedBefore(calendar.shipments, part.partId, first.committedShipDate)!;
    const line = await within(region).findByTestId('all-lost-before', {}, WAIT);
    expect(line.textContent).toBe(L.beforeThenLine(expected, part.partName));
    expect(line.textContent).toMatch(/expected, not stock|No delivery/);
    // Both lines stand above the span of the ship dates and the table.
    const span = within(region).getByTestId('all-lost-span');
    expect(firstLine.compareDocumentPosition(line) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(line.compareDocumentPosition(span) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // The copied list is the list alone.
    expect(
      L.allLostText({
        shipment: controlShipment(detail, late),
        orders,
        planningDate: detail.context.planningDate,
      }),
    ).not.toContain('Before then');
  });

  it('keeps the first line alone where the calendar cannot be read for the plan shown', async () => {
    const user = userEvent.setup();
    const { client, late } = await show((d) => {
      d.context = { ...d.context, planId: 'pl-999-999' };
    });
    const part = L.lackedPart(late.whatItFrees.lostOrders!.orders)!;
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    const region = screen.getByTestId('all-lost');
    expect(within(region).getByTestId('all-lost-first').textContent).toMatch(
      /^The first of these 9 ships on .+\.$/,
    );
    // The calendar answers that the plan changed: once it has answered, no second line is guessed.
    await waitFor(
      () => expect(client.getQueryState(['calendar', 'pl-999-999', part.partId])?.status).toBe('error'),
      WAIT,
    );
    expect(within(region).queryByTestId('all-lost-before')).toBeNull();
  });

  it('keeps the first line alone where the orders lack more than one ingredient', async () => {
    const user = userEvent.setup();
    const { client } = await show((d) => {
      const ship = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      const list = ship.whatItFrees.lostOrders!;
      ship.whatItFrees = {
        ...ship.whatItFrees,
        lostOrders: {
          ...list,
          orders: list.orders.map((o, i) =>
            i === 0
              ? { ...o, shortOf: [...o.shortOf, { partId: 'PART001', partName: 'Candy Canes (12 ct)' }] }
              : o,
          ),
        },
      };
    });
    await user.click(screen.getByRole('button', { name: L.allLostName(9) }));
    expect(screen.getByTestId('all-lost-first')).toBeInTheDocument();
    // With no one ingredient to ask about, the calendar is never asked, so no second line can follow.
    const asked = client.getQueryCache().findAll({ queryKey: ['calendar'] });
    expect(asked.every((q) => q.state.fetchStatus === 'idle' && q.state.dataUpdatedAt === 0)).toBe(true);
    expect(asked.every((q) => q.state.errorUpdatedAt === 0)).toBe(true);
    expect(screen.queryByTestId('all-lost-before')).toBeNull();
  });
});
