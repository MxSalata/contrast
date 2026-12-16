import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { BoardSummary, LastDayReadingsResponse } from '@/api/types';
import { createMockApi } from '@/devmock/api';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { CHIP_TITLES, LAST_DAY_COLUMNS, LAST_DAY_TITLE, ordersAndBaskets } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** Counts the calls of each path the page makes, and lets a test answer GET /rules/last-day itself. */
function watchCalls(answer?: (mock: ReturnType<typeof createMockApi>) => Promise<Response>) {
  const calls = new Map<string, number>();
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const request =
      typeof input === 'string' || input instanceof URL
        ? new Request(new URL(String(input), 'http://localhost'), init)
        : new Request(input, init);
    const path = new URL(request.url).pathname.replace('/contrast/api/v1', '');
    calls.set(path, (calls.get(path) ?? 0) + 1);
    if (path === '/rules/last-day' && answer) return answer(createMockApi());
    return inner(input, init);
  });
  return calls;
}

async function mockReadings(): Promise<LastDayReadingsResponse> {
  return (
    await createMockApi().handle(new Request('http://localhost/contrast/api/v1/rules/last-day'))
  ).json();
}

let keys = 0;
/** A change sent to the mock as the page sends it. */
async function post(api: ReturnType<typeof createMockApi>, path: string, body: unknown) {
  const answer = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method: 'POST',
      headers: {
        'X-Contrast-Request': '1',
        'Content-Type': 'application/json',
        'Idempotency-Key': `7e1d2c3b-4a5f-4e6d-8c7b-${String(++keys).padStart(12, '0')}`,
      },
      body: JSON.stringify(body),
    }),
  );
  expect(answer.status).toBeLessThan(300);
  return answer.json();
}

/** The release of every ready order due now, previewed and approved. */
async function releaseDueNow(api: ReturnType<typeof createMockApi>) {
  const preview = await post(api, '/releases/preview', { selection: 'due_now' });
  await post(api, '/releases', { previewToken: preview.previewToken });
}

const chipButton = async () => screen.findByTestId('header-last-day-open', {}, { timeout: 20_000 });

describe("the shelf-life chip: the shelf life's last day both ways", () => {
  for (const scheme of ['light', 'dark'] as const) {
    it(`opens both readings side by side when pressed, asked for only then, in the ${scheme} theme`, async () => {
      localStorage.setItem('mantine-color-scheme-value', scheme);
      const { api } = renderPage('#/');
      const calls = watchCalls();
      const button = await chipButton();
      await waitFor(() =>
        expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', scheme),
      );
      expect(button).toHaveTextContent('Shelf life: 21 days, last day does not count');
      expect(button).toHaveAttribute('aria-expanded', 'false');
      expect(button).toHaveAccessibleDescription(CHIP_TITLES['shelf-life-too-soon']);
      // Nothing is worked out until the chip is pressed.
      expect(calls.get('/rules/last-day') ?? 0).toBe(0);
      const boardCalls = calls.get('/board') ?? 0;

      await userEvent.click(button);
      expect(button).toHaveAttribute('aria-expanded', 'true');
      const panel = await screen.findByTestId('header-last-day');
      expect(within(panel).getByRole('heading', { name: LAST_DAY_TITLE })).toBeInTheDocument();
      const table = await within(panel).findByTestId('header-last-day-table', {}, { timeout: 20_000 });
      expect(calls.get('/rules/last-day')).toBe(1);

      const want = await mockReadings();
      const [counts, tooSoon] = want.readings;
      // The columns name each reading in words; the one in force says so, not by its tint alone.
      expect(within(table).getByTestId('header-last-day-too_soon')).toHaveTextContent(
        `${LAST_DAY_COLUMNS.too_soon}In force`,
      );
      expect(within(table).getByTestId('header-last-day-counts')).toHaveTextContent(LAST_DAY_COLUMNS.counts);
      expect(within(table).getByTestId('header-last-day-counts')).not.toHaveTextContent('In force');
      for (const [row, label] of [
        ['ready', 'Ready'],
        ['short', 'Short'],
        ['noLastingStock', 'Stock expires too soon'],
      ] as const) {
        const cells = within(within(table).getByTestId(`header-last-day-row-${row}`)).getAllByRole('cell');
        expect(within(table).getByTestId(`header-last-day-row-${row}`)).toHaveTextContent(label);
        expect(cells.map((c) => c.textContent)).toEqual([
          ordersAndBaskets(counts[row].orders, counts[row].baskets),
          ordersAndBaskets(tooSoon[row].orders, tooSoon[row].baskets),
        ]);
      }
      // The two readings differ on these data: otherwise the panel would show nothing worth a press.
      expect(counts.ready.orders).not.toBe(tooSoon.ready.orders);
      expect(
        counts.ready.orders + counts.short.orders + counts.noLastingStock.orders + counts.released.orders,
      ).toBe(
        tooSoon.ready.orders + tooSoon.short.orders + tooSoon.noLastingStock.orders + tooSoon.released.orders,
      );
      // The gingerbread lot and the other lots on the last day, each ingredient's next lot under each reading.
      expect(want.lotsOnTheLastDay.length).toBeGreaterThan(0);
      for (const lot of want.lotsOnTheLastDay) {
        const row = within(table).getByTestId(`header-last-day-lot-${lot.partId}`);
        expect(row).toHaveTextContent(`Next lot of ${lot.partName}`);
        expect(
          within(row)
            .getAllByRole('cell')
            .map((c) => c.textContent),
        ).toEqual([lot.nextLot.counts?.slice(0, 8), lot.nextLot.too_soon?.slice(0, 8)]);
        expect(lot.nextLot.counts).toBe(lot.lotId);
        expect(lot.nextLot.too_soon).not.toBe(lot.lotId);
      }
      expect(within(table).getByTestId('header-last-day-lot-PART004')).toHaveTextContent(
        'Next lot of Gingerbread Cookies (10 ct)',
      );
      expect(within(panel).getByTestId('header-last-day-lots')).toHaveTextContent(
        want.lotsOnTheLastDay.map((l) => l.lotId.slice(0, 8)).join(', '),
      );
      expect(within(panel).getByTestId('header-last-day-setting')).toHaveTextContent(
        'This workspace: last day does not count. The start chooses with CONTRAST_SHELF_LIFE_LAST_DAY=counts or too_soon.',
      );
      // Looking records nothing and asks the board for nothing.
      expect(calls.get('/board') ?? 0).toBe(boardCalls);
      expect(await axeViolations(panel)).toEqual([]);
      expect(api.reference.shelfLifeDays).toBe(want.shelfLifeDays);

      // Escape closes it, and the focus stays on the chip.
      await userEvent.keyboard('{Escape}');
      await waitFor(() => expect(screen.queryByTestId('header-last-day')).toBeNull());
      expect(button).toHaveAttribute('aria-expanded', 'false');
    }, 60_000);
  }

  it('marks the other column as the one in force when the workspace counts the last day', async () => {
    renderPage('#/');
    watchCalls(async () => {
      const body = await mockReadings();
      body.shelfLifeLastDay = 'counts';
      body.readings = body.readings.map((r) => ({ ...r, inForce: r.shelfLifeLastDay === 'counts' }));
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    await userEvent.click(await chipButton());
    const table = await screen.findByTestId('header-last-day-table', {}, { timeout: 20_000 });
    expect(within(table).getByTestId('header-last-day-counts')).toHaveTextContent('In force');
    expect(within(table).getByTestId('header-last-day-too_soon')).not.toHaveTextContent('In force');
    expect(screen.getByTestId('header-last-day-setting')).toHaveTextContent(
      'This workspace: last day counts. The start chooses with CONTRAST_SHELF_LIFE_LAST_DAY=counts or too_soon.',
    );
  }, 60_000);

  it("asks again on each opening, so after a release the reading in force holds the board's figures", async () => {
    const { api } = renderPage('#/');
    const calls = watchCalls();
    const button = await chipButton();
    const summary = async (): Promise<BoardSummary> =>
      (await (await api.handle(new Request('http://localhost/contrast/api/v1/board'))).json()).summary;
    /** Opens the panel and holds its column in force, row by row, against GET /board's counts now. */
    const openAndCompare = async () => {
      const board = await summary();
      await userEvent.click(button);
      const table = await screen.findByTestId('header-last-day-table', {}, { timeout: 20_000 });
      // The development workspace's last day is too soon: that column, the second, is the one in force.
      expect(within(table).getByTestId('header-last-day-too_soon')).toHaveTextContent('In force');
      for (const [row, state] of [
        ['ready', 'ready'],
        ['short', 'short'],
        ['noLastingStock', 'no_lasting_stock'],
      ] as const)
        await waitFor(() =>
          expect(
            within(within(table).getByTestId(`header-last-day-row-${row}`)).getAllByRole('cell')[1],
          ).toHaveTextContent(ordersAndBaskets(board.byState[state].orders, board.byState[state].baskets)),
        );
      await userEvent.keyboard('{Escape}');
      await waitFor(() => expect(screen.queryByTestId('header-last-day')).toBeNull());
      return board;
    };

    const first = await openAndCompare();
    await releaseDueNow(api);
    // The release moves the ready orders, so a panel that kept its first answer would show figures the board no longer has.
    expect((await summary()).byState.ready.orders).not.toBe(first.byState.ready.orders);
    await openAndCompare();
    expect(calls.get('/rules/last-day')).toBe(2);
  }, 60_000);

  for (const scheme of ['light', 'dark'] as const) {
    it(`adds up after a release: a Released row, the same under both readings, makes each column the open orders, in the ${scheme} theme`, async () => {
      localStorage.setItem('mantine-color-scheme-value', scheme);
      const { api } = renderPage('#/');
      const button = await chipButton();
      const board = async (): Promise<BoardSummary> =>
        (await (await api.handle(new Request('http://localhost/contrast/api/v1/board'))).json()).summary;
      const readings = async (): Promise<LastDayReadingsResponse> =>
        (await api.handle(new Request('http://localhost/contrast/api/v1/rules/last-day'))).json();
      /** Each column's orders, row by row, as the panel shows them. */
      const columnOrders = (table: HTMLElement, rows: string[]) =>
        [0, 1].map((col) =>
          rows.map((row) => {
            const cells = within(within(table).getByTestId(`header-last-day-row-${row}`)).getAllByRole(
              'cell',
            );
            return Number(cells[col].textContent!.match(/^([\d,]+) order/)![1].replace(/,/g, ''));
          }),
        );

      // Before any release there is nothing released, and no row says so.
      await userEvent.click(button);
      let table = await screen.findByTestId('header-last-day-table', {}, { timeout: 20_000 });
      expect(within(table).queryByTestId('header-last-day-row-released')).toBeNull();
      const before = await readings();
      for (const [col, orders] of columnOrders(table, ['ready', 'short', 'noLastingStock']).entries())
        expect(orders.reduce((a, b) => a + b, 0)).toBe(before.readings[col].openOrders);
      await userEvent.keyboard('{Escape}');
      await waitFor(() => expect(screen.queryByTestId('header-last-day')).toBeNull());

      await releaseDueNow(api);
      const released = (await board()).byState.released;
      expect(released.orders).toBeGreaterThan(0);
      await userEvent.click(button);
      table = await screen.findByTestId('header-last-day-table', {}, { timeout: 20_000 });
      const row = await within(table).findByTestId('header-last-day-row-released', {}, { timeout: 20_000 });
      expect(within(row).getByRole('rowheader')).toHaveTextContent('Released');
      // The released orders are the board's, the same in both columns.
      expect(
        within(row)
          .getAllByRole('cell')
          .map((c) => c.textContent),
      ).toEqual([
        ordersAndBaskets(released.orders, released.baskets),
        ordersAndBaskets(released.orders, released.baskets),
      ]);
      // Each column now adds up to the open orders, read from the answer and never typed here.
      const after = await readings();
      for (const [col, orders] of columnOrders(table, [
        'ready',
        'short',
        'noLastingStock',
        'released',
      ]).entries())
        expect(orders.reduce((a, b) => a + b, 0)).toBe(after.readings[col].openOrders);
      expect(await axeViolations(screen.getByTestId('header-last-day'))).toEqual([]);
      await userEvent.keyboard('{Escape}');
      await waitFor(() => expect(screen.queryByTestId('header-last-day')).toBeNull());
    }, 60_000);
  }

  it('says so when both readings cannot be worked out, and tries again on a press', async () => {
    renderPage('#/');
    let fail = true;
    const calls = watchCalls(async (mock) =>
      fail
        ? new Response(JSON.stringify({ code: 'server_error', message: 'The engine failed.' }), {
            status: 500,
            headers: { 'Content-Type': 'application/json' },
          })
        : mock.handle(new Request('http://localhost/contrast/api/v1/rules/last-day')),
    );
    await userEvent.click(await chipButton());
    const alert = await screen.findByTestId('header-last-day-error', {}, { timeout: 20_000 });
    expect(alert).toHaveTextContent('Both readings could not be worked out.');
    fail = false;
    await userEvent.click(within(alert).getByRole('button', { name: 'Try again' }));
    expect(await screen.findByTestId('header-last-day-table', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(calls.get('/rules/last-day')).toBe(2);
  }, 60_000);
});
