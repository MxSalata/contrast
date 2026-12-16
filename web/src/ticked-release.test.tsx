import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe('the release with orders ticked', () => {
  it("names what each button releases: the ticked orders' own button stands out, today's names all of today's", async () => {
    renderPage();
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const release = screen.getByRole('region', { name: W.RELEASE });
    const today = await within(release).findByTestId('review-today');
    expect(today).toHaveAccessibleName(W.reviewToday(94));
    // A shortage waits for a decision: that is the next step, so "See the shortage" wears the page's one fill and
    // today's release stands plain until the decision is made.
    await waitFor(() => expect(today).toHaveAttribute('data-variant', 'default'));
    expect(await screen.findByTestId('shortage-list-link')).toHaveAttribute('data-variant', 'filled');
    expect(within(release).queryByTestId('preview-selected')).toBeNull();

    const user = userEvent.setup();
    // The ready orders from queue 1 are folded on the first screen: they are shown first.
    await user.click(screen.getByRole('button', { name: 'Show them' }));
    await user.click(await screen.findByTestId('select-order-1'));
    await user.click(screen.getByTestId('select-order-2'));
    const ticked = await within(release).findByTestId('preview-selected');
    expect(ticked).toHaveAccessibleName('Review only the ticked orders (2)');
    expect(ticked).toHaveAttribute('data-variant', 'filled');
    await waitFor(() => expect(today).toHaveAccessibleName("Review all of today's release (94 orders)"));
    expect(today).toHaveAttribute('data-variant', 'default');

    // One ticked order is named as one.
    await user.click(screen.getByTestId('select-order-2'));
    await waitFor(() => expect(ticked).toHaveAccessibleName('Review only the ticked order (1)'));
    // None ticked: the one button of today's release, as on a first look.
    await user.click(screen.getByTestId('select-order-1'));
    await waitFor(() => expect(within(release).queryByTestId('preview-selected')).toBeNull());
    expect(today).toHaveAccessibleName(W.reviewToday(94));
    expect(today).toHaveAttribute('data-variant', 'default');
  }, 40_000);
});
