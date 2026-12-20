// The board after the reader's own receipt or release: until it is read again, its due-now line and its shortage line
// say the plan is being made again, and never the figures of the plan before; then the figures after the change.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listShortages } from '@/api/client';
import { receiptReference } from '@/devmock/receipts';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const A91 = receiptReference().shipments.a91f55ee.id;
const WAIT = 20_000;

/** The board's and the shortages' reads held once armed, as a slow instance answers them. */
function slowBoard() {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    answerDelayMs: (path: string, method: string) =>
      armed && method === 'GET' && (path === '/board' || path === '/shortages') ? held.closed : 0,
  };
}

const dueNow = () => screen.getByTestId('board-due-now');
const line = () => screen.getByTestId('shortage-line-se-1-PART001-1');

describe("the board after the reader's own change", () => {
  it('says "Planning again." on its two lines after his receipt until it is read again', async () => {
    const user = userEvent.setup();
    const slow = slowBoard();
    renderPage('#/', { startReleased: true, answerDelayMs: slow.answerDelayMs });
    await waitFor(() => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders released, 3 short.'), {
      timeout: WAIT,
    });
    expect(line()).toHaveTextContent(
      /^Ask the dock about today's 117 packs of candy canes\. They clear all 3 orders due now\.$/,
    );
    // The receipt of the 117 packs, recorded on the shortage view.
    await user.click(
      within(screen.getByTestId('shortage-se-1-PART001-1')).getByRole('link', { name: 'See the shortage' }),
    );
    await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: WAIT }));
    const dialog = await screen.findByRole('dialog');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview', {}, { timeout: WAIT });
    // The board's reads are slow from the receipt on (the shortage view asks for the board's first tab again as soon as
    // the receipt is recorded, so they are held from there).
    slow.arm();
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded', {}, { timeout: WAIT });
    // Back on the board while its reads are slow: the lines of the plan before are not shown as current.
    await user.click(screen.getByTestId('back-to-board'));
    await waitFor(() => expect(dueNow()).toHaveTextContent(/^Planning again\.$/), { timeout: WAIT });
    // The shortage's line is held too, or else it is the shortage's own answer the view read after the receipt: never
    // the line before it.
    expect(line()).toHaveTextContent(
      /^(Planning again\.|Candy canes short: none due now;|Ask the dock about the late [\d,]+ packs\. Candy canes short: none due now;)/,
    );
    expect(document.body.textContent).not.toMatch(/3 (orders )?due now blocked|orders released, 3 short/);
    // Nor the due cards, the tabs' counts or the table: their figures are the plan's before.
    expect(screen.queryByTestId('due-card-due_now')).toBeNull();
    expect(screen.queryAllByRole('row')).toHaveLength(0);
    expect(screen.getByTestId('board-planning')).toHaveTextContent(/^Planning again\.$/);
    for (const tab of within(screen.getByRole('tablist')).getAllByRole('tab'))
      expect(tab.textContent).not.toMatch(/\d\s*$/);
    slow.open();
    const later = (await listShortages()).items.filter((s) => s.state !== 'resolved').length;
    await waitFor(
      () =>
        // Nothing due now is blocked any more: the line says so, and counts the shortages left for later dates.
        expect(dueNow().textContent?.replace(/\s+/g, ' ').trim()).toBe(
          `Due now: 94 of 97 orders released, 3 ready to release, none blocked. ${later} ${later === 1 ? 'shortage is' : 'shortages are'} for later dates.`,
        ),
      { timeout: WAIT },
    );
    // The act the rules now put first opens the line, the orders it blocks for later dates after it.
    await waitFor(
      () =>
        expect(line()).toHaveTextContent(
          /^Ask the dock about the late [\d,]+ packs\. Candy canes short: none due now; [\d,]+ orders due later blocked\.$/,
        ),
      { timeout: WAIT },
    );
    // Nothing due now is blocked: the line waits for a later day, with a clock in place of the warning and no filled
    // button.
    const box = screen.getByTestId('shortage-se-1-PART001-1');
    expect(within(box).getByTestId('shortage-list-link')).toHaveAttribute('data-variant', 'default');
    expect(within(box).getByTestId('shortage-later-se-1-PART001-1')).toBeInTheDocument();
    expect(box.querySelector('.app-warn')).toBeNull();
  }, 60_000);

  it('says "Planning again." on the due-now line after his release until the board is read again', async () => {
    const user = userEvent.setup();
    const slow = slowBoard();
    renderPage('#/', { answerDelayMs: slow.answerDelayMs });
    await waitFor(
      () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
      {
        timeout: WAIT,
      },
    );
    await user.click(
      within(screen.getByRole('region', { name: 'Release' })).getByRole('button', {
        name: /^Review today's release/,
      }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    slow.arm();
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    // The approval opens the Released tab, read anew: until the board answers, no line of the plan before is shown.
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull(), {
      timeout: WAIT,
    });
    await new Promise((done) => setTimeout(done, 300));
    const shown = screen.queryByTestId('board-due-now');
    if (shown) expect(shown).toHaveTextContent(/^Planning again\.$/);
    expect(document.body.textContent).not.toMatch(/orders ready to pack, 3 short/);
    slow.open();
    await waitFor(() => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders released, 3 short.'), {
      timeout: WAIT,
    });
  }, 60_000);
});
