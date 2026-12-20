// A reload of the board draws the page as the reader left it: the start order a first visit marks leaves the board's
// own address, and a reload of it marks the same row with no window over the board. A window left open opens again,
// a window closed leaves the board's address, and an order's address opened afresh (a link, a new tab) opens it. In a
// file of its own so that each page is the first.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import { renderPage } from '@/test/app';

const WAIT = { timeout: 20_000 };
const LAKEVIEW = { name: /^Lakeview Supermarket · / };

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
});

// A reload: the page drawn again at the address it stands at, in the same entry of the tab's history, which a reload
// keeps with what is stored in it.
function reloadPage() {
  mockApi();
  window.scrollTo = () => {};
  return render(<App client={createQueryClient()} />);
}

async function boardDrawn() {
  await within(await screen.findByRole('region', { name: 'Orders' }, WAIT)).findByRole(
    'table',
    { name: 'Orders' },
    WAIT,
  );
  await waitFor(
    () => expect(screen.getByTestId('order-row-93')).toHaveAttribute('aria-selected', 'true'),
    WAIT,
  );
}

// No window over the board: read once the board is drawn and again after a moment, since a window the page opens on
// its own is drawn as soon as the order's answer has come.
async function noWindow() {
  expect(screen.queryByRole('dialog')).toBeNull();
  await new Promise((done) => setTimeout(done, 2_000));
  expect(screen.queryByRole('dialog')).toBeNull();
}

describe("the answer's window after a reload of the board", () => {
  it('stays closed over the start order a first visit marked, and opens again when it was left open', async () => {
    const user = userEvent.setup();
    const first = renderPage();
    await boardDrawn();
    expect(window.location.hash).toBe('#/');
    await noWindow();
    expect(window.location.hash).toBe('#/');
    first.unmount();

    const second = reloadPage();
    await boardDrawn();
    expect(window.location.hash).toBe('#/');
    await noWindow();

    await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByRole('dialog', LAKEVIEW, WAIT);
    second.unmount();

    reloadPage();
    expect(await screen.findByRole('dialog', LAKEVIEW, WAIT)).toBeVisible();
  }, 60_000);

  it("stays closed after the reader closed it, and opens on the order's address opened afresh", async () => {
    const user = userEvent.setup();
    const first = renderPage();
    const start = `#/orders/${first.api.reference.demonstration.orderId}`;
    await boardDrawn();
    await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
    const shown = await screen.findByRole('dialog', LAKEVIEW, WAIT);
    expect(window.location.hash).toBe(start);
    await user.click(within(shown).getByRole('button', { name: 'Close' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    // Closed, the window leaves the board's own address.
    expect(window.location.hash).toBe('#/');
    first.unmount();

    const second = reloadPage();
    await boardDrawn();
    await noWindow();
    second.unmount();

    // Another address, then the order's: a new entry, as a link or a new tab makes, with nothing stored in it.
    window.location.hash = '#/';
    renderPage(start);
    expect(await screen.findByRole('dialog', LAKEVIEW, WAIT)).toBeVisible();
  }, 60_000);
});
