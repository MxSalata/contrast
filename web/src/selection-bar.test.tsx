// The bar of the ticked orders on the whole page: it exists only while an order is ticked, counts the ticks and their
// baskets from the same state as the Release region's button, says how many the board does not show, opens the same
// review under the same words, and "Clear" unticks every order, those out of view included. Its words and the counts of
// the ticks out of view are checked on their own first.
import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { BoardRow } from '@/api/types';
import * as W from '@/api/words';
import { NONE_AWAY, ticksAway } from '@/panels/board';
import * as R from '@/panels/release/words';
import { renderPage } from '@/test/app';
import { axeViolations } from '@/test/a11y';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;

describe("the bar's words", () => {
  it('counts one ticked order and its basket in the singular, and several in the plural', () => {
    expect(R.tickedLine(1, 1, NONE_AWAY)).toBe('1 selected · 1 basket');
    expect(R.tickedLine(3, 4, NONE_AWAY)).toBe('3 selected · 4 baskets');
    expect(R.tickedLine(1, 2, NONE_AWAY)).toBe('1 selected · 2 baskets');
    expect(R.tickedLine(1200, 1500, NONE_AWAY)).toBe('1,200 selected · 1,500 baskets');
  });

  it('says how many ticked orders the board does not show, and nothing when it shows them all', () => {
    expect(R.tickedLine(3, 4, { otherTab: 1, otherTabs: 1, notShown: 0 })).toBe(
      '3 selected · 4 baskets (1 in another tab)',
    );
    expect(R.tickedLine(3, 4, { otherTab: 2, otherTabs: 1, notShown: 0 })).toBe(
      '3 selected · 4 baskets (2 in another tab)',
    );
    expect(R.tickedLine(5, 6, { otherTab: 2, otherTabs: 2, notShown: 1 })).toBe(
      '5 selected · 6 baskets (2 in other tabs, 1 not shown)',
    );
    expect(R.tickedLine(2, 2, { otherTab: 0, otherTabs: 0, notShown: 2 })).toBe(
      '2 selected · 2 baskets (2 not shown)',
    );
  });

  it('tells a screen reader the same in a sentence, and that none is left', () => {
    expect(R.tickedSaid(1, 1, NONE_AWAY)).toBe('1 order selected, 1 basket.');
    expect(R.tickedSaid(3, 4, NONE_AWAY)).toBe('3 orders selected, 4 baskets.');
    expect(R.tickedSaid(3, 4, { otherTab: 1, otherTabs: 1, notShown: 0 })).toBe(
      '3 orders selected, 4 baskets; 1 in another tab.',
    );
    expect(R.NONE_TICKED).toBe('No orders selected.');
  });
});

describe('the ticks the board does not show', () => {
  const row = (orderId: string, dueGroup: BoardRow['dueGroup']) =>
    ({ orderId, dueGroup, state: 'ready', releaseId: null }) as BoardRow;

  it('counts ticks of another tab apart from ticks of this tab the table does not draw', () => {
    const ticked = [row('a', 'today'), row('b', 'overdue'), row('c', 'next_7_days'), row('d', 'later')];
    // Overdue and today's orders are both on the Due now tab.
    expect(ticksAway(ticked, 'due_now', new Set(['a', 'b']))).toEqual({
      otherTab: 2,
      otherTabs: 2,
      notShown: 0,
    });
    expect(ticksAway(ticked, 'due_now', new Set(['a']))).toEqual({ otherTab: 2, otherTabs: 2, notShown: 1 });
    expect(ticksAway(ticked, 'next_7_days', new Set(['c']))).toEqual({
      otherTab: 3,
      otherTabs: 2,
      notShown: 0,
    });
    expect(ticksAway(ticked.slice(0, 2), 'due_now', new Set(['a', 'b']))).toEqual(NONE_AWAY);
    expect(ticksAway([], 'due_now', new Set())).toEqual(NONE_AWAY);
  });
});

/** The board's region, its first ready orders shown (they are folded on the first screen). */
async function boardWithReadyShown(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByTestId('board-summary', {}, { timeout: WAIT });
  const orders = screen.getByRole('region', { name: W.ORDERS });
  await user.click(within(orders).getByRole('button', { name: 'Show them' }));
  await within(orders).findByTestId('select-order-1', {}, { timeout: WAIT });
  return orders;
}

/** The baskets an order's row shows. */
const basketsOf = (position: number) =>
  Number(
    screen
      .getByTestId(`order-row-${position}`)
      .querySelector('.board-col-baskets')
      ?.textContent?.replace(/,/g, ''),
  );

describe('the bar of the ticked orders on the page', () => {
  it('is there only while orders are ticked, in step with the Release region, and Clear unticks every order', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    const release = screen.getByRole('region', { name: W.RELEASE });
    // Nothing ticked: no bar, and its place at the foot of the Orders card is empty.
    expect(screen.queryByTestId('selection-bar')).toBeNull();
    expect(screen.getByTestId('selection-slot')).toBeEmptyDOMElement();
    expect(within(orders).getByTestId('selection-slot')).toBeInTheDocument();

    // One ticked order, inside the run of ready orders the fold held: the singular, and the focus stays on its box.
    const first = screen.getByTestId('select-order-1');
    await user.click(first);
    expect(first).toHaveFocus();
    const bar = await within(orders).findByTestId('selection-bar');
    expect(bar).toHaveAccessibleName(R.TICKED_ORDERS);
    const one = basketsOf(1);
    expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
      `1 selected · ${one} ${one === 1 ? 'basket' : 'baskets'}`,
    );
    const button = within(bar).getByTestId('selection-bar-review');
    const theirs = within(release).getByTestId('preview-selected');
    expect(button).toHaveAccessibleName('Review only the ticked order (1)');
    expect(button).toHaveAccessibleName(theirs.textContent!);

    // Several: the counts and both buttons' words move together. The bar comes after the table in the page's order.
    await user.click(screen.getByTestId('select-order-2'));
    await user.click(screen.getByTestId('select-order-3'));
    const baskets = basketsOf(1) + basketsOf(2) + basketsOf(3);
    await waitFor(() =>
      expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
        `3 selected · ${baskets} baskets`,
      ),
    );
    expect(button).toHaveAccessibleName('Review only the ticked orders (3)');
    expect(theirs).toHaveAccessibleName('Review only the ticked orders (3)');
    const table = within(orders).getByRole('table', { name: W.ORDERS });
    expect(table.compareDocumentPosition(bar) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // A screen reader is told the count politely once the ticks have settled.
    const said = screen.getByTestId('ticked-said');
    expect(said).toHaveAttribute('aria-live', 'polite');
    expect(said).not.toHaveAttribute('role', 'alert');
    await waitFor(() => expect(said).toHaveTextContent(`3 orders selected, ${baskets} baskets.`), {
      timeout: 3_000,
    });
    expect(await axeViolations(bar)).toEqual([]);

    // Escape takes no tick away.
    await user.keyboard('{Escape}');
    expect(screen.getByTestId('selection-bar')).toBeInTheDocument();
    expect(screen.getByTestId('select-order-1')).toBeChecked();

    // Clear: every box unticked, the bar gone with the Release region's button, the focus on the box ticked last.
    await user.click(within(bar).getByTestId('selection-bar-clear'));
    await waitFor(() => expect(screen.queryByTestId('selection-bar')).toBeNull());
    for (const p of [1, 2, 3]) expect(screen.getByTestId(`select-order-${p}`)).not.toBeChecked();
    expect(within(release).queryByTestId('preview-selected')).toBeNull();
    expect(within(release).getByTestId('review-today')).toHaveAccessibleName(W.reviewToday(94));
    await waitFor(() => expect(screen.getByTestId('select-order-3')).toHaveFocus());
    await waitFor(() => expect(said).toHaveTextContent(R.NONE_TICKED), { timeout: 3_000 });
  }, 60_000);

  it("opens the same review as the Release region's button, keeps the ticks when it is discarded, and leaves with the release", async () => {
    const user = userEvent.setup();
    renderPage();
    await boardWithReadyShown(user);
    await user.click(screen.getByTestId('select-order-1'));
    await user.click(screen.getByTestId('select-order-2'));
    const release = screen.getByRole('region', { name: W.RELEASE });

    // The Release region's button first: the review of the two ticked orders.
    await user.click(within(release).getByTestId('preview-selected'));
    const theirs = await screen.findByTestId('release-preview', {}, { timeout: WAIT });
    const theirTotals = within(theirs).getByTestId('release-approve').textContent;
    expect(theirTotals).toBe(W.releaseThese(2));
    const theirBody = theirs.textContent?.replace(/Preview valid for \d+:\d+/, '');
    await user.click(within(theirs).getByTestId('release-discard'));
    await waitFor(() => expect(screen.queryByTestId('release-preview')).toBeNull());

    // Then the bar's: the same review, and the focus comes back to the bar's button when it is discarded.
    const bar = screen.getByTestId('selection-bar');
    await user.click(within(bar).getByTestId('selection-bar-review'));
    const ours = await screen.findByTestId('release-preview', {}, { timeout: WAIT });
    expect(within(ours).getByTestId('release-approve')).toHaveTextContent(W.releaseThese(2));
    expect(ours.textContent?.replace(/Preview valid for \d+:\d+/, '')).toBe(theirBody);
    await user.click(within(ours).getByTestId('release-discard'));
    await waitFor(() => expect(screen.queryByTestId('release-preview')).toBeNull());
    await waitFor(() => expect(within(bar).getByTestId('selection-bar-review')).toHaveFocus(), {
      timeout: 3_000,
    });
    expect(screen.getByTestId('select-order-1')).toBeChecked();
    expect(screen.getByTestId('select-order-2')).toBeChecked();

    // The release made from the bar's review: the ticks are cleared and the bar leaves.
    await user.click(within(bar).getByTestId('selection-bar-review'));
    const again = await screen.findByTestId('release-preview', {}, { timeout: WAIT });
    await user.click(within(again).getByTestId('release-approve'));
    await waitFor(() => expect(screen.queryByTestId('selection-bar')).toBeNull(), { timeout: WAIT });
  }, 60_000);

  it('tells a screen reader a quick run of ticks once, with the count it ends at', async () => {
    const user = userEvent.setup();
    renderPage();
    await boardWithReadyShown(user);
    const said = screen.getByTestId('ticked-said');
    const heard: string[] = [];
    const watch = new MutationObserver(() => heard.push(said.textContent ?? ''));
    watch.observe(said, { childList: true, characterData: true, subtree: true });
    // Four ticks in a row, as a held key or quick presses make them.
    for (const p of [1, 2, 3, 4]) fireEvent.click(screen.getByTestId(`select-order-${p}`));
    const baskets = [1, 2, 3, 4].reduce((sum, p) => sum + basketsOf(p), 0);
    await waitFor(() => expect(said).toHaveTextContent(`4 orders selected, ${baskets} baskets.`), {
      timeout: 3_000,
    });
    await new Promise((r) => setTimeout(r, 900));
    watch.disconnect();
    expect(heard.filter((t) => t !== '')).toEqual([`4 orders selected, ${baskets} baskets.`]);
  }, 60_000);

  it('says how many ticked orders are in another tab or not shown, and Clear unticks those too', async () => {
    const user = userEvent.setup();
    renderPage();
    const orders = await boardWithReadyShown(user);
    await user.click(screen.getByTestId('select-order-1'));
    await user.click(screen.getByTestId('select-order-2'));
    const bar = await screen.findByTestId('selection-bar');
    const baskets = basketsOf(1) + basketsOf(2);
    expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
      `2 selected · ${baskets} baskets`,
    );
    expect(within(bar).getByTestId('selection-bar-line')).not.toHaveTextContent('(');

    // A search that leaves one of them out: "1 not shown".
    const store = (p: number) =>
      screen.getByTestId(`order-row-${p}`).querySelector('.board-store-name')?.textContent?.trim() ?? '';
    const name = store(2);
    expect(name).not.toBe('');
    expect(store(1).toLowerCase()).not.toContain(name.toLowerCase());
    await user.type(within(orders).getByTestId('board-search'), name);
    await waitFor(() => expect(screen.queryByTestId('order-row-1')).toBeNull(), { timeout: WAIT });
    expect(screen.getByTestId('order-row-2')).toBeInTheDocument();
    await waitFor(() =>
      expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
        `2 selected · ${baskets} baskets (1 not shown)`,
      ),
    );
    await user.click(within(orders).getByTestId('board-find-clear'));

    // Another tab: both are on Due now, so on Next 7 days they are "in another tab", and the bar is still there.
    await user.click(within(orders).getByTestId('board-tab-next_7_days'));
    await waitFor(() =>
      expect(within(bar).getByTestId('selection-bar-line')).toHaveTextContent(
        `2 selected · ${baskets} baskets (2 in another tab)`,
      ),
    );
    expect(within(bar).getByTestId('selection-bar-review')).toHaveAccessibleName(
      'Review only the ticked orders (2)',
    );
    // Clear there unticks them: back on Due now neither box is ticked.
    await user.click(within(bar).getByTestId('selection-bar-clear'));
    await waitFor(() => expect(screen.queryByTestId('selection-bar')).toBeNull());
    await user.click(within(orders).getByTestId('board-tab-due_now'));
    // The run of ready orders stays open on the tab once shown.
    expect(await screen.findByTestId('select-order-1', {}, { timeout: WAIT })).not.toBeChecked();
    expect(screen.getByTestId('select-order-2')).not.toBeChecked();
    expect(
      within(screen.getByRole('region', { name: W.RELEASE })).queryByTestId('preview-selected'),
    ).toBeNull();
  }, 60_000);
});
