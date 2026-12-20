// The tour's second card opens the start order's window from the board's own address once, as the step is reached: a
// window the reader closes there, from its title bar or from its minimised tab, leaves the board's address, and the
// step does not write the order's address again. The tour's card, whose place was in the window, does not press Why
// not? again on this visit of the step: the window stays closed, the card stands by Why not? on the board, and Next
// goes on to the third card.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { forgetWindowPlace } from '@/panels/evidence/FloatingWindow';
import { renderPage } from '@/test/app';

const WAIT = { timeout: 20_000 };
const TITLE = /^Lakeview Supermarket · queue \d+ · Short$/;

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
  sessionStorage.clear();
  forgetWindowPlace();
});

/** The page at the tour's second card, reached from the board's own address with no window open. */
async function atSecondCard() {
  const user = userEvent.setup();
  const { api } = renderPage();
  await screen.findByRole('link', { name: 'Lakeview Supermarket' }, WAIT);
  expect(window.location.hash).toBe('#/');
  expect(screen.queryByRole('dialog')).toBeNull();
  await user.click(screen.getByRole('button', { name: 'Take the tour' }));
  const card = await screen.findByRole('region', { name: 'Tour' });
  await user.click(within(card).getByRole('button', { name: /Next/ }));
  const dialog = await screen.findByRole('dialog', { name: TITLE }, WAIT);
  await waitFor(() => expect(dialog.querySelector('[data-kit-tour-card]')).not.toBeNull());
  expect(window.location.hash).toBe(`#/orders/${api.reference.demonstration.orderId}`);
  return { user, dialog };
}

// Closed, the window is gone and the address is the board's.
async function closedOnTheBoard() {
  await waitFor(() => expect(screen.queryByRole('dialog', { name: TITLE })).toBeNull());
  expect(screen.queryByTestId('evidence-tab')).toBeNull();
  expect(window.location.hash).toBe('#/');
}

describe("the tour's second card and the window it opens", () => {
  it('goes to the board when the reader closes the window from its title bar', async () => {
    const { user, dialog } = await atSecondCard();
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await closedOnTheBoard();
  }, 60_000);

  it('keeps the window closed while the card stands on the board, and Next goes on to the third card', async () => {
    const { user, dialog } = await atSecondCard();
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await closedOnTheBoard();
    await new Promise((done) => setTimeout(done, 4_000));
    expect(screen.queryByRole('dialog', { name: TITLE })).toBeNull();
    expect(window.location.hash).toBe('#/');
    await waitFor(() => expect(screen.getByRole('region', { name: 'Tour' })).toBeInTheDocument(), WAIT);
    await user.click(
      within(screen.getByRole('region', { name: 'Tour' })).getByRole('button', { name: /Next/ }),
    );
    await waitFor(() => expect(window.location.hash).toMatch(/^#\/shortages\//), WAIT);
    expect(screen.queryByRole('dialog', { name: TITLE })).toBeNull();
  }, 60_000);

  it('goes to the board when the reader closes its minimised tab', async () => {
    const { user, dialog } = await atSecondCard();
    await user.click(within(dialog).getByRole('button', { name: 'Minimise' }));
    const tab = await screen.findByTestId('evidence-tab');
    await user.click(within(tab).getByRole('button', { name: 'Close' }));
    await closedOnTheBoard();
  }, 60_000);
});
