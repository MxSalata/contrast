// The Due now tab once every order due now is released: its two lines, one packing list per standing release in the
// order they were approved, the button to the Released tab, the singular forms, and the lines alone while the release
// list is unread or held. The releases here are made up for the test; the board's own figures are read in
// route-end.test.tsx.
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { Release } from '@/api/types';
import { packingListHref } from '@/routes';
import { renderUi } from '@/test/render';
import { DoneTab, dueNowDone } from './DoneTab';

const hooks = vi.hoisted(() => ({
  releases: { data: undefined as { items: unknown[] } | undefined },
  held: null as { line: string; only: string | null } | null,
}));
vi.mock('@/api/hooks', () => ({
  useReleases: () => hooks.releases,
  useReleasesHeld: () => hooks.held,
  useWorkspaceInfo: () => ({ data: { rules: { timeZone: 'America/New_York' } } }),
}));

const release = (releaseId: string, orders: number, approvedAt: string, state = 'released') =>
  ({
    releaseId,
    state,
    approvedAt,
    totals: { orders, baskets: orders, units: orders, lots: 1 },
  }) as unknown as Release;

beforeEach(() => {
  hooks.releases = { data: undefined };
  hooks.held = null;
});

/** The tab drawn inside a tab strip that holds a Released tab, as on the board. */
function draw(orders: number, released: number, onTab = vi.fn()) {
  renderUi(
    <div className="board-tabs">
      <button type="button" role="tab" data-testid="board-tab-released">
        Released
      </button>
      <DoneTab dueNow={{ orders, released: { orders } }} released={released} onTab={onTab} />
    </div>,
  );
  return { onTab, block: screen.getByTestId('board-done') };
}

describe('the Due now tab once every order due now is released', () => {
  it('says so, gives each standing release its packing list in the order approved, and leads to the Released tab', async () => {
    const user = userEvent.setup();
    hooks.releases = {
      data: {
        items: [
          release('rel-1-2', 3, '2026-12-11T11:28:00Z'),
          release('rel-1-3', 5, '2026-12-11T11:30:00Z', 'cancelled'),
          release('rel-1-1', 94, '2026-12-11T11:25:00Z'),
        ],
      },
    };
    const { onTab, block } = draw(97, 97);
    expect(within(block).getByText('97 of 97 orders due now are released.')).toBeInTheDocument();
    expect(within(block).getByText("Next, pack them from each release's packing list:")).toBeInTheDocument();
    const links = within(block).getAllByRole('link');
    expect(links.map((a) => a.textContent)).toEqual([
      'Packing list: 94 orders, released 06:25 EST',
      'Packing list: 3 orders, released 06:28 EST',
    ]);
    expect(screen.getByRole('link', { name: 'Packing list: 94 orders, released 06:25 EST' })).toHaveAttribute(
      'href',
      packingListHref('rel-1-1'),
    );
    expect(links[1]).toHaveAttribute('href', packingListHref('rel-1-2'));
    // The cancelled release has no packing list here.
    expect(block).not.toHaveTextContent('5 orders');
    // Both icons are for the eye only.
    for (const icon of block.querySelectorAll('svg')) expect(icon).toHaveAttribute('aria-hidden', 'true');
    expect(block.querySelector('svg[data-state="released"]')).not.toBeNull();
    // Released is not packed: nothing says so.
    expect(block).not.toHaveTextContent(/packed|nothing left/i);
    // No filled button: the screen's one filled button is the headline's.
    const button = within(block).getByRole('button', { name: 'See all 97 released orders' });
    expect(button).toHaveAttribute('data-variant', 'default');
    await user.click(button);
    expect(onTab).toHaveBeenCalledWith('released');
    expect(screen.getByTestId('board-tab-released')).toHaveFocus();
  });

  it('takes the singular forms for one order and for one release', () => {
    hooks.releases = { data: { items: [release('rel-1-1', 1, '2026-12-11T11:25:00Z')] } };
    const { block } = draw(1, 1);
    expect(within(block).getByText('1 of 1 order due now is released.')).toBeInTheDocument();
    expect(within(block).getByText('Next, pack it from the packing list:')).toBeInTheDocument();
    expect(within(block).getByRole('link')).toHaveTextContent('Packing list: 1 order, released 06:25 EST');
    expect(within(block).getByRole('button', { name: 'See the 1 released order' })).toBeInTheDocument();
  });

  it('says "them" and "the packing list" for several orders in one release', () => {
    hooks.releases = { data: { items: [release('rel-1-1', 12, '2026-12-11T11:25:00Z')] } };
    const { block } = draw(12, 1_204);
    expect(within(block).getByText('12 of 12 orders due now are released.')).toBeInTheDocument();
    expect(within(block).getByText('Next, pack them from the packing list:')).toBeInTheDocument();
    expect(within(block).getByRole('button', { name: 'See all 1,204 released orders' })).toBeInTheDocument();
  });

  it('keeps the first line and the button alone while the release list is unread, or held after a change', () => {
    const { block } = draw(97, 97);
    expect(within(block).getByText('97 of 97 orders due now are released.')).toBeInTheDocument();
    expect(within(block).queryByRole('link')).toBeNull();
    expect(block).not.toHaveTextContent('Next,');
    expect(within(block).getByRole('button', { name: 'See all 97 released orders' })).toBeInTheDocument();
  });

  it("keeps the links back while the list is held after the reader's own change", () => {
    hooks.releases = { data: { items: [release('rel-1-1', 94, '2026-12-11T11:25:00Z')] } };
    hooks.held = { line: 'Planning again.', only: null };
    const { block } = draw(97, 97);
    expect(within(block).queryByRole('link')).toBeNull();
    expect(within(block).getByRole('button', { name: 'See all 97 released orders' })).toBeInTheDocument();
  });

  it('is done only when the tab counts orders and every one of them is released', () => {
    expect(dueNowDone({ orders: 97, released: { orders: 97 } })).toBe(true);
    expect(dueNowDone({ orders: 97, released: { orders: 94 } })).toBe(false);
    expect(dueNowDone({ orders: 0, released: { orders: 0 } })).toBe(false);
  });
});
