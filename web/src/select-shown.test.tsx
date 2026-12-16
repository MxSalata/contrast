// The box in the Orders table's heading on the whole page: it counts the orders shown that can be ticked, one press
// ticks them all and a second unticks them, the mixed state ticks the rest, a tick on a row the search hides is never
// changed, and with no order to tick it is disabled and says so.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import * as B from '@/panels/board/words';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;

/** The board's region, its first ready orders shown (they are folded on the first screen). */
async function boardWithReadyShown(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByTestId('board-summary', {}, { timeout: WAIT });
  const orders = screen.getByRole('region', { name: W.ORDERS });
  await user.click(within(orders).getByRole('button', { name: 'Show them' }));
  await within(orders).findByTestId('select-order-1', {}, { timeout: WAIT });
  return orders;
}

/** The rows' tick boxes the table draws now. */
const boxes = (orders: HTMLElement) => [
  ...orders.querySelectorAll<HTMLInputElement>('input[data-testid^="select-order-"]'),
];
const head = () => screen.getByTestId<HTMLInputElement>('select-shown');

describe("the heading's box for every order shown, on the page", () => {
  it('counts the orders shown that can be ticked; one press ticks them all and a second unticks them', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    const n = boxes(orders).length;
    expect(n).toBeGreaterThan(3);
    expect(head()).toHaveAccessibleName(`Select the ${n} shown`);
    expect(head()).not.toBeChecked();
    expect(head().indeterminate).toBe(false);
    // It stands in the Select column's heading, over the rows' boxes.
    expect(head().closest('th')).toHaveClass('board-col-select');

    await user.click(head());
    for (const box of boxes(orders)) expect(box).toBeChecked();
    expect(head()).toBeChecked();
    const bar = await screen.findByTestId('selection-bar');
    expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(new RegExp(`^${n} selected · `));

    await user.click(head());
    for (const box of boxes(orders)) expect(box).not.toBeChecked();
    expect(head()).not.toBeChecked();
    await waitFor(() => expect(screen.queryByTestId('selection-bar')).toBeNull());
  });

  it('shows the mixed state with some ticked, and Space on it ticks the rest and takes no tick away', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    await user.click(screen.getByTestId('select-order-2'));
    await waitFor(() => expect(head().indeterminate).toBe(true));
    expect(head()).not.toBeChecked();
    expect(head()).toBePartiallyChecked();

    head().focus();
    await user.keyboard(' ');
    for (const box of boxes(orders)) expect(box).toBeChecked();
    expect(head()).toBeChecked();
    expect(head().indeterminate).toBe(false);
    expect(head()).toHaveFocus();
  });

  it('never changes the tick of a row the search hides, and the bar keeps the whole count', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    const store = (p: number) =>
      screen.getByTestId(`order-row-${p}`).querySelector('.board-store-name')?.textContent?.trim() ?? '';
    const name = store(2);
    expect(name).not.toBe('');
    expect(store(1).toLowerCase()).not.toContain(name.toLowerCase());
    // Order 1 is ticked, then hidden by a search for order 2's store.
    await user.click(screen.getByTestId('select-order-1'));
    const bar = await screen.findByTestId('selection-bar');
    await user.type(within(orders).getByTestId('board-search'), name);
    await waitFor(() => expect(screen.queryByTestId('order-row-1')).toBeNull(), { timeout: WAIT });
    const shown = boxes(orders).length;
    expect(shown).toBeGreaterThan(0);
    await waitFor(() => expect(head()).toHaveAccessibleName(`Select the ${shown} shown`));
    // None of the orders shown is ticked: the box is empty, whatever is ticked out of view.
    expect(head()).not.toBeChecked();
    expect(head().indeterminate).toBe(false);

    await user.click(head());
    for (const box of boxes(orders)) expect(box).toBeChecked();
    await waitFor(() =>
      expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
        new RegExp(`^${shown + 1} selected · .*\\(1 not shown\\)$`),
      ),
    );
    // The second press unticks the orders shown, and only those: order 1 is still ticked behind the search.
    await user.click(head());
    for (const box of boxes(orders)) expect(box).not.toBeChecked();
    await waitFor(() =>
      expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
        /^1 selected · .*\(1 not shown\)$/,
      ),
    );
    await user.click(within(orders).getByTestId('board-find-clear'));
    expect(await screen.findByTestId('select-order-1', {}, { timeout: WAIT })).toBeChecked();
    expect(screen.getByTestId('select-order-2')).not.toBeChecked();
    // With the search gone the one tick among all the orders shown is the mixed state.
    await waitFor(() => expect(head().indeterminate).toBe(true));
  });

  it('is disabled and says "No selectable orders shown" where the table shows no order that can be ticked', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    await user.click(screen.getByTestId('select-order-1'));
    await screen.findByTestId('selection-bar');
    await user.selectOptions(within(orders).getByTestId('board-state-filter'), 'short');
    await waitFor(() => expect(boxes(orders)).toHaveLength(0), { timeout: WAIT });
    await waitFor(() => expect(orders.querySelectorAll('tr[data-order-id]').length).toBeGreaterThan(0), {
      timeout: WAIT,
    });
    expect(head()).toBeDisabled();
    expect(head()).toHaveAccessibleName(B.NONE_SELECTABLE_SHOWN);
    expect(head()).toHaveAccessibleName('No selectable orders shown');
    expect(head()).not.toBeChecked();
    expect(head().indeterminate).toBe(false);
    // The tick made before the filter is still counted by the bar.
    expect(screen.getByTestId('selection-bar-line')).toHaveTextContent(/^1 selected · /);
  });
});
