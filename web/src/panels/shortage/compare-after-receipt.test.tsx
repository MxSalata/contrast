// The deliveries' table on the shortage view after the reader records a receipt there: the board is not drawn on that
// view, yet the cell of the orders due now that are ready shows the count of the plan the receipt made, never an empty
// cell.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { receiptReference } from '@/devmock/receipts';
import { renderPage } from '@/test/app';
import { resultDueNowName } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const A91 = receiptReference().shipments.a91f55ee.id;
const WAIT = 20_000;

/** The cells of the orders due now in the deliveries' table, one per row, by their names for a screen reader. */
const dueNowCells = () =>
  [...within(screen.getByTestId('compare-table')).queryAllByTestId(/^(lead|result)-due-now$/)].map((cell) =>
    (cell.textContent ?? '').replace(/\s+/g, ' ').trim(),
  );

describe("the deliveries' table after a receipt recorded on the shortage view", () => {
  it('fills the cell of the orders due now from the plan the receipt made', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    await waitFor(() => expect(screen.getByTestId('board-due-now')).toHaveTextContent('Due now: 94 of 97'), {
      timeout: WAIT,
    });
    await user.click(
      within(screen.getByTestId('shortage-se-1-PART001-1')).getByRole('link', { name: 'See the shortage' }),
    );
    await screen.findByTestId('compare-table', {}, { timeout: WAIT });
    await waitFor(() => expect(dueNowCells().join(' | ')).toContain(resultDueNowName(94, 97)), {
      timeout: WAIT,
    });

    await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: WAIT }));
    const dialog = await screen.findByRole('dialog');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview', {}, { timeout: WAIT });
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded', {}, { timeout: WAIT });
    // The board is not drawn here; its first tab is read again all the same, so the late delivery's row says that all
    // 97 orders due now are ready, before and after it.
    expect(screen.queryByTestId('board-summary')).toBeNull();
    await waitFor(
      () => {
        const cells = dueNowCells();
        expect(cells.length).toBeGreaterThan(0);
        for (const cell of cells) expect(cell).toContain(resultDueNowName(97, 97));
      },
      { timeout: WAIT },
    );
  }, 60_000);
});
