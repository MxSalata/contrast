import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import { COMPACT_REVIEW } from '@/panels/release/ReleaseReview';
import * as R from '@/panels/release/words';

/**
 * The release review on a phone or a short screen: one scrolling page, with one line and its two buttons kept under
 * it.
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

function renderPage() {
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  return mock;
}

describe('the release review on a phone or a short screen', () => {
  it('scrolls as one page and keeps one line and the two buttons under it', async () => {
    onAPhone(COMPACT_REVIEW);
    renderPage();
    const user = userEvent.setup();
    await user.click(await screen.findByTestId('review-today', undefined, { timeout: 20_000 }));
    const review = await screen.findByTestId('release-preview', undefined, { timeout: 20_000 });
    const page = within(review).getByTestId('release-review-scroll');
    // Everything the review says is in the one scrolling page: the totals, the orders left out, what approving
    // does, both lists.
    for (const id of [
      'release-review-totals',
      'release-review-excluded',
      'release-review-approving',
      'release-review-parts',
      'release-review-orders',
    ])
      expect(within(page).getByTestId(id)).toBeInTheDocument();
    // What approving does is said before the lists, so it is read before a long scroll.
    const approving = within(page).getByTestId('release-review-approving');
    const lists = within(page).getByTestId('release-review-parts');
    expect(approving.compareDocumentPosition(lists) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // Outside it, under it: one line and the two buttons.
    const approve = within(review).getByTestId('release-approve');
    const discard = within(review).getByTestId('release-discard');
    const line = within(review).getByTestId('release-review-pinned');
    for (const el of [approve, discard, line]) expect(page.contains(el)).toBe(false);
    expect(line).toHaveTextContent(R.approvingShort(94));
    expect(line.textContent).toBe('Releasing reserves stock for these 94 orders.');
    expect(approve).toBeEnabled();
    expect(page.compareDocumentPosition(approve) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('keeps its head and its foot in view on a larger screen, as before', async () => {
    renderPage();
    const user = userEvent.setup();
    await user.click(await screen.findByTestId('review-today', undefined, { timeout: 20_000 }));
    const review = await screen.findByTestId('release-preview', undefined, { timeout: 20_000 });
    expect(within(review).queryByTestId('release-review-scroll')).toBeNull();
    expect(within(review).queryByTestId('release-review-pinned')).toBeNull();
    const foot = review.querySelector('.release-review-foot');
    expect(foot).toContainElement(within(review).getByTestId('release-review-approving'));
    expect(foot).toContainElement(within(review).getByTestId('release-approve'));
  });

  it('says one order as one', () => {
    expect(R.approvingShort(1)).toBe('Releasing reserves stock for this order.');
  });
});
