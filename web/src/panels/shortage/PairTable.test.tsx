import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getShortage } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { PacksAt, PacksStep, ShortageDetail, ShortagePacks } from '@/api/types';
import * as W from '@/api/words';
import fixture from '@/devmock/packs.json';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { FixBlock } from './FixBlock';
import { packsKey, stepAt } from './packs';
import counted from './packs-counts.json';
import { madeShortOf } from './packsPair';
import * as R from './packsWords';
import { pairCaption, pairMadeShort, pairRow } from './pairWords';
import * as P from './words';

const episode = 'se-1-PART001-1';
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const MARKED = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';
const CANES = 'Candy Canes (12 ct)';
const WAIT = { timeout: 5_000 };
type Shipment = { packs: ShortagePacks['packs']; order: ShortagePacks['order']; at: PacksAt[] };
const late = (fixture.shipments as unknown as Shipment[]).find((s) => s.packs.shipmentId === LATE)!;
const other = counted as unknown as Shipment;

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

/** The shortage view's block on the mock, as the control's own tests draw it, with the board's rows in place. */
async function show(prime?: (client: QueryClient, detail: ShortageDetail) => Promise<void> | void) {
  const mock = mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  await prime?.(client, detail);
  renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  await screen.findByTestId('packs-fewest', {}, WAIT);
  return { ...mock, detail };
}

/** The answers of a start that counts the shelf life's last day, in place of the mock's. */
const primeCounts = (client: QueryClient, detail: ShortageDetail) => {
  const answer = (n: number | null): ShortagePacks => ({
    context: detail.context,
    packs: other.packs,
    order: n === null ? other.order : null,
    at: other.at.find((a) => a.quantity === (n ?? other.order!.fewest))!,
  });
  client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), answer(null));
  for (const n of [120, 121, 440])
    client.setQueryData(packsKey(episode, detail.context.planId, LATE, null, n), answer(n));
};

const slider = () => screen.getByTestId('packs-range');
const table = () => within(screen.getByTestId('packs-pair')).getByRole('table');
const cells = () =>
  within(table())
    .getAllByRole('row')
    .map((r) => [...r.querySelectorAll('th, td')].map((c) => c.textContent));
/** What the line under the table should say, from the answer's orders at the first loss. */
const lineOf = (s: Shipment, another: boolean) => {
  const first = s.packs.firstLoss!;
  const short = madeShortOf(s.at.find((a) => a.quantity === first)!)!;
  return pairMadeShort({
    first,
    partName: CANES,
    store: short.order.customerName,
    another,
    position: short.order.position,
    committed: short.order.committedShipDate,
    lacks: R.rowLacks(short.order.shortOf),
    more: short.more,
  });
};

describe('119 and 120 packs side by side', () => {
  it.each([
    ['the last day too soon', late, undefined],
    ['the last day counted', other, primeCounts],
  ] as const)("sets the answer's last safe quantity beside its first loss (%s)", async (_, s, prime) => {
    await show(prime);
    const first = s.packs.firstLoss!;
    const caption = pairCaption({
      safe: first - 1,
      first,
      shipment: 'the late 440',
      lost: stepAt(s.packs.steps as PacksStep[], first)!.ordersLost,
      partName: CANES,
    });
    expect(caption).toBe('The first 119 of the late 440 cost no ready order; the 120th costs one.');
    const t = screen.getByRole('table', { name: caption });
    expect(
      within(t)
        .getAllByRole('columnheader')
        .map((h) => h.textContent),
    ).toEqual([P.PACKS_GAINED, P.PACKS_LOST, P.PACKS_NET]);
    expect(
      within(t)
        .getAllByRole('rowheader')
        .map((h) => h.textContent),
    ).toEqual([pairRow(first - 1, CANES), pairRow(first, CANES)]);
    expect(
      within(t)
        .getAllByRole('rowheader')
        .map((h) => h.textContent),
    ).toEqual(['119 packs', '120 packs']);
    // The corner names nothing, so nothing is read for it as a heading.
    const corner = t.querySelector('thead tr')!.firstElementChild!;
    expect(corner.tagName).toBe('TD');
    expect(corner.textContent).toBe('');
    // Each figure is the answer's at its quantity, written as the tiles write it.
    const figures = (q: number) => {
      const step = stepAt(s.packs.steps as PacksStep[], q)!;
      return [P.packsFigure(step.ordersGained), R.lostFigure(step.ordersLost), P.packsFigure(step.netOrders)];
    };
    expect(cells().slice(1)).toEqual([
      [pairRow(first - 1, CANES), ...figures(first - 1)],
      [pairRow(first, CANES), ...figures(first)],
    ]);
    // The short figure carries the warning mark, hidden from a reader of words, and the short state's colour.
    const lossCell = within(screen.getByTestId(`packs-pair-${first}`)).getAllByRole('cell')[1];
    expect(lossCell).toHaveAttribute('data-state', 'short');
    expect(lossCell.querySelector('svg')).toHaveAttribute('aria-hidden', 'true');
    expect(
      within(screen.getByTestId(`packs-pair-${first - 1}`))
        .getAllByRole('cell')[1]
        .querySelector('svg'),
    ).toBeNull();
    // Nothing in the table takes the focus.
    expect(t.querySelectorAll('button, a, input, [tabindex]')).toHaveLength(0);
  });

  it('names the order the first loss makes short, read for that quantity', async () => {
    await show();
    const line = await screen.findByTestId('packs-pair-short', {}, WAIT);
    expect(line).toHaveTextContent(lineOf(late, false));
    const at = late.at.find((a) => a.quantity === late.packs.firstLoss)!;
    expect(line).toHaveTextContent(`${at.lost.orders[0].customerName}, queue ${at.lost.orders[0].position}`);
    expect(line).toHaveTextContent(
      /^Order made short at 120 packs: Evergreen Grocers, queue 287, due Sun 27 Dec, lacks gingerbread cookies\.$/,
    );
    // The table and its line under the control's figures pass the same checks as the rest of the control.
    expect(await axeViolations(screen.getByTestId('packs'))).toEqual([]);
  });

  it('says another order of the store the control names is another one, under the other reading', async () => {
    await show(primeCounts);
    const line = await screen.findByTestId('packs-pair-short', {}, WAIT);
    // The answer's order made short at 120 is of the store marked on the board, Lakeview Supermarket, queue 93.
    expect(other.order!.customerName).toBe('Lakeview Supermarket');
    expect(line).toHaveTextContent(lineOf(other, true));
    expect(line).toHaveTextContent(
      /^Order made short at 120 packs: another Lakeview Supermarket order, queue 381, /,
    );
  });

  it('draws the line only where the control makes no ready order short, and changes no figure as it moves', async () => {
    const user = userEvent.setup();
    await show();
    await screen.findByTestId('packs-pair-short', {}, WAIT);
    const before = cells();
    const caption = table().querySelector('caption')!.textContent;
    for (const n of [8, 122, 119]) {
      fireEvent.change(slider(), { target: { value: String(n) } });
      expect(screen.getByTestId('packs-pair-short')).toBeVisible();
      expect(cells()).toEqual(before);
    }
    for (const n of [120, 121, 440]) {
      fireEvent.change(slider(), { target: { value: String(n) } });
      expect(screen.queryByTestId('packs-pair-short')).not.toBeInTheDocument();
      expect(cells()).toEqual(before);
      expect(table().querySelector('caption')!.textContent).toBe(caption);
    }
    // At 120 the control's own rows name the order, with why.
    fireEvent.change(slider(), { target: { value: '120' } });
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    expect(rows).toHaveTextContent(late.at.find((a) => a.quantity === 120)!.lost.orders[0].customerName);
    await user.click(screen.getByTestId('packs-stop-safe'));
    expect(await screen.findByTestId('packs-pair-short', {}, WAIT)).toBeVisible();
    expect(cells()).toEqual(before);
  });

  it('keeps the line empty while its order is read, and says when it could not be, with Try again', async () => {
    const user = userEvent.setup();
    let fail = true;
    let hold: (() => void) | null = null;
    const asked: string[] = [];
    await show(() => {
      const mock = globalThis.fetch;
      vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
        const url = new URL(String(input instanceof Request ? input.url : input), 'http://localhost');
        if (url.pathname.endsWith('/packs') && url.searchParams.get('quantity') === '120') {
          asked.push(url.search);
          // The first read waits until the test lets it go, then fails; the next is answered.
          if (fail) {
            fail = false;
            await new Promise<void>((done) => (hold = done));
            return new Response(
              JSON.stringify({
                code: 'not_found',
                message: 'Not found.',
                correlationId: 'c-0000000000000000000000ac',
              }),
              { status: 404, headers: { 'Content-Type': 'application/json' } },
            );
          }
        }
        return mock(input, init);
      });
    });
    await waitFor(() => expect(asked).toHaveLength(1), WAIT);
    // While it is read: the table is whole, the line's place is kept, empty.
    expect(table()).toBeInTheDocument();
    expect(screen.getByTestId('packs-pair').querySelector('.pk-pair-line')).toBeEmptyDOMElement();
    await act(async () => hold!());
    const notRead = await screen.findByTestId('packs-pair-not-read', {}, WAIT);
    expect(notRead).toHaveTextContent(`${P.PACKS_ROWS_NOT_READ}${W.TRY_AGAIN}`);
    await user.click(within(notRead).getByRole('button', { name: W.TRY_AGAIN }));
    expect(await screen.findByTestId('packs-pair-short', {}, WAIT)).toHaveTextContent(lineOf(late, false));
    expect(asked).toHaveLength(2);
    expect(screen.queryByTestId('packs-pair-not-read')).not.toBeInTheDocument();
  });

  it('draws nothing and reads nothing for a shipment no quantity of which costs a ready order', async () => {
    const user = userEvent.setup();
    const { calls, detail } = await show();
    const today = detail.evidence.inbound.find((s) => s.shipmentId === TODAY)!;
    await user.click(screen.getByRole('button', { name: P.shipmentChip(today, detail) }));
    await waitFor(() => expect(slider()).toHaveAttribute('max', '117'), WAIT);
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(screen.queryByTestId('packs-pair')).not.toBeInTheDocument();
    // The packs control draws no table; the view's own table that compares the deliveries stands outside it.
    expect(screen.getByTestId('packs').querySelector('table')).toBeNull();
    expect(screen.queryAllByRole('table').filter((t) => t.closest('[data-testid="packs"]'))).toEqual([]);
    const reads = calls.filter((c) => new URL(c.url).pathname.endsWith('/packs'));
    expect(reads.filter((c) => new URL(c.url).searchParams.get('shipmentId') === TODAY)).toHaveLength(1);
    expect(
      reads.filter(
        (c) =>
          new URL(c.url).searchParams.get('shipmentId') === TODAY &&
          new URL(c.url).searchParams.has('quantity'),
      ),
    ).toEqual([]);
  });
});
