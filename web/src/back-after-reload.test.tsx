// "Back to the board" on a page loaded at the shortage view (a reload there, as the judges' guide asks for), in a
// file of its own so that the page has not shown the board before it, as after a real reload.
import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { renderPage } from '@/test/app';

const SELECTED = 'contrast.board.selectedOrder';
const WAIT = { timeout: 20_000 };

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
});

describe('"Back to the board" after a reload of the shortage view', () => {
  it('marks the start order as a first visit does, though the browser holds an earlier selection', async () => {
    localStorage.setItem(SELECTED, 'an-earlier-order');
    const user = userEvent.setup();
    const { api } = renderPage('#/shortages/se-1-PART001-1');
    const lakeview = api.reference.orders.find((o) => o.position === 93)!;
    const back = await screen.findByRole('link', { name: /Back to the board/ }, WAIT);
    expect(back).toHaveAttribute('href', '#/');
    await user.click(back);
    await waitFor(
      () =>
        expect(screen.getByTestId(`order-row-${lakeview.position}`)).toHaveAttribute('aria-selected', 'true'),
      WAIT,
    );
    // The row is marked on the board: the address stays the board's own.
    expect(window.location.hash).toBe('#/');
    expect(window.scrollY).toBe(0);
  }, 60_000);
});
