// "More" on a phone: what it opened closes when one of its buttons is used, so the page under it has the screen
// again; a control that opens something inside it leaves it open.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { FOLDED_HEADER } from './Header';
import { LIMITS, MORE, RESET_CONFIRM_TITLE, RESET_IDLE } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;

/** The window answers the header's media query as a phone does, and every other one with no. */
function onAPhone() {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: query === FOLDED_HEADER,
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  }));
}

/** The page on a phone, in the given theme, with "More" opened. */
async function openMore(scheme: 'light' | 'dark' = 'light') {
  onAPhone();
  localStorage.setItem('mantine-color-scheme-value', scheme);
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  const user = userEvent.setup();
  const more = await screen.findByRole('button', { name: MORE }, { timeout: WAIT });
  const header = screen.getByRole('banner');
  await waitFor(() => expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', scheme));
  await user.click(more);
  expect(header).toHaveAttribute('data-folded', 'open');
  return { ...mock, user, more, header };
}

describe('"More" on a phone', () => {
  for (const scheme of ['light', 'dark'] as const) {
    it(`closes once the reset has given the workspace its new start, in the ${scheme} theme`, async () => {
      const { user, more, header } = await openMore(scheme);
      await user.click(await within(header).findByRole('button', { name: RESET_IDLE }, { timeout: WAIT }));
      const dialog = await screen.findByRole('dialog', { name: RESET_CONFIRM_TITLE });
      await user.click(within(dialog).getByRole('button', { name: RESET_IDLE }));
      await waitFor(() => expect(header).toHaveAttribute('data-folded', 'closed'), { timeout: WAIT });
      expect(more).toHaveAttribute('aria-expanded', 'false');
      // The page under it is the new start's board.
      await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    }, 60_000);
  }

  it('stays open when the reset is not confirmed', async () => {
    const { user, header } = await openMore();
    await user.click(await within(header).findByRole('button', { name: RESET_IDLE }, { timeout: WAIT }));
    const dialog = await screen.findByRole('dialog', { name: RESET_CONFIRM_TITLE });
    await user.click(within(dialog).getByRole('button', { name: 'Keep working' }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: WAIT,
    });
    expect(header).toHaveAttribute('data-folded', 'open');
  }, 60_000);

  it('closes when the tour is opened from it', async () => {
    const { user, more, header } = await openMore();
    await user.click(await within(header).findByRole('button', { name: W.TAKE_THE_TOUR }, { timeout: WAIT }));
    await waitFor(() => expect(header).toHaveAttribute('data-folded', 'closed'));
    expect(more).toHaveAttribute('aria-expanded', 'false');
  }, 60_000);

  it('closes when "How this was calculated" is opened from it', async () => {
    const { user, header } = await openMore();
    await user.click(within(header).getByRole('button', { name: W.HOW_CALCULATED }));
    await waitFor(() => expect(header).toHaveAttribute('data-folded', 'closed'));
    expect(await screen.findByRole('dialog', {}, { timeout: WAIT })).toBeInTheDocument();
  }, 60_000);

  it('closes when the API page is opened from it', async () => {
    const { user, header } = await openMore();
    const api = await within(header).findByTestId('header-api', {}, { timeout: WAIT });
    // The link opens a new tab; jsdom has no tab to open, so only the press is followed.
    api.addEventListener('click', (event) => event.preventDefault());
    await user.click(api);
    await waitFor(() => expect(header).toHaveAttribute('data-folded', 'closed'));
  }, 60_000);

  it('stays open while "Limits" or the shelf-life chip opens what it holds', async () => {
    const { user, header } = await openMore();
    await user.click(within(header).getByRole('button', { name: LIMITS }));
    expect(await screen.findByTestId('header-limits-list')).toBeInTheDocument();
    expect(header).toHaveAttribute('data-folded', 'open');
    await user.keyboard('{Escape}');
    await user.click(await within(header).findByTestId('header-last-day-open', {}, { timeout: WAIT }));
    expect(await screen.findByTestId('header-last-day')).toBeInTheDocument();
    expect(header).toHaveAttribute('data-folded', 'open');
  }, 60_000);
});
