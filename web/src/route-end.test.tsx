// The route's end on the board's Due now tab: after today's release, the receipt of the 117 packs and the release of
// the last orders due now, the tab says every order due now is released and gives each release's packing list, rather
// than an empty tab. A search that finds nothing keeps its own empty result, and a due group with no order keeps the
// empty tab's line. Every figure is read from the mock's answers, which hold the same under both readings of the 21st
// day.
import { configure, getConfig, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import {
  approveRelease,
  getBoard,
  getWorkspace,
  listReleases,
  newAction,
  previewReceipt,
  previewRelease,
  recordReceipt,
} from '@/api/client';
import { actionTime } from '@/api/format';
import { createQueryClient } from '@/api/hooks';
import type { BoardResponse } from '@/api/types';
import * as W from '@/api/words';
import { receiptReference } from '@/devmock/receipts';
import { mockApi } from '@/devmock/testing';
import * as D from '@/panels/board/doneWords';
import { packingListHref } from '@/routes';

const WAIT = 20_000;
const before = getConfig().asyncUtilTimeout;
beforeAll(() => configure({ asyncUtilTimeout: WAIT }));
afterAll(() => configure({ asyncUtilTimeout: before }));
vi.setConfig({ testTimeout: 90_000 });

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The judges' route to its end: today's release (step 6), the receipt of the 117 packs (step 7), the last release. */
async function walkToTheEnd() {
  const mock = mockApi();
  const today = await previewRelease({ selection: 'due_now' });
  await approveRelease(today.previewToken, newAction());
  const shipment = receiptReference().shipments.a91f55ee;
  const request = {
    shipmentId: shipment.id,
    lines: [{ partId: 'PART001', quantity: shipment.lines.PART001, expiryDate: '2028-12-31' }],
  };
  const preview = await previewReceipt(request);
  await recordReceipt({ ...request, basedOnPlanId: preview.basis.planId }, newAction());
  const rest = await previewRelease({ selection: 'due_now' });
  await approveRelease(rest.previewToken, newAction());
  return mock;
}

function showPage() {
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
}

describe("the Due now tab at the route's end", () => {
  it('says every order due now is released and gives each release its packing list, in place of an empty tab', async () => {
    const user = userEvent.setup();
    await walkToTheEnd();
    const board = (await getBoard({ tab: 'due_now' })) as BoardResponse;
    const d = board.summary.dueNow;
    expect(d.orders).toBeGreaterThan(0);
    expect(d.released.orders).toBe(d.orders);
    const standing = (await listReleases()).items
      .filter((r) => r.state === 'released')
      .sort((a, b) => a.approvedAt.localeCompare(b.approvedAt));
    expect(standing.length).toBeGreaterThan(1);
    const timeZone = (await getWorkspace()).rules.timeZone;
    showPage();
    const done = await screen.findByTestId('board-done');
    expect(screen.getByTestId('board-tab-due_now')).toHaveAttribute('aria-selected', 'true');
    expect(screen.queryByText(W.NO_ORDERS_IN_TAB)).toBeNull();
    expect(within(done).getByText(D.allReleased(d.orders))).toBeInTheDocument();
    expect(within(done).getByText(D.packFrom(d.orders, standing.length))).toBeInTheDocument();
    // One link per standing release, with its own count and time, to its packing list.
    const links = await within(done).findAllByRole('link');
    expect(links.map((a) => a.textContent)).toEqual(
      standing.map((r) => D.packingListLink(r.totals.orders, actionTime(r.approvedAt, timeZone))),
    );
    expect(links.map((a) => a.getAttribute('href'))).toEqual(
      standing.map((r) => packingListHref(r.releaseId)),
    );
    // The button leads to the Released tab, with its count.
    await user.click(within(done).getByRole('button', { name: D.seeReleased(board.tabs.released) }));
    expect(screen.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByTestId('board-tab-released')).toHaveFocus();
    expect(await screen.findByTestId('released-banner')).toBeInTheDocument();
  });

  it("keeps a search's own empty result when it finds nothing on the finished tab", async () => {
    const user = userEvent.setup();
    await walkToTheEnd();
    showPage();
    await screen.findByTestId('board-done');
    await user.type(screen.getByTestId('board-search'), 'no store is named so');
    await waitFor(() => expect(screen.getByTestId('board-find-line')).toBeInTheDocument());
    expect(screen.queryByTestId('board-done')).toBeNull();
    expect(screen.queryByText(W.NO_ORDERS_IN_TAB)).toBeNull();
  });

  it('keeps "No order is in this tab." for a due group with no order', async () => {
    const { api } = mockApi();
    // The board answers a Due now group of no order, as on a day with nothing due.
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url =
        typeof input === 'string' || input instanceof URL
          ? new URL(String(input), 'http://localhost')
          : input.url;
      const request = new Request(url, init);
      const answer = await api.handle(request);
      const at = new URL(request.url);
      if (
        request.method !== 'GET' ||
        !at.pathname.endsWith('/board') ||
        at.searchParams.get('tab') !== 'due_now'
      )
        return answer;
      const body = (await answer.json()) as BoardResponse;
      const none = { orders: 0, baskets: 0 };
      const empty = {
        ...body,
        items: [],
        page: { ...body.page, nextCursor: null },
        tabs: { ...body.tabs, due_now: 0 },
        summary: {
          ...body.summary,
          dueNow: {
            ...body.summary.dueNow,
            orders: 0,
            ready: none,
            short: none,
            no_lasting_stock: none,
            released: none,
          },
        },
      };
      return new Response(JSON.stringify(empty), {
        status: answer.status,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    showPage();
    expect(await screen.findByText(W.NO_ORDERS_IN_TAB)).toBeInTheDocument();
    expect(screen.queryByTestId('board-done')).toBeNull();
  });

  it('says it only on the Due now tab: another tab with no order keeps "No order is in this tab."', async () => {
    const user = userEvent.setup();
    const { api } = await walkToTheEnd();
    // The board answers the Next 7 days tab with no order, while every order due now is released.
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url =
        typeof input === 'string' || input instanceof URL
          ? new URL(String(input), 'http://localhost')
          : input.url;
      const request = new Request(url, init);
      const answer = await api.handle(request);
      const at = new URL(request.url);
      if (
        request.method !== 'GET' ||
        !at.pathname.endsWith('/board') ||
        at.searchParams.get('tab') !== 'next_7_days'
      )
        return answer;
      const body = (await answer.json()) as BoardResponse;
      const empty = { ...body, items: [], page: { ...body.page, nextCursor: null } };
      return new Response(JSON.stringify(empty), {
        status: answer.status,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    showPage();
    await screen.findByTestId('board-done');
    await user.click(screen.getByTestId('board-tab-next_7_days'));
    expect(await screen.findByText(W.NO_ORDERS_IN_TAB)).toBeInTheDocument();
    expect(screen.queryByTestId('board-done')).toBeNull();
  });
});
