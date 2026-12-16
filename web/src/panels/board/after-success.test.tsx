// The board after a success: the headline once nothing due now is blocked, calm and with the shortages left for later
// dates counted; at the route's end, that today's release is done and the decisions for later dates stay open; and the
// box of the orders due now, which leads with what was released. Figures on the page are read from the mock's answers;
// the words are held under both readings of the 21st day.
import { render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import {
  approveRelease,
  getBoard,
  listShortages,
  newAction,
  previewReceipt,
  previewRelease,
  recordReceipt,
} from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { BoardResponse, ShortageList } from '@/api/types';
import * as W from '@/api/words';
import type { MockOptions } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import { mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const A91 = receiptReference().shipments.a91f55ee.id;

describe('the calm headline, in words', () => {
  const after = { ready: 3, open: 3, short: 0, noLastingStock: 0, released: 94 };
  it('counts the shortages left for later dates once nothing due now is blocked, under either reading', () => {
    // As the 21st day counts: the receipt opens a shortage of dark chocolate Santas beside the candy canes'.
    expect(W.dueNowCalmLine({ ...after, laterShortages: 2, laterDecisions: 2 })).toEqual({
      head: 'Due now: 94 of 97 orders released, 3 ready to release, none blocked.',
      tail: '2 shortages are for later dates.',
    });
    // As the 21st day is too soon: the candy canes' alone.
    expect(W.dueNowCalmLine({ ...after, laterShortages: 1, laterDecisions: 1 })).toEqual({
      head: 'Due now: 94 of 97 orders released, 3 ready to release, none blocked.',
      tail: '1 shortage is for later dates.',
    });
    // Before any release, with every order due now ready.
    expect(
      W.dueNowCalmLine({
        ready: 97,
        open: 97,
        short: 0,
        noLastingStock: 0,
        released: 0,
        laterShortages: 2,
        laterDecisions: 0,
      }),
    ).toEqual({
      head: 'Due now: 97 of 97 orders ready to pack, none blocked.',
      tail: '2 shortages are for later dates.',
    });
  });

  it("says at the route's end that today's release is done and how many decisions for later dates stay open", () => {
    const end = { ready: 0, open: 0, short: 0, noLastingStock: 0, released: 97 };
    expect(W.dueNowCalmLine({ ...end, laterShortages: 2, laterDecisions: 2 })).toEqual({
      head: 'Due now: 97 of 97 orders released.',
      tail: "Today's release is done; 2 decisions for later dates stay open.",
    });
    expect(W.dueNowCalmLine({ ...end, laterShortages: 1, laterDecisions: 1 })).toEqual({
      head: 'Due now: 97 of 97 orders released.',
      tail: "Today's release is done; 1 decision for later dates stays open.",
    });
    // Every later shortage decided: no decision is said to stay open.
    expect(W.dueNowCalmLine({ ...end, laterShortages: 1, laterDecisions: 0 })).toEqual({
      head: 'Due now: 97 of 97 orders released, none blocked.',
      tail: '1 shortage is for later dates.',
    });
  });

  it('leaves the plain line where an order due now is blocked or no shortage is open', () => {
    expect(
      W.dueNowCalmLine({ ...after, short: 3, ready: 0, laterShortages: 1, laterDecisions: 1 }),
    ).toBeNull();
    expect(
      W.dueNowCalmLine({ ...after, noLastingStock: 1, laterShortages: 1, laterDecisions: 1 }),
    ).toBeNull();
    expect(W.dueNowCalmLine({ ...after, laterShortages: 0, laterDecisions: 0 })).toBeNull();
    expect(
      W.dueNowCalmLine({
        ready: 0,
        open: 0,
        short: 0,
        noLastingStock: 0,
        released: 0,
        laterShortages: 1,
        laterDecisions: 1,
      }),
    ).toBeNull();
  });
});

/** The mock after today's release (the guide's step 6) and the receipt of the 117 packs (step 7). */
async function afterReceipt(options: MockOptions = {}) {
  const mock = mockApi({ startReleased: true, startState: 'decided', ...options });
  const request = {
    shipmentId: A91,
    lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
  };
  const preview = await previewReceipt(request);
  await recordReceipt({ ...request, basedOnPlanId: preview.basis.planId }, newAction());
  return { ...mock, planBefore: preview.basis.planId };
}

/** The last orders due now released, as the guide's step 7 ends. */
async function releaseTheRest() {
  const preview = await previewRelease({ selection: 'due_now' });
  await approveRelease(preview.previewToken, newAction());
}

function showPage() {
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
}

async function answers(): Promise<{ board: BoardResponse; shortages: ShortageList }> {
  const board = (await getBoard({ tab: 'due_now' })) as BoardResponse;
  return { board, shortages: await listShortages() };
}

const headline = () => within(screen.getByTestId('headline')).getByTestId('board-due-now');

describe('the board after a success', () => {
  it('says calmly after the receipt that nothing due now is blocked, and counts the shortages for later dates', async () => {
    await afterReceipt();
    const { board, shortages } = await answers();
    const d = board.summary.dueNow;
    const open = shortages.items.filter((s) => s.state !== 'resolved');
    expect(d.short.orders + d.no_lasting_stock.orders).toBe(0);
    expect(open.length).toBeGreaterThan(0);
    showPage();
    await waitFor(() => expect(headline()).toHaveAttribute('data-calm'), { timeout: WAIT });
    expect(headline()).toHaveTextContent(
      `Due now: ${d.released.orders} of ${d.orders} orders released, ${d.ready.orders} ready to release, none blocked. ` +
        `${open.length} ${open.length === 1 ? 'shortage is' : 'shortages are'} for later dates.`,
    );
    // No warning: the headline's short orders and their icon are not drawn.
    expect(headline().querySelector('.headline-short')).toBeNull();
    expect(headline().querySelector('svg')).toBeNull();
    expect(within(headline()).getByTestId('board-due-now-later')).toHaveClass('board-due-now-later');
    // The box of the orders due now leads with the released ones, then what is ready to release.
    const box = screen.getByTestId('due-card-due_now');
    expect(within(box).getByTestId('due-card-due_now-headline')).toHaveTextContent(
      `${d.released.orders} released`,
    );
    expect(box.querySelector('.board-card-states')!.textContent).toBe(
      `${d.ready.orders} ready · ${d.ready.baskets} open baskets`,
    );
  }, 60_000);

  it("says at the route's end that today's release is done, with the decisions for later dates that stay open", async () => {
    await afterReceipt();
    await releaseTheRest();
    const { board, shortages } = await answers();
    const d = board.summary.dueNow;
    expect(d.released.orders).toBe(d.orders);
    const decisions = shortages.items.filter((s) => s.state === 'decision_required').length;
    expect(decisions).toBeGreaterThan(0);
    showPage();
    await waitFor(() => expect(headline()).toHaveAttribute('data-calm'), { timeout: WAIT });
    expect(headline()).toHaveTextContent(
      `Due now: ${d.orders} of ${d.orders} orders released. Today's release is done; ` +
        `${decisions} ${decisions === 1 ? 'decision for later dates stays' : 'decisions for later dates stay'} open.`,
    );
    const box = screen.getByTestId('due-card-due_now');
    expect(within(box).getByTestId('due-card-due_now-headline')).toHaveTextContent(`${d.orders} released`);
    expect(box.querySelector('.board-card-states')!.textContent).toBe(W.CARD_NONE_LEFT);
  }, 60_000);

  it('keeps the plain line while the shortage list it would count is of an earlier plan', async () => {
    const { api, planBefore } = await afterReceipt();
    const { board } = await answers();
    const d = board.summary.dueNow;
    expect(planBefore).not.toBe(board.context.planId);
    // The board answers on the plan after the receipt; the shortage list answers as the plan before it did.
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url =
        typeof input === 'string' || input instanceof URL
          ? new URL(String(input), 'http://localhost')
          : input.url;
      const request = new Request(url, init);
      const answer = await api.handle(request);
      if (request.method !== 'GET' || !new URL(request.url).pathname.endsWith('/shortages')) return answer;
      const list = (await answer.json()) as ShortageList;
      return new Response(JSON.stringify({ ...list, context: { ...list.context, planId: planBefore } }), {
        status: answer.status,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    showPage();
    await screen.findAllByTestId(/^shortage-line-/, {}, { timeout: WAIT });
    await waitFor(
      () =>
        expect(headline()).toHaveTextContent(
          W.dueNowLine({
            ready: d.ready.orders,
            open: d.orders - d.released.orders,
            short: d.short.orders,
            noLastingStock: d.no_lasting_stock.orders,
            released: d.released.orders,
          }),
        ),
      { timeout: WAIT },
    );
    expect(headline()).not.toHaveAttribute('data-calm');
  }, 60_000);

  it('keeps the plain line, with its warning, while an order due now is short', async () => {
    mockApi({ startReleased: true });
    const { board } = await answers();
    const d = board.summary.dueNow;
    expect(d.short.orders).toBeGreaterThan(0);
    showPage();
    await waitFor(() => expect(headline()).toHaveTextContent(`${d.short.orders} short`), { timeout: WAIT });
    expect(headline()).not.toHaveAttribute('data-calm');
    expect(headline()).toHaveTextContent(
      W.dueNowLine({
        ready: d.ready.orders,
        open: d.orders - d.released.orders,
        short: d.short.orders,
        noLastingStock: d.no_lasting_stock.orders,
        released: d.released.orders,
      }),
    );
    expect(headline().querySelector('.headline-short svg')).not.toBeNull();
    // The box leads with the released orders and says the short ones are still short, never "0 of 3 ready".
    const box = screen.getByTestId('due-card-due_now');
    expect(within(box).getByTestId('due-card-due_now-headline')).toHaveTextContent(
      `${d.released.orders} released`,
    );
    expect(within(box).getByTestId('due-card-due_now-headline')).not.toHaveTextContent(/ of /);
    expect(box.querySelector('.board-card-states')!.textContent).toBe(
      `${d.short.orders} still short · ${d.short.baskets} open baskets`,
    );
  }, 60_000);
});
