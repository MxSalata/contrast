// The last release of the route, made on the page: once every order due now is released, the board stays on the tab
// the reader had, under the headline that says so, rather than moving to the Released tab; the release before it still
// opens the Released tab with its banner. Nothing draws a ring round the headline, and the focus stays on a control.
import { configure, getConfig, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import {
  approveRelease,
  getBoard,
  newAction,
  previewReceipt,
  previewRelease,
  recordReceipt,
} from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { BoardResponse } from '@/api/types';
import { receiptReference } from '@/devmock/receipts';
import { mockApi } from '@/devmock/testing';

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

/** Today's release (step 6) and the receipt of the 117 packs (step 7), made through the mock's API. */
async function walkToTheLastRelease() {
  mockApi();
  const today = await previewRelease({ selection: 'due_now' });
  await approveRelease(today.previewToken, newAction());
  const shipment = receiptReference().shipments.a91f55ee;
  const request = {
    shipmentId: shipment.id,
    lines: [{ partId: 'PART001', quantity: shipment.lines.PART001, expiryDate: '2028-12-31' }],
  };
  const preview = await previewReceipt(request);
  await recordReceipt({ ...request, basedOnPlanId: preview.basis.planId }, newAction());
}

function showPage() {
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
}

const region = (name: string) => screen.getByRole('region', { name });

async function releaseToday(user: ReturnType<typeof userEvent.setup>) {
  const review = await within(region('Release')).findByRole('button', { name: /^Review today's release/ });
  await user.click(review);
  const dialog = await screen.findByRole('dialog', { name: 'Release review' });
  await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
}

describe('the last release made on the page', () => {
  it('keeps the tab the reader had, under the headline that says every order due now is released', async () => {
    await walkToTheLastRelease();
    const ready = (await getBoard({ tab: 'due_now' })) as BoardResponse;
    const d = ready.summary.dueNow;
    expect(ready.summary.todaysRelease.orders).toBe(d.orders - d.released.orders);
    const user = userEvent.setup();
    showPage();
    const dueTab = await screen.findByTestId('board-tab-due_now');
    expect(dueTab).toHaveAttribute('aria-selected', 'true');
    await releaseToday(user);
    await waitFor(() =>
      expect(screen.getByTestId('board-due-now')).toHaveTextContent(
        `Due now: ${d.orders} of ${d.orders} orders released.`,
      ),
    );
    // The board's answer after the release is in: the tab is the one the reader had, and the Due now tab says every
    // order due now is released.
    await screen.findByTestId('board-done');
    await new Promise((done) => setTimeout(done, 500));
    expect(screen.getByTestId('board-tab-due_now')).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'false');
    expect(screen.queryByTestId('released-banner')).toBeNull();
    // Nothing focuses the headline or marks it; the focus is on a control.
    const headline = screen.getByTestId('headline');
    expect(headline.contains(document.activeElement)).toBe(false);
    expect(headline).not.toHaveAttribute('data-headline-marked');
    expect(document.activeElement?.matches('button, a[href]')).toBe(true);
  });

  it('keeps the Next 7 days tab where the reader had it', async () => {
    await walkToTheLastRelease();
    const user = userEvent.setup();
    showPage();
    await user.click(await screen.findByTestId('board-tab-next_7_days'));
    expect(screen.getByTestId('board-tab-next_7_days')).toHaveAttribute('aria-selected', 'true');
    await releaseToday(user);
    await waitFor(() =>
      expect(screen.getByTestId('board-due-now')).toHaveTextContent(
        /^Due now: (\d+) of \1 orders released\./,
      ),
    );
    await new Promise((done) => setTimeout(done, 500));
    expect(screen.getByTestId('board-tab-next_7_days')).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'false');
  });

  it('opens the Released tab after a release that leaves an order due now open', async () => {
    mockApi();
    const user = userEvent.setup();
    showPage();
    expect(await screen.findByTestId('board-tab-due_now')).toHaveAttribute('aria-selected', 'true');
    await releaseToday(user);
    await waitFor(() =>
      expect(screen.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'true'),
    );
    expect(await screen.findByTestId('released-banner')).toBeInTheDocument();
  });
});
