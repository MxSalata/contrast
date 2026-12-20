// The judges' route on the whole page, as the README and the tour lay it out: its first six steps from the board to
// the packing list, the tour over its seven, and the three ways the page recovers (an expired workspace, a reset,
// a packing start that failed). Every figure is read from the development mock's reference, none typed here.
import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import { renderPage } from '@/test/app';
import { DEMO_FULL, demoFull, refuseStarts } from '@/test/refuseStarts';
import { standsBy } from '@/test/tourTable';
import { shownTitle, TOUR, TOUR_TITLES } from '@/tour';

// A row's "Why not?": its name is the visible words, then the store and its place in the queue.
const WHY_NOT_NAMED = /^Why not\? /;

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const region = (name: string) => screen.getByRole('region', { name });

/** How long a step of the judges' route may take to answer: long enough for a busy machine, never reached on a quiet one. */
const WAIT = 20_000;

/** The Lakeview Supermarket order the route follows, and its row on the board once the board has answered. */
async function lakeviewRow(api: ReturnType<typeof renderPage>['api']) {
  const ref = api.reference;
  const lakeview = ref.orders.find((o) => o.id === ref.demonstration.orderId)!;
  const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
  const table = await within(orders).findByRole('table', { name: 'Orders' }, { timeout: WAIT });
  return {
    lakeview,
    row: await within(table).findByTestId(`order-row-${lakeview.position}`, {}, { timeout: WAIT }),
  };
}

describe('the six steps from the board to the packing list', () => {
  it('walks the board, Why not?, the shortage, Ask the dock, the release review and its approval to the packing list', async () => {
    const user = userEvent.setup();
    const { api } = renderPage('#/', { handoffMs: 200 });
    const today = api.summary().todaysRelease;

    // 1. The board, with "Start here" on Lakeview Supermarket's row.
    const { lakeview, row } = await lakeviewRow(api);
    expect(row).toHaveTextContent('Lakeview Supermarket');
    expect(row).toHaveTextContent('Start here');
    // Under the shortage's line, read in the background: the delivery the rules recommend (today's packs), then the late
    // one, each with the orders it frees and the ready orders it loses, from the shortage's own answer.
    const shortage = await getShortage('se-1-PART001-1');
    const pick = shortage.evidence.inbound.find(
      (s) => !s.pastCommitted && s.eta.slice(0, 10) === shortage.context.planningDate,
    )!;
    const late = shortage.evidence.inbound.find((s) => s.pastCommitted)!;
    const canes = (s: typeof pick) => s.lines.find((l) => l.partId === shortage.shortage.partId)!.quantity;
    const [p, l] = [pick.whatItFrees, late.whatItFrees];
    await waitFor(
      () =>
        expect(screen.getByTestId('shortage-trade-se-1-PART001-1')).toHaveTextContent(
          `Today's ${canes(pick)} packs free ${p.ordersGained} orders, none lost. ` +
            `The late ${canes(late)} free ${l.ordersGained}, but lose ${l.ordersLost} ready orders.`,
        ),
      { timeout: WAIT },
    );

    // 2. "Why not?" on that row opens its answer beside the board.
    await user.click(within(row).getByRole('button', { name: WHY_NOT_NAMED }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?'), {
      timeout: WAIT,
    });
    const evidence = screen.getByTestId('evidence-panel');
    // The window's title is the answer itself, with the order's place in one line under it.
    expect(within(evidence).getByTestId('evidence-answer')).toHaveTextContent(
      'Lakeview Supermarket: short by 4 packs of candy canes',
    );
    expect(within(evidence).getByTestId('evidence-scope')).toHaveTextContent(
      'Queue 93 of 504 · 2 baskets · due Fri 11 Dec',
    );

    // 3. "See the shortage" from the answer opens the shortage with its options.
    await user.click(
      await within(evidence).findByRole('link', { name: 'See the shortage' }, { timeout: WAIT }),
    );
    // The view is drawn whole at once from the answer the board already read, so the first look waits for that work.
    const panel = await screen.findByRole('region', { name: 'Evidence · issue' }, { timeout: WAIT });
    // The title says the state with the shortage; the advice leads the body, then the result: the orders due now
    // before and after, and the gain and cost over all dates, of the recommended shipment and of the late one; then the
    // options with Decide, the product's steps, the packs control, and the rest under four closed headings.
    const heading = await within(panel).findByRole(
      'heading',
      { level: 3, name: 'Candy canes: short. 3 orders due now blocked.' },
      { timeout: WAIT },
    );
    const fix = await within(panel).findByTestId('shortage-fix', {}, { timeout: WAIT });
    expect(within(heading).getByTestId('shortage-state-line')).toHaveTextContent('3 orders due now blocked.');
    const action = within(panel).getByTestId('shortage-action');
    expect(action.parentElement!.firstElementChild).toBe(action);
    const result = within(panel).getByTestId('shortage-result');
    expect(action.nextElementSibling).toBe(result);
    expect(within(result).getByTestId('result-due-now')).toHaveTextContent('94 now, 97 after the receipt');
    const figures = ['result-gained', 'result-lost', 'result-net'].map(
      (id) => within(result).getByTestId(id).querySelector('.cmp-fig')!.textContent,
    );
    expect(figures).toEqual(['+104', '9', '+95']);
    expect(result.nextElementSibling).toContainElement(within(panel).getByTestId('decision-area'));
    const steps = within(panel).getByTestId('product-steps');
    expect(result.nextElementSibling!.nextElementSibling).toBe(steps);
    expect(steps.nextElementSibling).toHaveAttribute('data-testid', 'packs');
    const folds = within(panel).getByTestId('shortage-folds');
    expect(steps.nextElementSibling!.nextElementSibling).toBe(folds);
    expect(within(panel).getByTestId('fold-stock')).toContainElement(
      panel.querySelector('.sh-picture') as HTMLElement,
    );
    expect(within(panel).getByTestId('fold-ranked')).toContainElement(fix);
    expect(within(fix).getByTestId('fix-shipment')).toHaveTextContent(
      /^Shipment from Cocoa Ridge Chocolatiers: 440 packs of candy canes, promised Wed 9 Dec, 2 days late\.$/,
    );
    expect(within(fix).getByTestId('fix-effect-line')).toHaveTextContent(
      /^If it is received: \d+ more orders become ready, and \d+ that are ready now become short of gingerbread cookies, because the gingerbread that keeps long enough for them is now used up by orders ahead of them in the queue\. Net: \d+ more orders ready, \d+ baskets\.$/,
    );

    // 4. "Ask the dock" chosen, then Decide: the decision is recorded, and nothing is released.
    const decide = await within(panel).findByRole('group', { name: 'Decide' }, { timeout: WAIT });
    // The card is chosen first; the one button under the cards decides.
    await user.click(within(panel).getByRole('radio', { name: /Ask the dock/ }));
    await user.click(within(decide).getByRole('button', { name: 'Decide: ask the dock' }));
    const decidedArea = within(panel).getByTestId('decision-area');
    expect(
      await within(decidedArea).findByText(
        /^Decided \d\d:\d\d [A-Z]+: ask the dock about /,
        {},
        { timeout: WAIT },
      ),
    ).toBeInTheDocument();

    // 5. Back on the board, at the board's own address, with Lakeview Supermarket's order still marked and its answer
    // closed (going to the shortage closed it), "Review today's release" opens the review inside the Release region.
    await user.click(screen.getByRole('link', { name: /Back to the board/ }));
    await waitFor(() => expect(window.location.hash).toBe('#/'), { timeout: WAIT });
    await waitFor(
      () =>
        expect(screen.getByTestId(`order-row-${lakeview.position}`)).toHaveAttribute('aria-selected', 'true'),
      { timeout: WAIT },
    );
    expect(screen.queryByTestId('evidence-heading')).toBeNull();
    const releaseRegion = await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT });
    const todays = await within(releaseRegion).findByRole(
      'button',
      { name: `Review today's release (${today.orders} orders)` },
      { timeout: WAIT },
    );
    // The decision is made: the release is the next step now, and its button takes the page's one fill.
    await waitFor(() => expect(todays).toHaveAttribute('data-variant', 'filled'), { timeout: WAIT });
    await user.click(todays);
    const review = await within(region('Release')).findByRole(
      'dialog',
      { name: 'Release review' },
      { timeout: WAIT },
    );
    expect(review).toHaveAttribute('data-testid', 'release-preview');
    expect(review).toHaveTextContent(`${today.orders} orders, ${today.baskets} baskets`);
    expect(review).toHaveTextContent(lakeview.customerName);

    // 6. "Release these 94 orders", then "Packing list" opens the list to print.
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const release = await within(region('Release')).findByTestId('release-rel-1-1', {}, { timeout: WAIT });
    expect(release).toHaveTextContent(`${today.orders} orders released`);
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull(), {
      timeout: WAIT,
    });
    // The board has opened its Released tab: the banner and its "Packing list" are in view, and Lakeview
    // Supermarket's answer is still beside the board.
    const orders = region('Orders');
    await waitFor(
      () =>
        expect(within(orders).getByRole('tab', { name: /^Released\b/ })).toHaveAttribute(
          'aria-selected',
          'true',
        ),
      { timeout: WAIT },
    );
    const banner = await within(orders).findByTestId('released-banner', {}, { timeout: WAIT });
    expect(
      await within(banner).findByTestId('released-packing-list-rel-1-1', {}, { timeout: WAIT }),
    ).toBeVisible();
    expect(within(banner).getByTestId('released-line-rel-1-1')).toHaveTextContent('Release rel-1-1');
    // The Orders region's first line leads with what was just released, out of every order due now.
    expect(within(screen.getByTestId('headline')).getByTestId('board-due-now')).toHaveTextContent(
      'Due now: 94 of 97 orders released, 3 short.',
    );
    expect(window.location.hash).toBe('#/');
    await user.click(within(release).getByRole('link', { name: 'Packing list' }));
    expect(window.location.hash).toBe('#/releases/rel-1-1/packing');
    const totals = await screen.findByTestId('packing-totals', {}, { timeout: WAIT });
    const list = screen.getByTestId('packing-list');
    expect(within(list).getByRole('heading', { name: 'Packing list' })).toBeInTheDocument();
    expect(totals).toHaveTextContent(String(today.orders));
    expect(totals).toHaveTextContent(String(today.baskets));
    expect(within(list).getByRole('button', { name: 'Print' })).toBeInTheDocument();
    expect(within(list).getByTestId('packing-order-1')).toHaveTextContent(':');
    // The product creates the packing task a moment later, and the list then offers its start.
    expect(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT }),
    ).toBeEnabled();
  }, 120_000);
});

describe('the tour over the same steps', () => {
  it('shows the titles in order, each before its target, stands on the sixth by the release, and then points at the receipt', async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('board-summary');
    const card = () => screen.findByRole('region', { name: 'Tour' });
    const targets = TOUR.chapters.flatMap((c) => c.steps).map((step) => step.target);
    /**
     * The card shows this title, and the section its step points at is on the page. Outside a dialog the card stands
     * just before that section; inside the release review it sits in the review's own dock. Only a card placed where
     * its section is now counts: one still in a dialog that is closing, or by a section that has since moved, is about
     * to be placed again, and a press on its Next would be lost with it.
     */
    const at = async (n: number) => {
      let target: Element | null = null;
      await waitFor(
        async () => {
          const c = await card();
          expect(c.isConnected).toBe(true);
          expect(within(c).getByRole('heading', { name: shownTitle(TOUR_TITLES[n]) })).toBeInTheDocument();
          expect(within(c).getByText(`The tour: step ${n + 1} of 7`)).toBeInTheDocument();
          target = document.querySelector(`[data-kit-tour="${targets[n]}"]`);
          expect(target).not.toBeNull();
          const dialog = target!.closest('[role="dialog"]');
          if (dialog) expect(dialog.contains(c)).toBe(true);
          // A card in the flow stands just before its section; a bubble, in its own container, rings it or a row inside it.
          else if (c.closest('[data-kit-tour-bubble]')) expect(target!.contains(standsBy(c))).toBe(true);
          else expect(standsBy(c)).toBe(target);
          // Never inside a table: its scroll box would cut the card off and cover its buttons.
          expect(c.closest('table')).toBeNull();
        },
        { timeout: 12_000 },
      );
      return target! as HTMLElement;
    };

    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    await at(0);
    for (let n = 1; n < 6; n += 1) {
      // Next waits while the shortage is analysed (the third and fourth cards say so): it is pressed once it can be.
      await waitFor(async () => expect(within(await card()).getByTestId('kit-tour-forward')).toBeEnabled(), {
        timeout: WAIT,
      });
      await user.click(within(await card()).getByTestId('kit-tour-forward'));
      await at(n);
    }
    // The fifth card's Next pressed Review today's release: the sixth step stands by the Release button in the review.
    await waitFor(async () => expect(await at(5)).toHaveTextContent('Release these 94 orders'), {
      timeout: 12_000,
    });
    // With the review put away, the sixth step stands by the release the person approves: on the line that asks for it.
    await user.click(
      within(await screen.findByRole('dialog', { name: 'Release review' })).getByRole('button', {
        name: 'Discard this preview',
      }),
    );
    await waitFor(
      async () => expect(await at(5)).toHaveTextContent('For this step of the tour: open Review'),
      {
        timeout: 12_000,
      },
    );
    const waiting = await at(5);
    expect(waiting).toHaveAttribute('data-kit-tour', 'release-next');
    // The card stands above the button it asks the person to press, not below it.
    expect(within(waiting).getByRole('button', { name: /^Review today's release/ })).toBeInTheDocument();
    expect(window.location.hash).toBe('#/');

    // Then on the Release button in the review, then on the new release's "Packing list".
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    await waitFor(async () => expect(await at(5)).toHaveTextContent('Release these 94 orders'), {
      timeout: 12_000,
    });
    await user.click(
      within(await screen.findByRole('dialog', { name: 'Release review' })).getByRole('button', {
        name: /^Release these [\d,]+ orders$/,
      }),
    );
    // Once released, the card stands above the whole release box, so the release's own lines show under it, with the
    // new release's "Packing list" among them.
    await waitFor(
      async () => {
        const c = await card();
        expect(within(c).getByRole('heading', { name: TOUR_TITLES[5] })).toBeInTheDocument();
        expect(within(c).getByText('The tour: step 6 of 7')).toBeInTheDocument();
        // The bubble rings the whole release box.
        expect(c.closest('[data-kit-tour-bubble]')).not.toBeNull();
        const placed = standsBy(c) as HTMLElement;
        expect(placed).toHaveAttribute('data-kit-tour', 'release');
        const target = within(placed).getByRole('link', { name: 'Packing list' }).closest('[data-kit-tour]');
        expect(target).toHaveAttribute('data-kit-tour', 'release-next');
      },
      { timeout: 12_000 },
    );
    // Exactly one element is the sixth step's target at a time.
    expect(document.querySelectorAll('[data-kit-tour="release-next"]')).toHaveLength(1);

    // The seventh: the shortage, whose "See the shortage" leads to the shipments and their "Record receipt".
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    const shortage = await at(6);
    expect(shortage).toHaveAttribute('data-kit-tour', 'receipt-next');
    expect(within(shortage).getByRole('link', { name: 'See the shortage' })).toBeInTheDocument();
    expect(document.querySelectorAll('[data-kit-tour="receipt-next"]')).toHaveLength(1);
  }, 60_000);
});

describe('an expired workspace, a reset and a failed packing start', () => {
  it('starts a fresh workspace by itself once the workspace has expired, and shows the board with one quiet line', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await screen.findByTestId('board-summary');
    api.expire();
    await user.click(within(region('Orders')).getByRole('tab', { name: /^Released\b/ }));
    const line = await screen.findByTestId('fresh-workspace', {}, { timeout: 20_000 });
    expect(line).toHaveTextContent(
      'Your earlier demo workspace was no longer here, so this is a fresh one. Nothing from before is kept.',
    );
    expect(screen.getByTestId('fresh-workspace-status')).toHaveAttribute('role', 'status');
    expect(await screen.findByTestId('board-summary', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(window.location.hash).toBe('#/');
    // No notice and no Start again were ever needed.
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Start again' })).toBeNull();
    await user.click(within(line).getByRole('button', { name: 'Dismiss' }));
    expect(screen.queryByTestId('fresh-workspace')).toBeNull();
    expect(screen.getByTestId('board-summary')).toBeInTheDocument();
  }, 60_000);

  it('shows the notice and the refusal only when the fresh workspace cannot be made, and the board again after "Start again"', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await screen.findByTestId('board-summary');
    refuseStarts(1, demoFull);
    api.expire();
    await user.click(within(region('Orders')).getByRole('tab', { name: /^Released\b/ }));
    const notice = await screen.findByTestId('workspace-expired', {}, { timeout: 20_000 });
    expect(notice).toHaveTextContent(
      'This demo workspace is no longer here: each one lasts 24 hours at most, and a clean restart of the demo ends them all. Nothing you did is kept.',
    );
    expect(screen.getByTestId('start-again-error')).toHaveTextContent(DEMO_FULL);
    expect(screen.queryByRole('region', { name: 'Orders' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Take the tour' })).toBeNull();
    await user.click(within(notice).getByRole('button', { name: 'Start again' }));
    expect(await screen.findByTestId('board-summary', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
  }, 60_000);

  it('resets the workspace from the header after asking, and returns to the board with nothing released', async () => {
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('button', { name: /^Review today's release/ }));
    const review = await screen.findByRole('dialog', { name: 'Release review' });
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await screen.findByTestId('release-rel-1-1', {}, { timeout: 20_000 });

    await user.click(screen.getByRole('button', { name: 'Reset this workspace' }));
    const confirm = await screen.findByRole('dialog', { name: 'Reset this workspace?' });
    await user.click(within(confirm).getByRole('button', { name: 'Reset this workspace' }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Reset this workspace?' })).toBeNull(), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe('#/');
    expect(
      await screen.findByText(
        'No release yet. To release only some orders, tick them first.',
        {},
        { timeout: 20_000 },
      ),
    ).toBeInTheDocument();
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('0 released.'));
    expect(await screen.findByTestId('header-reset-time')).toHaveTextContent(/^Reset \d\d:\d\d [A-Z]{3,4}$/);
  }, 60_000);

  it('drops the ticked orders on a reset, with the rest of the old generation', async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    // The ready orders from queue 1 are folded on the first screen: they are shown first.
    await user.click(await screen.findByRole('button', { name: 'Show them' }, { timeout: 20_000 }));
    await user.click(await screen.findByTestId('select-order-1'));
    expect(await screen.findByTestId('preview-selected')).toHaveTextContent(
      'Review only the ticked order (1)',
    );
    await user.click(screen.getByRole('button', { name: 'Reset this workspace' }));
    const confirm = await screen.findByRole('dialog', { name: 'Reset this workspace?' });
    await user.click(within(confirm).getByRole('button', { name: 'Reset this workspace' }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Reset this workspace?' })).toBeNull(), {
      timeout: 20_000,
    });
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('0 released.'));
    expect(screen.queryByTestId('preview-selected')).toBeNull();
    expect(screen.getByTestId('select-order-1')).not.toBeChecked();
  }, 60_000);

  it('says why a packing start failed and offers the start again', async () => {
    const user = userEvent.setup();
    renderPage('#/', { handoffMs: 100, packingStartMs: 100, packingStartOutcome: 'failed' });
    await user.click(await screen.findByRole('button', { name: /^Review today's release/ }));
    const review = await screen.findByRole('dialog', { name: 'Release review' });
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const release = await screen.findByTestId('release-rel-1-1', {}, { timeout: 20_000 });
    await user.click(within(release).getByRole('link', { name: 'Packing list' }));
    await screen.findByTestId('packing-totals', {}, { timeout: 20_000 });
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(await screen.findByTestId('packing-error', {}, { timeout: 20_000 })).toHaveTextContent(
      'The product did not mark the packing task started.',
    );
    await act(async () => {});
    expect(screen.getByRole('button', { name: 'Mark packing started' })).toBeEnabled();
  }, 60_000);
});
