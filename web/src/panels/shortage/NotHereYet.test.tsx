import { QueryClientProvider } from '@tanstack/react-query';
import { act, cleanup, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getShortage, getShortagePacks, getWorkspace } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import * as A from './afterWords';
import { DecisionArea } from './DecisionArea';
import * as D from './dockWords';
import { pressReviewWhenDrawn, shortDueNow, supplierMessage } from './NotHereYet';

const EPISODE = 'se-1-PART001-1';

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
  vi.useRealTimers();
  document.body.innerHTML = '';
});

/** A clipboard that takes the text. */
function clipboard() {
  const writeText = vi.fn(async (_text: string) => {});
  Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true });
  return writeText;
}

/** The decision area on the mock's shortage, decided as "Ask the dock", with the workspace read as the header reads it. */
async function decided(change?: (d: ShortageDetail) => ShortageDetail) {
  const d0 = await getShortage(EPISODE);
  const d = change ? change(d0) : d0;
  const info = await getWorkspace();
  const client = createQueryClient();
  client.setQueryData(keys.info, info);
  renderUi(
    <QueryClientProvider client={client}>
      <main>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} onRecordShipment={() => {}} />
      </main>
    </QueryClientProvider>,
  );
  return { d, info };
}

describe('"Not here yet" after the dock is asked', () => {
  it('stands beside the receipt and the dock message, shut, and opens what can be done now with nothing sent', async () => {
    const api = mockApi({ startState: 'decided' });
    clipboard();
    const { d, info } = await decided();
    expect(d.shortage.state).toBe('action_outstanding');
    const row = screen.getByTestId('after-row');
    const toggle = within(row).getByRole('button', { name: A.NOT_HERE_YET });
    expect(within(row).getByTestId('next-step')).toBeInTheDocument();
    expect(within(row).getByTestId('dock-brief-copy')).toHaveTextContent(D.copyFor('ask_dock'));
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('not-here-panel')).toBeNull();
    // It is a second way forward, never a second solid button.
    expect(toggle).toHaveAttribute('data-variant', 'default');
    const posts = () => api.calls.filter((c) => c.method === 'POST').length;
    const before = posts();
    await userEvent.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    // Open, it is drawn as pressed, still never a solid button.
    expect(toggle).toHaveAttribute('data-variant', 'light');
    const panel = screen.getByTestId('not-here-panel');
    expect(toggle).toHaveAttribute('aria-controls', panel.id);
    expect(row).not.toContainElement(panel);
    expect(within(panel).getByRole('heading', { name: A.NOT_HERE_HEADING })).toBeInTheDocument();
    expect(within(panel).getByTestId('not-here-intro')).toHaveTextContent(
      'What you can do now. Opening this recorded nothing, and Contrast contacts nobody.',
    );

    // Today's release, with the board's own count.
    const board = await getBoard({ tab: 'due_now', limit: 50 });
    const orders = board.summary.todaysRelease.orders;
    expect(orders).toBeGreaterThan(0);
    const review = await within(panel).findByTestId('not-here-release-review');
    expect(review).toHaveTextContent(`Review today's release (${orders} orders)`);
    expect(review).toHaveAttribute('href', '#/');

    // The supplier's message: the chase option's shipment, with its packs answer's figures.
    const chase = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'chase_supplier')!;
    const ship = d.evidence.inbound.find((s) => s.shipmentId === chase.shipmentId)!;
    const packs = await getShortagePacks(EPISODE, {
      shipmentId: ship.shipmentId,
      orderId: info.startOrderId ?? null,
    });
    const wanted = supplierMessage(
      d,
      info.rules,
      packs.packs.steps,
      packs.packs.firstLoss,
      packs.packs.fullQuantity,
    )!;
    const supplier = await within(panel).findByTestId('not-here-supplier');
    expect(supplier).toHaveTextContent(
      `Ask ${ship.supplierName} about the late 440 packs: when they come, and how many would help now.`,
    );
    expect(wanted).toContain('If part of it can come sooner:');
    const writeText = vi.mocked(navigator.clipboard.writeText);
    await userEvent.click(within(supplier).getByRole('button', { name: D.copyFor('chase_supplier') }));
    await waitFor(() => expect(writeText).toHaveBeenLastCalledWith(wanted));
    expect(within(supplier).getByTestId('not-here-supplier-message-status')).toHaveTextContent(D.COPIED);
    expect(within(supplier).getByRole('textbox', { name: D.MESSAGE_LABEL })).toHaveValue(wanted);

    // The note for customer service: the orders due now that stay short, by store and queue place.
    const service = within(panel).getByTestId('not-here-service');
    const { overdue, today } = d.shortage.figures.blockedOrders;
    const note = A.serviceNote(d.shortage.partName, overdue + today, shortDueNow(d));
    for (const o of shortDueNow(d)) expect(note).toContain(`${o.customerName} (queue ${o.position})`);
    await userEvent.click(within(service).getByRole('button', { name: A.COPY_FOR_SERVICE }));
    await waitFor(() => expect(writeText).toHaveBeenLastCalledWith(note));
    expect(within(service).getByRole('textbox', { name: A.NOTE_LABEL })).toHaveValue(note);

    // Opening it and copying from it sent nothing.
    expect(posts()).toBe(before);
    expect(await axeViolations(document.body)).toEqual([]);
    // A second press shuts it.
    await userEvent.click(toggle);
    expect(screen.queryByTestId('not-here-panel')).toBeNull();
  });

  it('is not offered after "Chase the supplier" or "Hold and review"', async () => {
    mockApi({ startState: 'decided' });
    await decided((d) => {
      const issue = d.shortage.decisionIssue!;
      return {
        ...d,
        shortage: {
          ...d.shortage,
          decisionIssue: { ...issue, chosen: { ...issue.chosen!, optionId: 'chase_supplier' } },
        },
      };
    });
    expect(screen.getByTestId('after-row')).toBeInTheDocument();
    expect(screen.queryByTestId('not-here-yet')).toBeNull();
  });

  it('leaves out the supplier where the chase option names no shipment, and the note where no order due now is short', async () => {
    mockApi({ startState: 'decided' });
    await decided((d) => {
      const issue = d.shortage.decisionIssue!;
      return {
        ...d,
        shortage: {
          ...d.shortage,
          figures: {
            ...d.shortage.figures,
            blockedOrders: { ...d.shortage.figures.blockedOrders, overdue: 0, today: 0 },
          },
          decisionIssue: {
            ...issue,
            options: issue.options.map((o) =>
              o.optionId === 'chase_supplier' ? { ...o, shipmentId: null } : o,
            ),
          },
        },
      };
    });
    await userEvent.click(screen.getByRole('button', { name: A.NOT_HERE_YET }));
    const panel = screen.getByTestId('not-here-panel');
    expect(within(panel).queryByTestId('not-here-supplier')).toBeNull();
    expect(within(panel).queryByTestId('not-here-service')).toBeNull();
  });
});

describe("the press that opens the board's review of today's release", () => {
  it('presses the board button once it is drawn, ready and holding the focus', async () => {
    const click = vi.fn();
    pressReviewWhenDrawn(5_000, 2_000);
    const b = document.createElement('button');
    b.dataset.testid = 'review-today';
    b.disabled = true;
    b.addEventListener('click', click);
    document.body.appendChild(b);
    await act(async () => {});
    expect(click).not.toHaveBeenCalled();
    b.disabled = false;
    await act(async () => {});
    // Ready, but the board has not put the focus on it yet.
    expect(click).not.toHaveBeenCalled();
    b.focus();
    b.dataset.focusMark = 'true';
    await waitFor(() => expect(click).toHaveBeenCalledTimes(1));
    b.dataset.focusMark = '';
    await act(async () => {});
    expect(click).toHaveBeenCalledTimes(1);
  });

  it('presses it without the focus once the focus wait has passed, and gives up after the wait', async () => {
    vi.useFakeTimers();
    const click = vi.fn();
    pressReviewWhenDrawn(5_000, 2_000);
    const b = document.createElement('button');
    b.dataset.testid = 'review-today';
    b.addEventListener('click', click);
    document.body.appendChild(b);
    await vi.advanceTimersByTimeAsync(2_100);
    expect(click).toHaveBeenCalledTimes(1);

    const late = vi.fn();
    document.body.innerHTML = '';
    pressReviewWhenDrawn(5_000, 2_000);
    await vi.advanceTimersByTimeAsync(5_100);
    const c = document.createElement('button');
    c.dataset.testid = 'review-today';
    c.addEventListener('click', late);
    document.body.appendChild(c);
    await vi.advanceTimersByTimeAsync(100);
    expect(late).not.toHaveBeenCalled();
  });
});
