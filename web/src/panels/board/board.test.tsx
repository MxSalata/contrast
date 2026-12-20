import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useEffect, useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { actionTime, cellDate, clockTime, zoneName } from '@/api/format';
import { createQueryClient, keys, useOrderEvidence } from '@/api/hooks';
import type { BoardRow, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import * as E from '@/panels/evidence/words';
import { createMockApi, type MockOptions } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import { reference, type RefStateCounts } from '@/devmock/reference';
import { gate, mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { renderHeaderPage } from '@/panels/header/test-page';
import { axeViolations } from '@/test/a11y';
import { BoardPanel, type BoardView } from './BoardPanel';
import { dueCell, dueText } from './dueWords';
import { foldRows } from './fold';
import { openBaskets, whyNotName } from './words';
import { useReadPlanAgain } from './plan';
import { pathOfView, viewInPath } from './selection';
import { askRowOnBoard, endRowAsked, rowAskedWithin } from '@/routes';

// A row's "Why not?": its name is the visible words, then the store and its place in the queue.
const WHY_NOT_NAMED = /^Why not\? /;

const STORE_KEY = 'contrast.board.selectedOrder';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  window.location.hash = '';
  localStorage.clear();
  // An order asked for from another view and never drawn would still be asked for in the next test.
  endRowAsked();
});

/** The whole page on the mock, with its query client, so a test can make the page read the board again. */
function renderPage(hash = '#/', options: MockOptions = {}) {
  const mock = mockApi(options);
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  window.location.hash = hash;
  const client = createQueryClient();
  const view = render(<App client={client} />);
  return { ...view, ...mock, client };
}

const region = () => screen.getByRole('region', { name: 'Orders' });
const table = async () =>
  within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', { name: 'Orders' });
/** The board's rows of orders now drawn, found without role queries, which are slow over hundreds of rows. */
const orderRows = () => [...region().querySelectorAll<HTMLElement>('tr[data-testid^="order-row-"]')];
const buttonNamed = (name: string) =>
  [...region().querySelectorAll<HTMLButtonElement>('button')].find((b) => b.textContent?.trim() === name) ??
  null;
/** Reads every page of the tab shown, as "Show the other N" does. */
async function showAll(user: ReturnType<typeof userEvent.setup>) {
  for (;;) {
    const more =
      [...region().querySelectorAll<HTMLButtonElement>('button')].find((b) =>
        /^Show the other [\d,]+$/.test(b.textContent?.trim() ?? ''),
      ) ?? null;
    if (!more) return;
    const before = region().querySelectorAll('tr').length;
    await user.click(more);
    await waitFor(() => expect(region().querySelectorAll('tr').length).toBeGreaterThan(before), {
      timeout: 20_000,
    });
  }
}
// jsdom does not scroll, so it has no scrollIntoView for a test to watch.
if (!Element.prototype.scrollIntoView) Element.prototype.scrollIntoView = () => {};

/** A due group's counts as the reference gives them, with the group's own total. */
function group(...parts: RefStateCounts[]) {
  const sum = (k: keyof RefStateCounts) => ({
    orders: parts.reduce((n, p) => n + p[k].orders, 0),
    baskets: parts.reduce((n, p) => n + p[k].baskets, 0),
  });
  const states = {
    ready: sum('ready'),
    short: sum('short'),
    no_lasting_stock: sum('no_lasting_stock'),
    released: sum('released'),
  };
  const all = Object.values(states);
  return {
    ...states,
    orders: all.reduce((n, c) => n + c.orders, 0),
    baskets: all.reduce((n, c) => n + c.baskets, 0),
  };
}

const tabOf = (r: BoardRow) => (r.dueGroup === 'overdue' || r.dueGroup === 'today' ? 'due_now' : r.dueGroup);

describe('the board on the Friday snapshot', () => {
  it("shows F1's summary, cards, tabs, release count and plan line, each from the reference by key", async () => {
    const planAt = Date.UTC(2026, 11, 11, 14, 0);
    const { api } = renderPage('#/', { now: () => planAt });
    const f = api.reference.fridayStates;
    const summary = await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    expect(summary).toHaveTextContent(
      W.summaryLine({
        openOrders: api.reference.orders.length,
        ready: f.all.ready.orders,
        short: f.all.short.orders,
        noLastingStock: f.all.no_lasting_stock.orders,
        released: f.all.released.orders,
      }),
    );
    const cards = [
      ['due_now', group(f.overdue, f.today)],
      ['next_7_days', group(f.next7Days)],
      ['later', group(f.later)],
    ] as const;
    for (const [id, c] of cards) {
      const card = screen.getByTestId(`due-card-${id}`);
      expect(within(card).getByTestId(`due-card-${id}-headline`)).toHaveTextContent(
        W.cardReady(c.ready.orders, c.orders),
      );
      expect(card).toHaveTextContent(openBaskets(c.baskets));
      for (const s of ['short', 'no_lasting_stock'] as const)
        if (c[s].orders) expect(card).toHaveTextContent(W.cardStates[s](c[s].orders));
        else expect(card).not.toHaveTextContent(W.cardStates[s](0));
    }
    // The due box's basket figure counts every open order of the group, and says so, so it never reads as the baskets
    // of the short orders before it: "3 short · 120 open baskets", where the 3 hold 4.
    const due = group(f.overdue, f.today);
    expect(due.baskets).not.toBe(due.short.baskets);
    expect(screen.getByTestId('due-card-due_now').querySelector('.board-card-states')!.textContent).toBe(
      `${W.cardStates.short(due.short.orders)} · ${due.baskets} open baskets`,
    );
    expect(screen.getByTestId('due-card-due_now')).toHaveTextContent('Due today or overdue · to 11 Dec');
    expect(screen.getByTestId('due-card-next_7_days')).toHaveTextContent('Next 7 days · 12 to 18 Dec');
    expect(screen.getByTestId('due-card-later')).toHaveTextContent('Later · 19 Dec onwards');
    const tabs = within(region()).getAllByRole('tab');
    expect(tabs.map((t) => t.textContent)).toEqual([
      `Due now ${cards[0][1].orders}`,
      `Next 7 days ${cards[1][1].orders}`,
      `Later ${cards[2][1].orders}`,
      'Released 0',
    ]);
    const dueNowReady = cards[0][1].ready.orders;
    expect(
      within(screen.getByRole('region', { name: 'Release' })).getByRole('button', {
        name: W.reviewToday(dueNowReady),
      }),
    ).toBeEnabled();
    const at = new Date(planAt).toISOString();
    expect(screen.getByTestId('board-plan')).toHaveTextContent(
      `Calculated ${clockTime(at, 'America/New_York')} warehouse time (${zoneName(at, 'America/New_York')})`,
    );
    // Whose clock it is, in words, with the zone's short name once, made from the zone the answer gives; the plan's id
    // and the full moment in the page's tooltip, never in the browser's own title.
    expect(screen.getByTestId('board-plan').textContent).toBe('Calculated 09:00 warehouse time (EST)');
    expect(screen.getByTestId('board-plan')).toHaveAttribute('data-plan', 'pl-1-1');
    expect(screen.getByTestId('board-plan')).toHaveAccessibleDescription(
      'Plan pl-1-1, calculated Fri 11 Dec 2026, 09:00 warehouse time (EST)',
    );
    expect(screen.getByTestId('board-plan')).not.toHaveAttribute('title');
    // Where the heading's line has no room (a phone), the words whose clock it is are left out of sight, round the
    // zone's name, so the line still reads "Calculated 09:00 EST".
    const whose = [...screen.getByTestId('board-plan').querySelectorAll('.board-plan-whose')];
    expect(whose.map((w) => w.textContent)).toEqual(['warehouse time (', ')']);
    expect(
      readFileSync(join(process.cwd(), 'src/panels/board/board.css'), 'utf8').replace(/\s+/g, ' '),
    ).toContain('@media (max-width: 36em) { .board-plan-whose { display: none; } }');
    // The first line is about today, in the heading's weight; the all-dates sentence, labelled, follows under it, and
    // the plan stands at the end of the heading's line.
    const today = cards[0][1];
    expect(screen.getByTestId('board-due-now')).toHaveTextContent(
      `Due now: ${today.ready.orders} of ${today.orders} orders ready to pack, ${today.short.orders} short.`,
    );
    const allDates = screen.getByTestId('board-all-dates');
    expect(allDates).toContainElement(summary);
    expect(allDates).toHaveTextContent(/^All dates: /);
    expect(allDates).not.toContainElement(screen.getByTestId('board-plan'));
    expect(screen.getByTestId('board-plan').closest('.board-head')).toContainElement(
      screen.getByTestId('board-heading'),
    );
  });

  it("prints each row's own expiry boundary as the date its stock must last to", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await table();
    await user.click(within(region()).getByRole('tab', { name: /^Later\b/ }));
    await within(region()).findAllByTestId(/^order-row-/);
    // A row of the first page is enough: reading every page of the tab would only make the test slow.
    const lasting = (r: BoardRow) => r.state === 'no_lasting_stock' && r.dueGroup === 'later';
    const drawn = new Set(orderRows().map((tr) => Number(tr.dataset.testid!.slice('order-row-'.length))));
    let row = api.rows().find((r) => lasting(r) && drawn.has(r.position));
    if (!row) {
      await showAll(user);
      row = api.rows().find(lasting)!;
    }
    const order = api.reference.orders.find((o) => o.id === row.orderId)!;
    const info = (await (
      await api.handle(new Request('http://localhost/contrast/api/v1/workspace'))
    ).json()) as {
      rules: { shelfLifeLastDay: 'counts' | 'too_soon' };
    };
    const words = W.nextActionWords('wait_for_lasting_stock', {
      lastingTo: cellDate(order.expiryBoundary),
      lastDay: info.rules.shelfLifeLastDay,
    });
    expect(await within(region()).findByTestId(`order-row-${row.position}`)).toHaveTextContent(words);
  }, 60_000);

  it('says the stock must last past the boundary when the workspace says its last day does not count', async () => {
    const user = userEvent.setup();
    const own = createMockApi();
    const { api } = renderHeaderPage('#/', {
      before: async (path, request) => {
        if (path !== '/workspace' || request.method !== 'GET') return undefined;
        const body = (await (await own.handle(request)).json()) as WorkspaceInfo;
        body.rules = { ...body.rules, shelfLifeLastDay: 'too_soon' };
        return new Response(JSON.stringify(body), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      },
    });
    await table();
    await user.click(within(region()).getByRole('tab', { name: /^Later\b/ }));
    await within(region()).findAllByTestId(/^order-row-/);
    const lasting = (r: BoardRow) => r.state === 'no_lasting_stock' && r.dueGroup === 'later';
    const drawn = new Set(orderRows().map((tr) => Number(tr.dataset.testid!.slice('order-row-'.length))));
    let row = api.rows().find((r) => lasting(r) && drawn.has(r.position));
    if (!row) {
      await showAll(user);
      row = api.rows().find(lasting)!;
    }
    const lastingTo = cellDate(row.expiryBoundary);
    const cell = await within(region()).findByTestId(`order-row-${row.position}`);
    await waitFor(() => expect(cell).toHaveTextContent(`Needs stock lasting past ${lastingTo}`));
    expect(cell).not.toHaveTextContent(`Needs stock lasting to ${lastingTo}`);
  }, 60_000);

  it('puts the requested ship date in the queue line under that priority rule', async () => {
    const own = createMockApi();
    renderHeaderPage('#/', {
      before: async (path, request) => {
        if (path !== '/workspace' || request.method !== 'GET') return undefined;
        const body = (await (await own.handle(request)).json()) as WorkspaceInfo;
        body.rules = { ...body.rules, priorityRule: 'requested_placed_id' };
        return new Response(JSON.stringify(body), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      },
    });
    await table();
    await waitFor(() =>
      expect(within(region()).getByTestId('board-definitions')).toHaveTextContent(
        'Queue: requested ship date first, then date placed.',
      ),
    );
  }, 60_000);

  // One test per tab: each reads every row of its tab, hundreds of them, and is given the time that takes.
  it.each(['Due now', 'Later'] as const)(
    'puts "Why not?" in the State cell of every short and no-stock-lasting row of %s, and of no ready row',
    async (tab) => {
      const user = userEvent.setup();
      const { api } = renderPage();
      await table();
      await user.click(within(region()).getByRole('tab', { name: new RegExp(`^${tab}\\b`) }));
      await table();
      // One "Show them" opens every fold of the tab.
      const fold = buttonNamed(W.SHOW_THEM);
      if (fold) await user.click(fold);
      await showAll(user);
      // Plain queries over every row: role queries over hundreds of rows are slow on a busy machine.
      const shown = orderRows();
      expect(shown.length).toBe(
        api.rows().filter((r) => r.state !== 'released' && W.TAB_WORDS[tabOf(r)] === tab).length,
      );
      const named = new Set<string>();
      for (const tr of shown) {
        const position = Number(tr.dataset.testid!.slice('order-row-'.length));
        const row = api.rows().find((r) => r.position === position)!;
        const button = tr.querySelector('button[data-testid^="why-not-"]');
        if (row.state === 'short' || row.state === 'no_lasting_stock') {
          expect(button).toHaveTextContent(W.WHY_NOT);
          expect(button).toHaveAttribute('data-testid', `why-not-${row.position}`);
          // The button sits in the State cell, which still reads as the state alone: its label says so on every
          // row, and the name read out is checked once for each state.
          const cell = button!.closest('td')!;
          expect(cell).toHaveAttribute('aria-label', W.STATE_WORDS[row.state]);
          if (!named.has(row.state)) {
            named.add(row.state);
            expect(cell).toHaveAccessibleName(W.STATE_WORDS[row.state]);
          }
        } else expect(button).toBeNull();
      }
    },
    90_000,
  );

  it('dates every row from the planning date, "n days overdue" exactly where the committed ship date is before it, and leaves the State cell to the state', async () => {
    const { api } = renderPage();
    await table();
    await within(region()).findByTestId('order-row-93');
    // The ready orders from queue 1, the overdue ones among them, are folded on the first screen: they are shown first.
    fireEvent.click(within(region()).getByRole('button', { name: W.SHOW_THEM }));
    await within(region()).findByTestId('order-row-1');
    const shown = orderRows();
    expect(shown.length).toBeGreaterThan(5);
    const planningDate = api.reference.planningDate;
    let overdue = 0;
    for (const tr of shown) {
      const position = Number(tr.dataset.testid!.slice('order-row-'.length));
      const row = api.rows().find((r) => r.position === position)!;
      const date = within(tr).getByTestId(`due-${position}`);
      const before = row.committedShipDate.slice(0, 10) < planningDate;
      expect(row.dueGroup === 'overdue').toBe(before);
      expect(visibleText(date)).toBe(dueText(dueCell(row.committedShipDate, planningDate, false)));
      expect(date.closest('td')!.getAttribute('data-when') === 'overdue').toBe(before);
      expect(date.getAttribute('data-when') === 'overdue').toBe(before);
      if (before) {
        overdue++;
        expect(visibleText(date)).toMatch(/^\d+ days? overdue · \d+ [A-Z][a-z]{2}$/);
      } else expect(date).not.toHaveTextContent(/overdue/);
      // The State cell holds the state alone: no word or mark of its own for an overdue order.
      const state = tr.querySelector('td.board-col-state')!;
      expect(state).not.toHaveTextContent(/Overdue/i);
      expect(state.querySelector('[data-testid^="overdue-"]')).toBeNull();
    }
    expect(overdue).toBeGreaterThan(0);
    // Queue 1 was promised for Sat 5 Dec, six days before Fri 11 Dec.
    const first = within(region()).getByTestId('due-1');
    expect(visibleText(first)).toBe('6 days overdue · 5 Dec');
    // The dot is drawn only; a comma is said in its place (jsdom puts a space before the hidden comma's box).
    expect(first.closest('td')).toHaveAccessibleName(/^6 days overdue ?, 5 Dec$/);
    expect(first.querySelector('time')).toHaveAttribute('datetime', '2026-12-05');
    // The full date is a detail shown on hover or a tap: it is not read with every row, and the date is no tab stop.
    expect(first).not.toHaveAttribute('aria-describedby');
    expect(first).not.toHaveAccessibleDescription();
    expect(first).not.toHaveAttribute('tabindex');
    expect(first).not.toHaveAttribute('title');
    // The first screen's start row is due on the snapshot's day.
    expect(visibleText(within(region()).getByTestId('due-93'))).toBe('Today · 11 Dec');
  });

  it('selects the row and sets its address when "Why not?" is pressed', async () => {
    const user = userEvent.setup();
    localStorage.setItem(STORE_KEY, 'an-earlier-visit');
    const { api } = renderPage();
    const t = await table();
    const short = api.rows().find((r) => r.state === 'short')!;
    await user.click(within(t).getByTestId(`why-not-${short.position}`));
    await waitFor(() => expect(window.location.hash).toBe(`#/orders/${short.orderId}`));
    expect(within(t).getByTestId(`order-row-${short.position}`)).toHaveAttribute('aria-selected', 'true');
    expect(localStorage.getItem(STORE_KEY)).toBe(short.orderId);
  });
});

describe('"Start here" and the first visit', () => {
  it('selects the start order on a first visit without scrolling the page, and folds the ready orders from queue 1 above it', async () => {
    const scrolled: string[] = [];
    vi.spyOn(Element.prototype, 'scrollIntoView').mockImplementation(function (this: Element) {
      scrolled.push((this as HTMLElement).dataset.orderId ?? '');
    });
    const { api } = renderPage();
    const start = api.reference.demonstrationOrderId;
    // Marked on the board, not named in the address: the board keeps its own.
    await waitFor(() => expect(localStorage.getItem(STORE_KEY)).toBe(start));
    expect(window.location.hash).toBe('#/');
    const t = await table();
    const row = api.rows().find((r) => r.orderId === start)!;
    const tr = within(t).getByTestId(`order-row-${row.position}`);
    await waitFor(() => expect(tr).toHaveAttribute('aria-selected', 'true'));
    expect(within(tr).getByTestId('start-here')).toHaveTextContent(W.START_HERE);
    expect(within(tr).getByTestId('start-here')).toHaveAccessibleDescription('The order the tour follows');
    expect(within(tr).getByTestId('start-here')).not.toHaveAttribute('title');
    // A store's name is the link to its evidence and nothing more: no order id pops up as the pointer passes over it.
    const store = within(tr).getByRole('link', { name: row.customerName });
    expect(store).not.toHaveAttribute('aria-describedby');
    fireEvent.mouseEnter(store);
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(screen.queryByRole('tooltip')).toBeNull();
    fireEvent.mouseLeave(store);
    expect(
      within(tr).getByRole('button', { name: whyNotName(row.customerName, row.position, true) }),
    ).toHaveAttribute('data-kit-tour', 'why-not');
    // The page opens at its top whatever the shortage's state: nothing scrolls on load.
    await act(async () => {});
    expect(scrolled).toEqual([]);
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(within(t).getByTestId(`fold-1-${api.reference.caneRunOut.runOutPosition}`)).toBeInTheDocument();
    for (const p of [1, 2, 3]) expect(within(t).queryByTestId(`order-row-${p}`)).toBeNull();
    expect(localStorage.getItem(STORE_KEY)).toBe(start);
  });

  it('does not select or scroll on a later visit, and still marks the start order', async () => {
    const scroll = vi.spyOn(Element.prototype, 'scrollIntoView').mockImplementation(() => {});
    localStorage.setItem(STORE_KEY, 'an-earlier-visit');
    const { api } = renderPage();
    const t = await table();
    await screen.findByTestId('start-here');
    expect(window.location.hash).toBe('#/');
    expect(
      within(t)
        .queryAllByRole('row')
        .some((r) => r.getAttribute('aria-selected') === 'true'),
    ).toBe(false);
    expect(scroll).not.toHaveBeenCalled();
    const start = api.rows().find((r) => r.orderId === api.reference.demonstrationOrderId)!;
    expect(within(t).getByTestId(`order-row-${start.position}`)).toContainElement(
      screen.getByTestId('start-here'),
    );
  });

  it('keeps the room of "Start here" unseen until the shortages and releases have answered, then shows it', async () => {
    const { api } = renderPage();
    const t = await table();
    const start = api.rows().find((r) => r.orderId === api.reference.demonstrationOrderId)!;
    const mark = await within(t).findByTestId('start-here');
    await waitFor(() => expect(mark).toHaveAttribute('data-shown', 'true'), { timeout: 20_000 });
    expect(mark).not.toHaveAttribute('aria-hidden');
    expect(mark).toBeVisible();
    expect(within(t).getByTestId(`order-row-${start.position}`)).toContainElement(mark);
  });

  it('takes "Start here" away once a decision is made, and a reload does not bring it back', async () => {
    renderPage('#/', { startState: 'decided' });
    const t = await table();
    await waitFor(() => expect(screen.getByTestId(/^shortage-line-/)).toHaveTextContent('Decided'), {
      timeout: 20_000,
    });
    // The decision in force is the act: it opens the line in weight 700, the orders blocked after it.
    const line = screen.getByTestId(/^shortage-line-/);
    expect(line).toHaveTextContent(
      /^Decided \d\d:\d\d( \S+)?: ask the dock\. Candy canes short: 3 orders due now blocked\.$/,
    );
    expect(line).toHaveAttribute('data-act', 'first');
    expect(line.firstElementChild).toHaveTextContent(/^Decided .*: ask the dock\.$/);
    expect(line.firstElementChild).toHaveStyle({ fontWeight: '700' });
    expect(within(t).queryByTestId('start-here')).toBeNull();
    // The start order is still where a first visit begins: only the mark goes.
    await waitFor(() => expect(localStorage.getItem(STORE_KEY)).toBe(reference().demonstrationOrderId));
    expect(window.location.hash).toBe('#/');
  });

  it('opens on the tab that holds an order "Show on the board" asked for, with its row in view', async () => {
    const { api } = mockApi();
    const later = api.rows().find((r) => r.position === 255)!;
    expect(later.dueGroup).toBe('later');
    const seen = vi.fn();
    const into = vi.spyOn(HTMLElement.prototype, 'scrollIntoView').mockImplementation(function seenRow(
      this: HTMLElement,
    ) {
      seen(this.getAttribute('data-order-id'));
    });
    const wide = vi.spyOn(window, 'matchMedia').mockImplementation(
      (query: string) =>
        ({
          matches: query === '(min-width: 68em)',
          media: query,
          addEventListener() {},
          removeEventListener() {},
        }) as unknown as MediaQueryList,
    );
    try {
      askRowOnBoard(later.orderId, 'later');
      renderPage(`#/orders/${later.orderId}`);
      const t = await table();
      expect(screen.getByRole('tab', { selected: true })).toHaveTextContent('Later');
      expect(await within(t).findByTestId('order-row-255')).toHaveAttribute('aria-selected', 'true');
      await waitFor(() => expect(seen).toHaveBeenCalledWith(later.orderId));
      // Asked once: the next time the board is drawn it opens on its first tab again.
      expect(rowAskedWithin(60_000)).toBeNull();
    } finally {
      into.mockRestore();
      wide.mockRestore();
    }
  });

  it('keeps "Start here" away after a receipt asks for the decision again', async () => {
    const { api, client } = renderPage('#/', { startState: 'decided' });
    const t = await table();
    await waitFor(() => expect(screen.getByTestId(/^shortage-line-/)).toHaveTextContent('Decided'), {
      timeout: 20_000,
    });
    const post = (path: string, body: object, key?: string) =>
      api.handle(
        new Request(`http://localhost/contrast/api/v1${path}`, {
          method: 'POST',
          headers: {
            'X-Contrast-Request': '1',
            'Content-Type': 'application/json',
            ...(key ? { 'Idempotency-Key': key } : {}),
          },
          body: JSON.stringify(body),
        }),
      );
    const ref = receiptReference();
    const body = {
      shipmentId: ref.shipments.a91f55ee.id,
      lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
    };
    const preview = (await (await post('/receipts/preview', body)).json()) as { basis: { planId: string } };
    const recorded = await post(
      '/receipts',
      { ...body, basedOnPlanId: preview.basis.planId },
      '6b0c9e1a-1f2d-4c3b-9a8e-000000000001',
    );
    expect(recorded.status).toBe(201);
    await act(() => client.invalidateQueries());
    await waitFor(() => expect(screen.getByTestId(/^shortage-line-/)).toHaveTextContent('none due now'), {
      timeout: 20_000,
    });
    expect(within(t).queryByTestId('start-here')).toBeNull();
  });

  it('takes "Start here" away once a release is made, and a reload does not bring it back', async () => {
    const first = renderPage();
    const t = await table();
    await waitFor(() => expect(within(t).getByTestId('start-here')).toHaveAttribute('data-shown', 'true'), {
      timeout: 20_000,
    });
    await releaseElsewhere(first.api);
    await act(() => first.client.invalidateQueries());
    await waitFor(() => expect(screen.queryByTestId('start-here')).toBeNull(), { timeout: 20_000 });
    // A reload: the same workspace, a new page with nothing remembered.
    first.unmount();
    localStorage.clear();
    window.location.hash = '#/';
    render(<App client={createQueryClient()} />);
    // Every time the page is drawn until the releases have answered, the mark is never seen.
    const seen: boolean[] = [];
    const watch = new MutationObserver(() =>
      seen.push(!!document.querySelector('[data-testid="start-here"][data-shown]')),
    );
    watch.observe(document.body, { childList: true, subtree: true, attributes: true });
    const again = await table();
    await waitFor(() => expect(localStorage.getItem(STORE_KEY)).toBe(reference().demonstrationOrderId), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe('#/');
    await waitFor(() => expect(within(again).queryByTestId('start-here')).toBeNull(), { timeout: 20_000 });
    watch.disconnect();
    expect(seen.some(Boolean)).toBe(false);
  });

  it('lets an address that names an order win over the start order', async () => {
    const ref = reference();
    const other = ref.orders
      .filter((o) => o.state === 'blocked' && o.id !== ref.demonstrationOrderId)
      .sort((a, b) => a.position - b.position)[0];
    renderPage(`#/orders/${other.id}`);
    const t = await table();
    await waitFor(() =>
      expect(within(t).getByTestId(`order-row-${other.position}`)).toHaveAttribute('aria-selected', 'true'),
    );
    expect(window.location.hash).toBe(`#/orders/${other.id}`);
  });

  it('treats every visit as a first visit where the browser keeps nothing', async () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('storage is blocked');
    });
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('storage is blocked');
    });
    const { api } = renderPage();
    const t = await table();
    const row = api.rows().find((r) => r.orderId === api.reference.demonstrationOrderId)!;
    await waitFor(() =>
      expect(within(t).getByTestId(`order-row-${row.position}`)).toHaveAttribute('aria-selected', 'true'),
    );
    expect(window.location.hash).toBe('#/');
  });

  it('asks for no page around the start order once it is released, and the figures and the supplier list still come', async () => {
    const first = renderPage();
    await table();
    // The seventh step on another page: the 117 packs received, then every order due now released.
    const base = 'http://localhost/contrast/api/v1';
    const post = (path: string, body: object, key?: string) =>
      first.api.handle(
        new Request(`${base}${path}`, {
          method: 'POST',
          headers: {
            'X-Contrast-Request': '1',
            'Content-Type': 'application/json',
            ...(key ? { 'Idempotency-Key': key } : {}),
          },
          body: JSON.stringify(body),
        }),
      );
    const body = {
      shipmentId: receiptReference().shipments.a91f55ee.id,
      lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
    };
    const preview = (await (await post('/receipts/preview', body)).json()) as {
      basis: { planId: string };
    };
    const recorded = await post(
      '/receipts',
      { ...body, basedOnPlanId: preview.basis.planId },
      '6b0c9e1a-1f2d-4c3b-9a8e-000000000002',
    );
    expect(recorded.status).toBe(201);
    await releaseElsewhere(first.api);
    const start = first.api.reference.demonstrationOrderId;
    expect(first.api.rows().find((r) => r.orderId === start)!.state).toBe('released');
    // A new browser: the same workspace, nothing remembered.
    first.unmount();
    localStorage.clear();
    first.calls.length = 0;
    window.location.hash = '#/';
    render(<App client={createQueryClient()} />);
    await screen.findByTestId('board-heading');
    const strip = await screen.findByTestId('strip');
    await waitFor(
      () => expect(within(strip).getAllByTestId(/^tile-[a-z_]+-value$/).length).toBeGreaterThan(0),
      {
        timeout: 20_000,
      },
    );
    expect(within(strip).queryByTestId('strip-error')).toBeNull();
    expect(first.calls.filter((c) => new URL(c.url).searchParams.has('around'))).toEqual([]);
    window.location.hash = '#/suppliers';
    expect(
      await screen.findByTestId('supplier-list-first-line', {}, { timeout: 20_000 }),
    ).toBeInTheDocument();
    expect(screen.queryByText(/The figures come with the board, and the board could not be read/)).toBeNull();
  }, 60_000);

  it('keeps the figures of the first page when the page around an order is refused', async () => {
    const { api, calls } = mockApi();
    const later = api.rows().filter((r) => r.dueGroup === 'later');
    expect(later.length).toBeGreaterThan(100);
    // An order no longer on the tab it was asked for on: the read around it is refused, and the board stays at its first
    // page.
    askRowOnBoard('5f0c1d2e-3b4a-4c5d-8e6f-708192a3b4c5', 'later');
    document.documentElement.lang = 'en-GB';
    window.scrollTo = () => {};
    window.location.hash = '#/';
    render(<App client={createQueryClient()} />);
    await table();
    await waitFor(() => expect(calls.some((c) => new URL(c.url).searchParams.has('around'))).toBe(true), {
      timeout: 20_000,
    });
    const strip = await screen.findByTestId('strip');
    await waitFor(
      () => expect(within(strip).getAllByTestId(/^tile-[a-z_]+-value$/).length).toBeGreaterThan(0),
      {
        timeout: 20_000,
      },
    );
    expect(within(strip).queryByTestId('strip-error')).toBeNull();
    expect(within(region()).getAllByTestId(/^order-row-/).length).toBeGreaterThan(0);
  }, 60_000);
});

describe('the folded board', () => {
  it('folds the ready run from queue 1 up to the run-out line on the tab of the starting order, names its positions, shows the few ready rows after it, and never renumbers', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const t = await table();
    const dueNow = api.rows().filter((r) => r.dueGroup === 'overdue' || r.dueGroup === 'today');
    // The tab holds the order the tour starts from, so no row stays above the fold.
    expect(dueNow.some((r) => r.orderId === api.reference.demonstrationOrderId)).toBe(true);
    let end = 0;
    while (dueNow[end].state === 'ready') end += 1;
    const run = dueNow.slice(0, end);
    // F1's candy canes run out inside the run: one fold up to that position, the line, then the ready rows after it.
    const at = api.reference.caneRunOut.runOutPosition;
    const cut = run.findIndex((r) => r.position === at) + 1;
    const [before, after] = [run.slice(0, cut), run.slice(cut)];
    expect(before.length).toBeGreaterThanOrEqual(4);
    expect(after.map((r) => r.position)).toEqual([90, 91]);
    const fold = within(t).getByTestId(`fold-${before[0].position}-${at}`);
    expect(before[0].position).toBe(1);
    expect(fold).toHaveTextContent(`Positions 1 to ${at}: ${before.length} ready orders${W.SHOW_THEM}`);
    for (const r of before) expect(within(t).queryByTestId(`order-row-${r.position}`)).toBeNull();
    const lines = within(t).getAllByRole('row');
    const ids = lines.map((r) => r.dataset.testid ?? '');
    const line = ids.indexOf(`run-out-${api.reference.caneRunOut.partId}`);
    // The fold is the table's first row of orders, the run-out line straight after it.
    expect(ids.filter((id) => id.startsWith('order-row-') || id.startsWith('fold-'))[0]).toBe(`fold-1-${at}`);
    expect(ids.slice(line - 1, line + 1)).toEqual([
      `fold-${before[0].position}-${at}`,
      `run-out-${api.reference.caneRunOut.partId}`,
    ]);
    // Three ready rows or fewer after the line are rows, then the first order that is not ready.
    const next = dueNow[end];
    expect(ids.slice(line + 1, line + 2 + after.length)).toEqual([
      ...after.map((r) => `order-row-${r.position}`),
      `order-row-${next.position}`,
    ]);
    expect(ids.filter((id) => id.startsWith('fold-'))).toHaveLength(1);
    for (const r of after)
      expect(within(t).getByTestId(`order-row-${r.position}`)).toHaveTextContent(W.STATE_WORDS.ready);
    expect(within(t).getByTestId(`order-row-${next.position}`)).toHaveTextContent(next.customerName);
    expect(within(t).getByTestId(`order-row-${next.position}`)).toHaveTextContent(
      `${W.STATE_WORDS[next.state]}${W.WHY_NOT}`,
    );
    await user.click(within(fold).getByRole('button', { name: W.SHOW_THEM }));
    expect(within(t).queryByTestId(/^fold-/)).toBeNull();
    for (const r of dueNow) expect(within(t).getByTestId(`order-row-${r.position}`)).toBeInTheDocument();
    expect(within(t).getByTestId(`select-order-${run[0].position}`)).toHaveFocus();
  });

  /** Rows 1 to n, ready but the last; and the lines foldRows makes of them, as test ids. */
  const row = (position: number, state: BoardRow['state']) =>
    ({ position, orderId: `o${position}`, state, remainingBaskets: 1 }) as BoardRow;
  const board = (n: number) =>
    Array.from({ length: n }, (_, i) => row(i + 1, i + 1 === n ? 'short' : 'ready'));
  const cane = { partId: 'PART004', partName: 'Candy Canes (12 ct)', usableUnits: 70 };
  const kinds = (rows: BoardRow[], options: Partial<Parameters<typeof foldRows>[1]> = {}) =>
    foldRows(rows, { open: false, selectedOrderId: null, ...options }).map((l) =>
      l.kind === 'fold' ? `fold-${l.first}-${l.last}` : l.kind === 'row' ? `${l.row.position}` : 'run-out',
    );

  it('folds a run of four rows or more, never fewer, and keeps the selected row out of every fold', () => {
    expect(kinds(board(8))).toEqual(['1', '2', '3', 'fold-4-7', '8']);
    expect(kinds(board(7))).toEqual(['1', '2', '3', '4', '5', '6', '7']);
    expect(kinds(board(5))).toEqual(['1', '2', '3', '4', '5']);
    expect(kinds(board(8), { selectedOrderId: 'o5' }).every((k) => !k.startsWith('fold'))).toBe(true);
    // A selected row deep in a run cuts it: the rows before it and the rows after it fold on their own.
    expect(kinds(board(20), { selectedOrderId: 'o10' })).toEqual([
      '1',
      '2',
      '3',
      'fold-4-9',
      '10',
      'fold-11-19',
      '20',
    ]);
    expect(kinds(board(20), { selectedOrderId: 'o6' })).toEqual([
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      'fold-7-19',
      '20',
    ]);
    // Every row ready, as after a receipt that leaves no order due now short: the selected one is still near the top.
    const ready = Array.from({ length: 97 }, (_, i) => row(i + 1, 'ready'));
    expect(kinds(ready, { selectedOrderId: 'o93' })).toEqual([
      '1',
      '2',
      '3',
      'fold-4-92',
      '93',
      'fold-94-97',
    ]);
    expect(kinds(board(8), { open: true }).every((k) => !k.startsWith('fold'))).toBe(true);
  });

  it('ends the fold at the run-out line and never puts the line inside a fold or between two folds', () => {
    // Cut by the line, three ready rows after it: they stay rows.
    expect(kinds(board(12), { runOut: [{ ...cane, position: 8 }] })).toEqual([
      '1',
      '2',
      '3',
      'fold-4-8',
      'run-out',
      '9',
      '10',
      '11',
      '12',
    ]);
    // Four ready rows after it: the first stays a row under the line, and the three left are too few to fold.
    expect(kinds(board(12), { runOut: [{ ...cane, position: 7 }] })).toEqual([
      '1',
      '2',
      '3',
      'fold-4-7',
      'run-out',
      '8',
      '9',
      '10',
      '11',
      '12',
    ]);
    // More after it: the first row under the line, then the rest folded.
    expect(kinds(board(14), { runOut: [{ ...cane, position: 7 }] })).toEqual([
      '1',
      '2',
      '3',
      'fold-4-7',
      'run-out',
      '8',
      'fold-9-13',
      '14',
    ]);
    // Too few before the line to fold: those stay rows, and the run after it folds on its own.
    expect(kinds(board(12), { runOut: [{ ...cane, position: 5 }] })).toEqual([
      '1',
      '2',
      '3',
      '4',
      '5',
      'run-out',
      'fold-6-11',
      '12',
    ]);
    expect(kinds(board(12), { runOut: [{ ...cane, position: 2 }] })).toEqual([
      '1',
      '2',
      'run-out',
      '3',
      'fold-4-11',
      '12',
    ]);
  });

  it('folds the released rows after the first ten only when four or more are left', () => {
    const released = (n: number) => Array.from({ length: n }, (_, i) => row(i + 1, 'released'));
    expect(kinds(released(13), { released: true })).toHaveLength(13);
    expect(kinds(released(14), { released: true })).toEqual([
      ...Array.from({ length: 10 }, (_, i) => `${i + 1}`),
      'fold-11-14',
    ]);
  });
});

describe('the Next action cell', () => {
  it("links a short row to its part's shortage", async () => {
    const { api } = renderPage();
    const t = await table();
    const short = api.rows().find((r) => r.nextAction === 'decide_shortage')!;
    const link = await within(within(t).getByTestId(`order-row-${short.position}`)).findByRole('link', {
      name: W.SEE_THE_SHORTAGE,
    });
    expect(link).toHaveAttribute('href', `#/shortages/se-1-${short.primaryBlocker!.partId}-1`);
  });

  it('says so and offers nothing to press when no shortage can be opened for the part', async () => {
    const { api } = renderPage('#/', { shortageParts: [] });
    await screen.findByText(W.NO_SHORTAGE);
    const t = await table();
    const short = api.rows().find((r) => r.nextAction === 'decide_shortage')!;
    const cells = within(within(t).getByTestId(`order-row-${short.position}`)).getAllByRole('cell');
    const next = cells[cells.length - 1];
    expect(next).toHaveTextContent(W.NO_SHORTAGE_OPEN);
    expect(within(next).queryByRole('link')).toBeNull();
    expect(within(next).queryByRole('button')).toBeNull();
  });
});

describe('the first minute', () => {
  it('shows labelled loading rows and the release button off, with no figure, until the board answers', async () => {
    // The board's answer waits until the loading state has been read.
    const board = gate();
    renderPage('#/', { delayMs: (path) => (path === '/board' ? board.closed : 0) });
    const loading = await screen.findByTestId('board-loading');
    // On the first card the headline's place says what is being read, for the day the workspace plans; the frame
    // below keeps its name but says nothing of its own, nor does the shortage list's place.
    const headline = screen.getByTestId('headline');
    expect(within(headline).getByRole('status')).toHaveTextContent("Reading Friday's orders and their lots.");
    expect(within(loading).queryByRole('status')).toBeNull();
    expect(within(loading).getByRole('table', { name: W.LOADING_BOARD })).toBeInTheDocument();
    expect(screen.queryByText(W.LOADING_BOARD)).toBeNull();
    expect(screen.queryByText(W.LOADING)).toBeNull();
    expect(screen.queryByTestId('board-summary')).toBeNull();
    expect(screen.queryByText(W.NO_ORDERS_IN_TAB)).toBeNull();
    const release = await screen.findByRole('region', { name: 'Release' });
    const button = within(release).getByRole('button', { name: W.REVIEW_TODAY });
    expect(button).toBeDisabled();
    expect(button).not.toHaveTextContent(/\d/);
    expect(
      within(region())
        .getAllByRole('tab')
        .map((t) => t.textContent?.trim()),
    ).toEqual(['Due now', 'Next 7 days', 'Later', 'Released']);
    board.open();
    expect(await screen.findByTestId('board-summary', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(screen.queryByTestId('board-loading')).toBeNull();
    // The headline takes the same place.
    expect(within(headline).getByTestId('board-due-now')).toBeInTheDocument();
    expect(screen.queryByTestId('board-reading')).toBeNull();
  });

  it('keeps "Loading the board" above the frame where there is no headline\'s place to say what is read', async () => {
    // The board shown by itself (as on a day picked on the calendar, where the headline already stands): its frame says
    // what it waits for, and no reading line is drawn.
    const board = gate();
    mockApi({ delayMs: (path) => (path === '/board' ? board.closed : 0) });
    render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={createQueryClient()}>
          <BoardPanel
            selectedOrderId={null}
            onSelectOrder={() => {}}
            releaseSelection={new Map()}
            onToggleRelease={() => {}}
          />
        </QueryClientProvider>
      </MantineProvider>,
    );
    const loading = await screen.findByTestId('board-loading');
    expect(within(loading).getByRole('status')).toHaveTextContent(W.LOADING_BOARD);
    expect(screen.queryByTestId('board-reading')).toBeNull();
    expect(screen.queryByTestId('board-cards-wait')).toBeNull();
    board.open();
    expect(await screen.findByTestId('board-summary', {}, { timeout: 20_000 })).toBeInTheDocument();
  });

  it('shows the fixed sentence for a data error after a good load, with no figure and no release offered', async () => {
    const user = userEvent.setup();
    const { api, client } = renderPage();
    await screen.findByTestId('board-summary');
    const item = {
      code: 'fractional_quantity',
      table: 'orderLines',
      id: 'L-1',
      field: 'quantity',
      value: '1.5',
    };
    api.failBoard({
      status: 422,
      code: 'data_error',
      message: 'The data breaks a rule the plan needs.',
      details: { errors: [item] },
    });
    await act(() => client.invalidateQueries({ queryKey: ['board'] }));
    const alert = await within(region()).findByTestId('board-error');
    expect(alert).toHaveTextContent(W.DATA_ERROR);
    expect(alert).toHaveTextContent(W.dataErrorItem(item));
    expect(screen.queryByTestId('board-summary')).toBeNull();
    expect(screen.queryByTestId('board-plan')).toBeNull();
    expect(screen.queryByTestId(/^due-card-/)).toBeNull();
    expect(within(region()).queryByRole('table')).toBeNull();
    const release = screen.getByRole('region', { name: 'Release' });
    expect(within(release).getByRole('button', { name: W.REVIEW_TODAY })).toBeDisabled();
    api.failBoard(null);
    await user.click(within(alert).getByRole('button', { name: W.TRY_AGAIN }));
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
  });

  it("treats a data error on another tab as the plan's, so no earlier figure or approval is offered anywhere", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const release = await screen.findByRole('region', { name: 'Release' }, { timeout: 20_000 });
    await within(release).findByRole(
      'button',
      { name: /^Review today's release \(\d+ orders\)$/ },
      { timeout: 20_000 },
    );
    // Open the start order's window and wait for its answer before the plan breaks.
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    const panel = await screen.findByTestId('evidence-panel', {}, { timeout: 20_000 });
    await within(panel).findByTestId('evidence-heading', {}, { timeout: 20_000 });
    await waitFor(() => expect(panel).not.toHaveTextContent(E.LOADING_EVIDENCE));
    api.failBoard({ status: 422, code: 'data_error', message: 'The data breaks a rule the plan needs.' });
    await user.click(within(region()).getByRole('tab', { name: /^Next 7 days\b/ }));
    expect(await within(region()).findByTestId('board-error')).toHaveTextContent(W.DATA_ERROR);

    // The release button from the earlier due-now answer is off and names no number.
    expect(within(release).getByRole('button', { name: W.REVIEW_TODAY })).toBeDisabled();
    expect(within(release).queryByRole('button', { name: /\(\d+ orders\)/ })).toBeNull();
    // The shortage line's figures and the panel's evidence are of the earlier plan: neither is shown, and nothing
    // looks as if it were still loading.
    const shortages = screen.getByRole('region', { name: W.SHORTAGES });
    expect(within(shortages).getByTestId('shortages-no-plan')).toHaveTextContent(W.NO_PLAN_SEE_BOARD);
    expect(within(shortages).queryByRole('link', { name: W.SEE_THE_SHORTAGE })).toBeNull();
    expect(within(panel).getByTestId('evidence-no-plan')).toHaveTextContent(W.NO_PLAN_SEE_BOARD);
    expect(panel).not.toHaveTextContent(E.LOADING_EVIDENCE);
    // Back on Due now, the answer kept from before is not shown as the plan either.
    await user.click(within(region()).getByRole('tab', { name: /^Due now\b/ }));
    expect(await within(region()).findByTestId('board-error')).toHaveTextContent(W.DATA_ERROR);
    expect(screen.queryByTestId('board-summary')).toBeNull();

    // A later read that gives a plan brings every figure back.
    api.failBoard(null);
    await user.click(
      within(within(region()).getByTestId('board-error')).getByRole('button', { name: W.TRY_AGAIN }),
    );
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(
      await within(release).findByRole('button', { name: /^Review today's release \(\d+ orders\)$/ }),
    ).toBeEnabled();
    expect(screen.queryByTestId('shortages-no-plan')).toBeNull();
  });

  it("says today's orders are released once the due-now orders are released", async () => {
    const user = userEvent.setup();
    renderPage();
    const release = await screen.findByRole('region', { name: 'Release' });
    await user.click(
      await within(release).findByRole('button', { name: /^Review today's release \(\d+ orders\)$/ }),
    );
    const review = await screen.findByTestId('release-preview');
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    expect(await within(release).findByTestId('todays-release-approved')).toHaveTextContent(
      W.TODAYS_RELEASE_APPROVED,
    );
    expect(within(release).queryByRole('button', { name: /^Review today's release/ })).toBeNull();
  });
});

describe('two selections answered in reverse order', () => {
  it("keeps the later selection and its answer when the earlier order's answer arrives last", async () => {
    const user = userEvent.setup();
    // The earlier order's answer is held until the later one is shown, so it always arrives last.
    const first = gate();
    const { api } = mockApi({
      delayMs: (path) => (path.endsWith('/evidence') && path.includes(firstId) ? first.closed : 0),
    });
    const [a, b] = api.rows().filter((r) => r.state === 'short');
    const firstId = a.orderId;
    localStorage.setItem(STORE_KEY, 'an-earlier-visit');
    const client = createQueryClient();
    function Probe({ orderId }: { orderId: string | null }) {
      const q = useOrderEvidence(orderId);
      const shown = q.data && q.data.order.orderId === orderId ? q.data.order.orderId : 'none';
      return <output data-testid="probe">{shown}</output>;
    }
    function Harness() {
      const [selected, setSelected] = useState<string | null>(null);
      return (
        <>
          <BoardPanel
            selectedOrderId={selected}
            onSelectOrder={setSelected}
            releaseSelection={new Map()}
            onToggleRelease={() => {}}
          />
          <Probe orderId={selected} />
        </>
      );
    }
    render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <Harness />
        </QueryClientProvider>
      </MantineProvider>,
    );
    const t = await screen.findByRole('table', { name: 'Orders' });
    await user.click(within(t).getByTestId(`why-not-${a.position}`));
    await user.click(within(t).getByTestId(`why-not-${b.position}`));
    await waitFor(() => expect(screen.getByTestId('probe')).toHaveTextContent(b.orderId));
    first.open();
    await waitFor(() => expect(client.getQueryState(keys.orderEvidence(a.orderId))?.status).toBe('success'), {
      timeout: 20_000,
    });
    expect(screen.getByTestId('probe')).toHaveTextContent(b.orderId);
    expect(within(t).getByTestId(`order-row-${b.position}`)).toHaveAttribute('aria-selected', 'true');
    expect(within(t).getByTestId(`order-row-${a.position}`)).not.toHaveAttribute('aria-selected');
  });
});

describe('accessibility of the board', () => {
  it('has no axe violation on the Later tab with its "Why not?" buttons and the fold open', async () => {
    const user = userEvent.setup();
    renderPage();
    await table();
    await user.click(within(region()).getByRole('tab', { name: /^Later\b/ }));
    await table();
    const fold = within(region()).queryByRole('button', { name: W.SHOW_THEM });
    if (fold) await user.click(fold);
    // One axe run over the whole board takes tens of seconds on a busy machine.
    expect(await axeViolations()).toEqual([]);
  }, 90_000);

  it('has no axe violation while the board is loading or shows a data error', async () => {
    const board = gate();
    const { api, client } = renderPage('#/', { delayMs: (path) => (path === '/board' ? board.closed : 0) });
    await screen.findByTestId('board-loading');
    expect(await axeViolations()).toEqual([]);
    board.open();
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    api.failBoard({
      status: 422,
      code: 'data_error',
      message: 'The data breaks a rule the plan needs.',
      details: { errors: [] },
    });
    await act(() => client.invalidateQueries({ queryKey: ['board'] }));
    await screen.findByTestId('board-error');
    expect(await axeViolations()).toEqual([]);
  });
});

/** Approves today's release on the mock directly, as another browser would, so this page has not seen it. */
async function releaseElsewhere(api: { handle(r: Request): Promise<Response> }) {
  const base = 'http://localhost/contrast/api/v1';
  const headers = {
    'Content-Type': 'application/json',
    'X-Contrast-Request': '1',
    'Idempotency-Key': 'k-other',
  };
  const preview = await (
    await api.handle(
      new Request(`${base}/releases/preview`, {
        method: 'POST',
        headers,
        body: JSON.stringify({ selection: 'due_now' }),
      }),
    )
  ).json();
  const approved = await api.handle(
    new Request(`${base}/releases`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ previewToken: preview.previewToken, action: 'a-other' }),
    }),
  );
  expect(approved.status).toBe(201);
}

describe('the run-out line', () => {
  it("draws F1's candy-cane line under the row where the usable canes run out, from the board's stored figure", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const t = await table();
    const cane = api.reference.caneRunOut;
    const line = within(t).getByTestId(`run-out-${cane.partId}`);
    const partName = api.reference.parts.find((p) => p.part === cane.partId)!.name;
    expect(line).toHaveTextContent(W.runOutLine(partName, cane.runOutPosition, cane.usableUnits));
    expect(line).toHaveTextContent(
      `Candy canes run out at position ${cane.runOutPosition}: the ${cane.usableUnits} usable packs are taken. Later orders that need them are short.`,
    );
    await user.click(within(t).getAllByRole('button', { name: W.SHOW_THEM })[0]);
    const rows = within(t).getAllByRole('row');
    const at = rows.findIndex((r) => r.dataset.testid === `order-row-${cane.runOutPosition}`);
    expect(rows[at + 1]).toBe(within(t).getByTestId(`run-out-${cane.partId}`));
  });

  it('draws no line where the board carries no run-out, or where the position is not on the page', () => {
    const row = (position: number, state: BoardRow['state']) =>
      ({ position, orderId: `o${position}`, state, remainingBaskets: 1 }) as BoardRow;
    const rows = [1, 2, 3, 4, 5, 6, 7, 8].map((p) => row(p, p === 8 ? 'short' : 'ready'));
    const cane = { partId: 'PART004', partName: 'Candy Canes (12 ct)', usableUnits: 70 };
    const kinds = (runOut: Parameters<typeof foldRows>[1]['runOut']) =>
      foldRows(rows, { open: false, selectedOrderId: null, runOut }).map((l) =>
        l.kind === 'fold' ? `fold-${l.first}-${l.last}` : l.kind === 'row' ? `${l.row.position}` : 'run-out',
      );
    expect(kinds(null)).toEqual(['1', '2', '3', 'fold-4-7', '8']);
    expect(kinds([{ ...cane, position: 40 }])).toEqual(['1', '2', '3', 'fold-4-7', '8']);
    expect(kinds([{ ...cane, position: null }])).toEqual(['1', '2', '3', 'fold-4-7', '8']);
    expect(kinds([{ ...cane, position: 7 }])).toEqual(['1', '2', '3', 'fold-4-7', 'run-out', '8']);
  });

  it('draws no line once a release has made the plan new and the board carries no run-out', async () => {
    const { api, client } = renderPage();
    const t = await table();
    const id = `run-out-${api.reference.caneRunOut.partId}`;
    expect(within(t).getByTestId(id)).toBeInTheDocument();
    await releaseElsewhere(api);
    await act(() => client.invalidateQueries({ queryKey: ['board'] }));
    await waitFor(() => expect(screen.getByTestId('board-plan')).toHaveAttribute('data-plan', 'pl-1-2'));
    expect(within(await table()).queryByTestId(id)).toBeNull();
  });
});

describe("after today's release (F2)", () => {
  async function approveToday(user: ReturnType<typeof userEvent.setup>) {
    const release = await screen.findByRole('region', { name: 'Release' });
    await user.click(
      await within(release).findByRole('button', { name: /^Review today's release \(\d+ orders\)$/ }),
    );
    const review = await screen.findByTestId('release-preview');
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    return within(release).findByTestId('todays-release-approved');
  }

  it("shows F2's counts by key, with the approved line in place of the release button", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await table();
    const f = api.reference.fridayStates;
    const dueNow = group(f.overdue, f.today);
    const replaced = await approveToday(user);
    expect(replaced).toHaveTextContent(W.TODAYS_RELEASE_APPROVED);
    const card = screen.getByTestId('due-card-due_now');
    await waitFor(() => expect(card).toHaveTextContent(W.cardStates.released(dueNow.ready.orders)));
    // The figure leads with what was released, and the caption says what is left: the 3 left are still short.
    expect(within(card).getByTestId('due-card-due_now-headline')).toHaveTextContent(
      W.cardStates.released(dueNow.ready.orders),
    );
    expect(within(card).getByTestId('due-card-due_now-headline')).not.toHaveTextContent(
      W.cardReady(0, dueNow.orders - dueNow.ready.orders),
    );
    expect(W.cardReady(0, 0)).toBe('No orders left');
    expect(card).toHaveTextContent(openBaskets(dueNow.baskets - dueNow.ready.baskets));
    expect(card).toHaveTextContent(W.cardOpenStates.short(dueNow.short.orders));
    expect(card).not.toHaveTextContent(/\d+ ready \(/);
    const tabs = within(region()).getByRole('tablist', { name: W.BOARD_TABS_LABEL });
    expect(within(tabs).getByRole('tab', { name: /^Due now\b/ })).toHaveTextContent(
      String(dueNow.orders - dueNow.ready.orders),
    );
    expect(within(tabs).getByRole('tab', { name: /^Released\b/ })).toHaveTextContent(
      String(dueNow.ready.orders),
    );
    expect(screen.getByTestId('board-summary')).toHaveTextContent(
      W.summaryLine({
        openOrders: f.all.ready.orders + f.all.short.orders + f.all.no_lasting_stock.orders,
        ready: f.all.ready.orders - dueNow.ready.orders,
        short: f.all.short.orders,
        noLastingStock: f.all.no_lasting_stock.orders,
        released: dueNow.ready.orders,
      }),
    );
    // The mock makes its plan at the test's own time, so the zone's name is the one it has now.
    const zone = zoneName(new Date().toISOString(), 'America/New_York');
    expect(screen.getByTestId('board-plan')).toHaveAttribute('data-plan', 'pl-1-2');
    expect(screen.getByTestId('board-plan')).toHaveTextContent(
      new RegExp(`^Calculated \\d\\d:\\d\\d warehouse time \\(${zone}\\)$`),
    );
  });

  it('opens the Released tab with its banner, the release line from the release list, and the folded rows', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await table();
    expect(within(region()).getByTestId('board-definitions')).toHaveTextContent(
      'Ready: at its turn, every ingredient is on the shelf in lots that may still ship. Queue: committed ship date first, then date placed.',
    );
    await approveToday(user);
    // The approval itself opens the Released tab.
    await waitFor(() =>
      expect(within(region()).getByRole('tab', { name: /^Released\b/ })).toHaveAttribute(
        'aria-selected',
        'true',
      ),
    );
    const banner = await screen.findByTestId('released-banner');
    // The two definitions are about the queue; the Released tab does not draw them.
    expect(within(region()).queryByTestId('board-definitions')).toBeNull();
    const res = await api.handle(new Request('http://localhost/contrast/api/v1/releases'));
    const [rel] = (await res.json()).items;
    await waitFor(() => expect(banner).toHaveTextContent(W.releaseLine(rel)));
    // A release reserves, and says so.
    expect(banner).toHaveTextContent(
      'Release rel-1-1: 94 orders released, 116 baskets; 813 units reserved from 23 lots.',
    );
    expect(banner).toHaveTextContent(W.CREATING_PACKING_TASK);
    // What the release did is said once, in the banner, in the warehouse's words.
    expect(within(banner).getByTestId('released-did')).toHaveTextContent(
      'Releasing held the stock for these orders on their lots and gave them one packing list. Nothing is shipped and no production is posted.',
    );
    // The release box's own sentence is the banner's last: said once, not twice.
    expect((banner.textContent ?? '').split(W.NO_POSTING).length - 1).toBe(1);
    expect(banner).not.toHaveTextContent(/Packing started/);
    const t = await table();
    const released = api.rows().filter((r) => r.state === 'released');
    for (const r of released.slice(0, 10)) {
      const tr = within(t).getByTestId(`order-row-${r.position}`);
      // The row's next step is the release's packing list; where its packing task stands is the banner's to say.
      expect(within(tr).getByRole('link', { name: 'Packing list' })).toHaveAttribute(
        'href',
        `#/releases/${rel.releaseId}/packing`,
      );
      expect(tr).not.toHaveTextContent(/packing task pending|Creating the packing task/);
      expect(within(tr).queryByRole('button', { name: WHY_NOT_NAMED })).toBeNull();
      // A released order is no longer overdue to anyone: its date reads as a date.
      const date = within(tr).getByTestId(`due-${r.position}`);
      expect(visibleText(date)).toBe(dueText(dueCell(r.committedShipDate, api.reference.planningDate, true)));
      expect(date).toHaveAttribute('data-when', 'released');
      expect(date).not.toHaveTextContent(/overdue/i);
    }
    const rest = released.slice(10);
    const fold = within(t).getByTestId(`fold-${rest[0].position}-${rest[rest.length - 1].position}`);
    expect(fold).toHaveTextContent(
      W.releasedFoldLine(
        rest.length,
        rest.reduce((n, r) => n + r.remainingBaskets, 0),
      ),
    );
    expect(within(t).queryByTestId(/^run-out-/)).toBeNull();
  });

  it('prints "Packing started <HH:MM>" only once the packing task was taken, and the task number while it is open', async () => {
    const user = userEvent.setup();
    const planAt = Date.UTC(2026, 11, 11, 15, 30);
    let clock = planAt;
    // The page's clock starts at the mock's, as a browser's and the instance's agree: the release review counts the
    // preview's minutes by the page's clock up to the end the mock gives it, so a page on the real date would find
    // the preview long expired. Only the date is faked, and it runs on from there.
    vi.useFakeTimers({ toFake: ['Date'], shouldAdvanceTime: true });
    vi.setSystemTime(planAt);
    const { api, client } = renderPage('#/', { now: () => clock });
    await table();
    await approveToday(user);
    await user.click(within(region()).getByRole('tab', { name: /^Released\b/ }));
    const banner = await screen.findByTestId('released-banner');
    api.setPacking('rel-1-1', 'open', '41');
    await act(() => client.invalidateQueries());
    await waitFor(() =>
      expect(banner).toHaveTextContent(
        "Packing task 41 is open in Supply Chain Orchestrator's worklist, for ContrastPacking.",
      ),
    );
    const t = await table();
    const first = api.rows().filter((r) => r.state === 'released')[0];
    await waitFor(() =>
      expect(within(t).getByTestId(`order-row-${first.position}`)).toHaveTextContent(
        'Released; packing task open (task 41)',
      ),
    );
    // What the row shows is the Released chip and, in the next action's column, the task's number alone: the
    // sentence is kept for a reader of words.
    const shown = within(t).getByTestId(`next-task-${first.position}`);
    expect(shown).toHaveTextContent(/^Task 41$/);
    expect(shown).toHaveAttribute('aria-hidden', 'true');
    expect(shown.previousElementSibling).toHaveClass('app-sr');
    expect(shown.previousElementSibling).toHaveTextContent(/^Released; packing task open \(task 41\)$/);
    expect(banner).not.toHaveTextContent(/Packing started/);
    clock = planAt + 25 * 60_000;
    api.setPacking('rel-1-1', 'started', '41');
    await act(() => client.invalidateQueries());
    const time = actionTime(new Date(clock).toISOString(), 'America/New_York');
    expect(time).toMatch(/^\d\d:\d\d EST$/);
    await waitFor(() => expect(banner).toHaveTextContent(`Packing started ${time}.`));
    await waitFor(() =>
      expect(within(t).getByTestId(`order-row-${first.position}`)).toHaveTextContent(
        `Packing started ${time}`,
      ),
    );
  });
});

describe("a release between the board's read and the panel's", () => {
  it('reads the board again when the panel answers from a newer plan, so both show one plan', async () => {
    const user = userEvent.setup();
    const { api } = mockApi();
    localStorage.setItem(STORE_KEY, 'an-earlier-visit');
    const client = createQueryClient();
    const shown: string[] = [];
    /** Stands in for the evidence panel: it shows its answer only when its plan is the board's, as the panel does. */
    function Panel({ orderId, board }: { orderId: string | null; board: BoardView | null }) {
      const q = useOrderEvidence(orderId);
      const readAgain = useReadPlanAgain();
      const plan = q.data?.context.planId;
      const mismatch = !!board && !!plan && plan !== board.planId;
      useEffect(() => {
        if (mismatch) readAgain();
      }, [mismatch, readAgain]);
      const text = !board || !plan || mismatch ? 'loading' : `${plan}/${board.planId}`;
      shown.push(text);
      return <output data-testid="panel">{text}</output>;
    }
    function Harness() {
      const [selected, setSelected] = useState<string | null>(null);
      const [board, setBoard] = useState<BoardView | null>(null);
      return (
        <>
          <BoardPanel
            selectedOrderId={selected}
            onSelectOrder={setSelected}
            releaseSelection={new Map()}
            onToggleRelease={() => {}}
            onBoardView={setBoard}
          />
          <Panel orderId={selected} board={board} />
        </>
      );
    }
    render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <Harness />
        </QueryClientProvider>
      </MantineProvider>,
    );
    const t = await screen.findByRole('table', { name: 'Orders' });
    expect(screen.getByTestId('board-plan')).toHaveAttribute('data-plan', 'pl-1-1');
    await releaseElsewhere(api);
    const short = api.rows().find((r) => r.state === 'short')!;
    await user.click(within(t).getByTestId(`why-not-${short.position}`));
    await waitFor(() => expect(screen.getByTestId('panel')).toHaveTextContent('pl-1-2/pl-1-2'));
    expect(screen.getByTestId('board-plan')).toHaveAttribute('data-plan', 'pl-1-2');
    // No moment showed the panel's answer beside a board of another plan.
    expect(shown.filter((s) => s !== 'loading').every((s) => s === 'pl-1-2/pl-1-2')).toBe(true);
    expect(await screen.findByRole('tab', { name: /^Released\b/ })).toHaveTextContent(
      String(api.rows().filter((r) => r.state === 'released').length),
    );
  });
});

describe('the addresses of the evidence panel', () => {
  it('reads and writes the order, the lots view and one part of it', () => {
    const id = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';
    expect(viewInPath(`/orders/${id}`)).toEqual({ kind: 'evidence' });
    expect(viewInPath(`/orders/${id}/lots`)).toEqual({ kind: 'lots', partId: null });
    expect(viewInPath(`/orders/${id}/lots/PART004`)).toEqual({ kind: 'lots', partId: 'PART004' });
    expect(viewInPath('/shortages/se-1-PART004-1')).toBeNull();
    expect(viewInPath('/')).toBeNull();
    for (const view of [
      { kind: 'evidence' } as const,
      { kind: 'lots', partId: null } as const,
      { kind: 'lots', partId: 'PART004' } as const,
    ]) {
      const path = pathOfView(id, view);
      expect(viewInPath(path)).toEqual(view);
    }
    expect(pathOfView(id, { kind: 'lots', partId: 'PART004' })).toBe(`/orders/${id}/lots/PART004`);
  });
});

describe('the date cell on the other tabs', () => {
  it('reads "Tomorrow" and "In n days" on Next 7 days, and opens the full date of an overdue order on hover', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await table();
    await within(region()).findByTestId('order-row-93');
    const planningDate = api.reference.planningDate;
    await user.click(within(region()).getByRole('button', { name: W.SHOW_THEM }));
    const first = await within(region()).findByTestId('due-1');
    await user.hover(first);
    const hint = await screen.findByText("Sat 5 Dec 2026, 6 days before the snapshot's day");
    await waitFor(() => expect(hint).toBeVisible(), { timeout: 3_000 });
    await user.unhover(first);
    await user.click(within(region()).getByRole('tab', { name: /^Next 7 days\b/ }));
    const next = api.rows().filter((r) => r.state !== 'released' && r.dueGroup === 'next_7_days');
    const firstNext = await within(region()).findByTestId(`due-${next[0].position}`);
    expect(visibleText(firstNext)).toBe(dueText(dueCell(next[0].committedShipDate, planningDate, false)));
    expect(firstNext).toHaveAttribute('data-when', 'soon');
    expect(visibleText(firstNext)).toMatch(/^(Tomorrow|In [2-7] days) · \d+ [A-Z][a-z]{2}$/);
  });
});

/** An element's text as it is drawn: without the words only a screen reader is given, spaces as one. */
function visibleText(el: Element): string {
  const copy = el.cloneNode(true) as Element;
  copy.querySelectorAll('.app-sr').forEach((n) => n.remove());
  return (copy.textContent ?? '').replace(/\s+/g, ' ').trim();
}
