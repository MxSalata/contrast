import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import { COMPACT_REVIEW } from '@/panels/release/ReleaseReview';
import * as W from '@/api/words';
import * as R from '@/panels/release/words';

/**
 * The release review by keys: between its head and foot, its two lists are a named region that Tab reaches, so the arrow
 * keys and Page Down scroll them; on a phone the review scrolls as one page with its title inside, so the keys scroll it
 * from the title on.
 */

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The window answers the media queries given as a phone would, and every other one with no. */
function onAPhone(...queries: string[]) {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: queries.includes(query),
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  }));
}

async function openReview() {
  mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  const user = userEvent.setup();
  await user.click(await screen.findByTestId('review-today', undefined, { timeout: 20_000 }));
  const review = await screen.findByTestId('release-preview', undefined, { timeout: 20_000 });
  return { user, review };
}

describe('the release review by keys', () => {
  it('lets Tab reach its two lists as one named region, before the controls inside them', async () => {
    const { user, review } = await openReview();
    const area = within(review).getByRole('region', { name: R.LISTS_AREA });
    expect(area).toHaveAttribute('tabindex', '0');
    // The region holds both lists and the control under them.
    expect(within(area).getByTestId('release-review-parts')).toBeInTheDocument();
    expect(within(area).getByTestId('release-review-orders')).toBeInTheDocument();
    const showAll = within(area).getByTestId('release-review-show-all');
    // From the dialog's title, Tab comes to the region before "Show all" inside it.
    const title = within(review).getByRole('heading', { name: W.RELEASE_REVIEW });
    title.focus();
    for (let i = 0; i < 20 && document.activeElement !== area && document.activeElement !== showAll; i++)
      await user.tab();
    expect(document.activeElement).toBe(area);
    await user.tab();
    expect(document.activeElement).toBe(showAll);
  });

  it('leaves the review one scrolling page on a phone, with its title inside it, so the keys scroll it from the title', async () => {
    onAPhone(COMPACT_REVIEW);
    const { review } = await openReview();
    const page = within(review).getByTestId('release-review-scroll');
    const title = within(review).getByRole('heading', { name: W.RELEASE_REVIEW });
    expect(page.contains(title)).toBe(true);
    // The lists scroll with the page, so they are no stop of their own, and the page needs none.
    expect(within(review).queryByRole('region', { name: R.LISTS_AREA })).toBeNull();
    expect(page).not.toHaveAttribute('tabindex');
  });
});
