import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { readFileSync } from 'node:fs';
import { useEffect, useState, type ReactNode } from 'react';
import { HashRouter } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import extrasText from '../../../../tests/reference/extras.json?raw';
import { approveRelease, BUSY_WAITS_MS, newAction, previewRelease } from '@/api/client';
import { createQueryClient, useResetWorkspace } from '@/api/hooks';
import type { BoardRow } from '@/api/types';
import * as W from '@/api/words';
import { createMockApi, type MockOptions } from '@/devmock/api';
import { gate } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { TourProvider, tourKey, useTourContext, type TourStore } from '@/kit/tour';
import { APPROVE_STEP, TOUR, TOUR_ROUTE } from '@/tour';
import { axeViolations } from '@/test/a11y';
import { ReleasePanel } from './ReleasePanel';
import * as R from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const extras = JSON.parse(extrasText);
const after = extras.afterReleaseOfDueNow as {
  releasedOrders: number;
  releasedBaskets: number;
  reservedLots: number;
  reservedUnitsByPart: Record<string, number>;
};
const takes = extras.dueNowReleaseTakes as Record<string, { units: number; lotCount: number }>;

type Intercept = (request: Request) => Response | null;

/** The Release region on the development mock; `intercept` may answer a request in the mock's place. */
function renderRegion(
  options: MockOptions = {},
  intercept: Intercept = () => null,
  rows: BoardRow[] = [],
  wrap: (page: ReactNode) => ReactNode = (page) => page,
) {
  const api = createMockApi({ analysisMs: 50, decisionMs: 50, ...options });
  const calls: Request[] = [];
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : input.url;
    const request = new Request(url, init);
    calls.push(request.clone());
    return Promise.resolve(intercept(request.clone()) ?? api.handle(request));
  });
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  function Region() {
    const [selected, setSelected] = useState(() => new Map(rows.map((r) => [r.orderId, r])));
    return (
      <main>
        <section aria-labelledby="release-heading">
          <h2 id="release-heading">{W.RELEASE}</h2>
          <ReleasePanel selected={selected} onReleased={() => setSelected(new Map())} />
        </section>
      </main>
    );
  }
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={createQueryClient()}>
        <HashRouter>{wrap(<Region />)}</HashRouter>
      </QueryClientProvider>
    </MantineProvider>,
  );
  const approvals = () =>
    calls.filter((c) => c.method === 'POST' && new URL(c.url).pathname.endsWith('/releases'));
  const previews = () => calls.filter((c) => new URL(c.url).pathname.endsWith('/releases/preview'));
  return { api, calls, approvals, previews };
}

const region = () => screen.getByRole('region', { name: 'Release' });

async function openToday(user = userEvent.setup()) {
  const button = await within(region()).findByRole(
    'button',
    { name: "Review today's release (94 orders)" },
    { timeout: 20_000 },
  );
  await user.click(button);
  const dialog = await within(region()).findByRole('dialog', { name: 'Release review' });
  return { user, button, dialog };
}

const answer = (status: number, code: string, message: string, details: unknown = null, headers = {}) =>
  new Response(JSON.stringify({ code, message, correlationId: 'c-test', details }), {
    status,
    headers: { 'Content-Type': 'application/json', ...headers },
  });

describe('the line under the release button', () => {
  it('says only the ticked orders are in the preview once orders are ticked, and how to pick some before', async () => {
    const ticked = (id: string) => ({ orderId: id }) as BoardRow;
    renderRegion({}, () => null, [ticked('o-1'), ticked('o-2')]);
    expect(await within(region()).findByTestId('release-hint', {}, { timeout: 20_000 })).toHaveTextContent(
      /^Only the 2 ticked orders are in this preview\. Nothing is released yet\.$/,
    );
    expect(within(region()).queryByText(W.NO_RELEASE_YET)).toBeNull();
    expect(W.tickedPreviewLine(1)).toBe(
      'Only the 1 ticked order is in this preview. Nothing is released yet.',
    );
  });

  it('says how to release only some orders while none is ticked', async () => {
    renderRegion();
    expect(await within(region()).findByTestId('release-hint', {}, { timeout: 20_000 })).toHaveTextContent(
      W.NO_RELEASE_YET,
    );
  });
});

describe('the release review of the orders due now', () => {
  it('shows the reference figures by key inside the Release region, and reserves nothing by opening', async () => {
    const { approvals } = renderRegion();
    const { dialog } = await openToday();
    // The elements the thin slice reads, all inside region "Release".
    const preview = within(region()).getByTestId('release-preview');
    expect(preview).toContainElement(dialog.querySelector('h3'));
    expect(within(preview).getByTestId('release-review-totals')).toHaveTextContent(
      W.previewTotals({
        orders: after.releasedOrders,
        baskets: after.releasedBaskets,
        units: Object.values(after.reservedUnitsByPart).reduce((n, u) => n + u, 0),
        lots: after.reservedLots,
      }),
    );
    expect(within(preview).getByTestId('release-review-totals')).toHaveTextContent(
      '94 orders, 116 baskets; 813 units will be reserved from 23 lots',
    );
    expect(within(preview).getByRole('button', { name: 'Release these 94 orders' })).toBeEnabled();

    // By ingredient: each part's units and lots as the reference takes them, then the total.
    const parts = within(dialog).getByRole('table', { name: R.BY_INGREDIENT });
    for (const [partId, take] of Object.entries(takes)) {
      const cells = within(within(parts).getByTestId(`release-review-part-${partId}`)).getAllByRole('cell');
      expect(cells[0]).toHaveTextContent(String(after.reservedUnitsByPart[partId]));
      expect(cells[0]).toHaveTextContent(String(take.units));
      expect(cells[1]).toHaveTextContent(String(take.lotCount));
    }
    expect(within(parts).getByTestId('release-review-parts-total')).toHaveTextContent('Total8132394');
    expect(within(parts).getByTestId('release-review-part-PART001')).toHaveTextContent('Candy Canes');

    // By order: the first 9 in queue order, then all of them on request.
    const orders = within(dialog).getByRole('table', { name: /Orders, in queue order/ });
    expect(within(dialog).getByText('(first 9 of 94)')).toBeInTheDocument();
    expect(within(orders).getAllByRole('row')).toHaveLength(10);
    expect(within(orders).getByTestId('release-review-order-1')).toHaveTextContent('1Hearthside Gifts165');
    expect(within(orders).getByTestId('release-review-order-2')).toHaveTextContent('2Evergreen Grocers187');
    expect(within(orders).getByTestId('release-review-order-3')).toHaveTextContent(
      '3Hilltop General Store165',
    );
    await userEvent
      .setup()
      .click(within(dialog).getByRole('button', { name: 'Show all 94 orders and their lots' }));
    expect(within(orders).getAllByRole('row')).toHaveLength(95);

    // The three orders left out, with their queue positions; the rules; the time left and the note.
    const excluded = within(dialog).getByTestId('release-review-excluded');
    // Each says short of what, from the ingredient its row names.
    expect(excluded).toHaveTextContent('92 Main Street Market (short of candy canes)');
    expect(excluded).toHaveTextContent('93 Lakeview Supermarket (short of candy canes)');
    expect(excluded).toHaveTextContent('95 Riverbend Pharmacy (short of candy canes)');
    const rules = within(dialog).getByRole('list', { name: 'Rules in force' });
    expect(rules).toHaveTextContent('Calculated on the snapshot of Fri 11 Dec 2026 (supplied data)');
    expect(rules).toHaveTextContent('Priority: committed ship date, then date placed');
    expect(await within(rules).findByText(/^Lots expiring after .+ \(\d+ days\)$/)).toBeInTheDocument();
    expect(within(dialog).getByRole('timer')).toHaveTextContent(/^Preview valid for 1[45]:\d\d$/);
    // With time in hand the clock is quiet: not amber.
    expect(within(dialog).getByRole('timer')).not.toHaveAttribute('data-soon');
    expect(dialog).toHaveTextContent('The preview holds for 15 minutes; after that, review again.');
    // The box says two sentences, what releasing does and until when it can be undone; the rest is the foot's note.
    expect(within(dialog).getByTestId('release-review-approving')).toHaveTextContent(
      /^Releasing reserves this stock for these orders in one step and asks Supply Chain Orchestrator to open one packing task\. ?You can cancel a release until packing is marked started\.$/,
    );
    expect(dialog).toHaveTextContent('Nothing is shipped and no production is posted.');
    // The four figures stand as tiles, each over its unit; what is left out follows them directly, before the rules.
    const tiles = within(dialog).getByTestId('release-review-tiles');
    expect([...tiles.querySelectorAll('.release-total')].map((t) => t.textContent)).toEqual([
      '94orders',
      '116baskets',
      '813units to reserve',
      '23lots',
    ]);
    // Each figure's word has one small icon before it, its own, hidden from a screen reader like the strip itself.
    const icons = [...tiles.querySelectorAll('.release-total')].map((tile) => {
      const found = tile.querySelectorAll('svg');
      expect(found).toHaveLength(1);
      expect(found[0]).toHaveAttribute('aria-hidden', 'true');
      expect(found[0].parentElement).toHaveClass('release-total-label');
      expect(found[0].nextSibling?.nodeType).toBe(Node.TEXT_NODE);
      return found[0].getAttribute('class');
    });
    expect(new Set(icons).size).toBe(4);
    expect(tiles).toHaveAttribute('aria-hidden', 'true');
    const leftOut = within(dialog).getByTestId('release-review-excluded');
    // With nothing on the page to open an order's Why not?, the left-out orders are words, not controls.
    expect(within(leftOut).queryAllByRole('button')).toHaveLength(0);
    expect(tiles.compareDocumentPosition(leftOut) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(leftOut.compareDocumentPosition(rules) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // Before the release, until when it can be undone: the packing list offers Cancel release until packing starts.
    expect(within(dialog).getByTestId('release-review-cancel')).toHaveTextContent(
      /^You can cancel a release until packing is marked started\.$/,
    );
    expect(within(dialog).getByTestId('release-review-approving')).toContainElement(
      within(dialog).getByTestId('release-review-cancel'),
    );
    expect(dialog).toHaveTextContent(W.WHOLE_ORDERS);
    expect(dialog).toHaveTextContent(W.NO_PACKING_RECORD);

    expect(approvals()).toHaveLength(0);
    expect(await axeViolations()).toEqual([]);
  }, 60_000);

  it('approves once with one key, then shows the release with its packing list and moves the focus there', async () => {
    const { approvals } = renderRegion();
    const { user, dialog } = await openToday();
    expect(within(region()).getByTestId('release-approve').parentElement).toHaveAttribute(
      'data-kit-tour',
      'release-next',
    );
    const approve = within(dialog).getByRole('button', { name: 'Release these 94 orders' });
    await user.dblClick(approve);
    const line = await within(region()).findByTestId('release-rel-1-1');
    expect(line).toHaveTextContent('94 orders released, 116 baskets; 813 units reserved from 23 lots.');
    // Who approved, in the approver's words without a name; the release's and the packing task's ids are not here.
    expect(line).toHaveTextContent(/Released \d\d:\d\d [A-Z]{3,4} on this installation/);
    expect(line).not.toHaveTextContent('rel-1-1');
    expect(line).not.toHaveTextContent(/task/i);
    expect(line).toHaveTextContent('Nothing is shipped and no production is posted.');
    await waitFor(() => expect(within(region()).queryByRole('dialog')).not.toBeInTheDocument());
    const keys = new Set(approvals().map((c) => c.headers.get('Idempotency-Key')));
    expect(keys.size).toBe(1);
    expect(approvals().length).toBeGreaterThanOrEqual(1);
    const link = within(line).getByRole('link', { name: 'Packing list' });
    expect(link).toHaveAttribute('href', '#/releases/rel-1-1/packing');
    await waitFor(() => expect(link).toHaveFocus());
    // The tour's sixth target has moved from the button to the new release's packing list, and only one carries it.
    expect(document.querySelectorAll('[data-kit-tour="release-next"]')).toHaveLength(1);
    expect(link.parentElement).toHaveAttribute('data-kit-tour', 'release-next');
    // Today's orders are released: the button gives way to the line that says so.
    expect(await within(region()).findByTestId('todays-release-approved')).toBeInTheDocument();
  });

  it('sends an approval answered busy again by itself with the same key, and shows no refusal', async () => {
    let busy = true;
    const { approvals } = renderRegion({}, (r) => {
      if (busy && r.method === 'POST' && new URL(r.url).pathname.endsWith('/releases')) {
        busy = false;
        return answer(503, 'workspace_busy', 'The workspace is busy; try again.', null, {
          'Retry-After': '1',
        });
      }
      return null;
    });
    const { user, dialog } = await openToday();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await within(region()).findByTestId('release-rel-1-1', {}, { timeout: 10_000 });
    expect(screen.queryByTestId('release-review-error')).toBeNull();
    expect(approvals()).toHaveLength(2);
    expect(approvals()[0].headers.get('Idempotency-Key')).toBe(approvals()[1].headers.get('Idempotency-Key'));
  }, 30_000);

  it('sends the same key again when "Try again" follows a workspace that stayed busy', async () => {
    // The page's own tries are answered busy, each a second after the one before: then it says so.
    let busy = 1 + BUSY_WAITS_MS.length;
    const { approvals } = renderRegion({}, (r) => {
      if (busy > 0 && r.method === 'POST' && new URL(r.url).pathname.endsWith('/releases')) {
        busy -= 1;
        return answer(503, 'workspace_busy', 'The workspace is busy; try again.', null, {
          'Retry-After': '1',
        });
      }
      return null;
    });
    const { user, dialog } = await openToday();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const error = await within(dialog).findByTestId('release-review-error', {}, { timeout: 15_000 });
    expect(error).toHaveTextContent('The workspace is busy; try again.');
    await user.click(within(error).getByRole('button', { name: 'Try again' }));
    await within(region()).findByTestId('release-rel-1-1');
    expect(approvals()).toHaveLength(2 + BUSY_WAITS_MS.length);
    for (const sent of approvals())
      expect(sent.headers.get('Idempotency-Key')).toBe(approvals()[0].headers.get('Idempotency-Key'));
  }, 40_000);
});

describe('an approval whose answer is lost', () => {
  it('does not say nothing was reserved, shows the release it made, and says the orders are released, sending it once', async () => {
    let lose = true;
    let mock: ReturnType<typeof createMockApi> | null = null;
    const { api, approvals } = renderRegion({}, (r) => {
      if (lose && r.method === 'POST' && new URL(r.url).pathname.endsWith('/releases')) {
        lose = false;
        // The release is made, then the answer never reaches the page.
        return mock!.handle(r).then(() => Promise.reject(new TypeError('Failed to fetch'))) as never;
      }
      return null;
    });
    mock = api;
    const { user, dialog } = await openToday();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    // No answer is no refusal: the review leaves, and the region reads the releases again and shows the one the
    // approval made, with a sentence that says so.
    await waitFor(() => expect(within(region()).queryByRole('dialog')).not.toBeInTheDocument());
    expect(region()).not.toHaveTextContent('Nothing was reserved');
    await within(region()).findByTestId('release-rel-1-1');
    await waitFor(() =>
      expect(within(region()).getByTestId('release-lost')).toHaveTextContent(
        'No answer came, but the orders are released.',
      ),
    );
    expect(approvals()).toHaveLength(1);
    expect(
      (await api.handle(new Request('http://localhost/contrast/api/v1/releases')).then((x) => x.json()))
        .items,
    ).toHaveLength(1);
  });

  it('keeps the review open while the approval is on its way: Discard is off and Escape does nothing', async () => {
    let release: (() => void) | null = null;
    let mock: ReturnType<typeof createMockApi> | null = null;
    const { api } = renderRegion({}, (r) => {
      if (r.method === 'POST' && new URL(r.url).pathname.endsWith('/releases'))
        return new Promise<Response>((done) => (release = () => done(mock!.handle(r)))) as never;
      return null;
    });
    mock = api;
    const { user, dialog } = await openToday();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(() => expect(release).not.toBeNull());
    expect(within(dialog).getByTestId('release-discard')).toBeDisabled();
    await user.keyboard('{Escape}');
    expect(within(region()).getByRole('dialog', { name: 'Release review' })).toBeInTheDocument();
    release!();
    const line = await within(region()).findByTestId('release-rel-1-1');
    await waitFor(() => expect(within(line).getByRole('link', { name: 'Packing list' })).toHaveFocus());
  });
});

describe("the review's refusals, each with what to do next", () => {
  it('a stale preview: the differences, the Release button off, and "Review again" asks for a new preview', async () => {
    const { api, previews } = renderRegion();
    const { user, dialog } = await openToday();
    const first = api.rows().find((r) => r.position === 1)!;
    api.staleApproval([{ orderId: first.orderId, change: 'state_changed', before: 'ready', after: 'short' }]);
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const stale = await within(dialog).findByTestId('release-review-stale');
    expect(stale).toHaveTextContent('The plan changed since this preview');
    expect(stale).toHaveTextContent('Hearthside Gifts: was ready, now short.');
    expect(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ })).toBeDisabled();
    api.staleApproval(null);
    await user.click(within(stale).getByRole('button', { name: 'Review again' }));
    await waitFor(() => expect(within(dialog).queryByTestId('release-review-stale')).not.toBeInTheDocument());
    expect(previews()).toHaveLength(2);
    expect(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ })).toBeEnabled();
  });

  it('a preview the server holds expired: the timed-out words and "Review again"', async () => {
    let shift = 0;
    const { previews } = renderRegion({ now: () => Date.now() + shift });
    const { user, dialog } = await openToday();
    shift = 16 * 60_000;
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const stale = await within(dialog).findByTestId('release-review-stale');
    expect(stale).toHaveTextContent('This preview has expired; review again.');
    expect(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ })).toBeDisabled();
    shift = 0;
    await user.click(within(stale).getByRole('button', { name: 'Review again' }));
    await waitFor(() => expect(within(dialog).queryByTestId('release-review-stale')).not.toBeInTheDocument());
    expect(previews()).toHaveLength(2);
  });

  it('already released elsewhere: the answer, that nothing new was reserved, and the release in the region', async () => {
    renderRegion();
    const { user, dialog } = await openToday();
    // Another tab approves the same orders first.
    const other = await previewRelease({ selection: 'due_now' });
    await approveRelease(other.previewToken, newAction());
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const error = await within(dialog).findByTestId('release-review-error');
    expect(error).toHaveTextContent('An order you chose is already released.');
    expect(error).toHaveTextContent(R.ALREADY_RELEASED_NEXT);
    await user.click(within(dialog).getByRole('button', { name: 'Discard this preview' }));
    expect(await within(region()).findByTestId('release-rel-1-1')).toBeInTheDocument();
  });

  it('a limit of the demo: the answer and that nothing was reserved', async () => {
    renderRegion({}, (r) =>
      r.method === 'POST' && new URL(r.url).pathname.endsWith('/releases')
        ? answer(
            429,
            'quota_exceeded',
            'A limit of this demo has been reached.',
            { limit: 'releases', value: 10 },
            {
              'Retry-After': '300',
            },
          )
        : null,
    );
    const { user, dialog } = await openToday();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const error = await within(dialog).findByTestId('release-review-error');
    expect(error).toHaveTextContent('A limit of this demo has been reached.');
    expect(error).toHaveTextContent('Nothing was reserved. Close this review and try again later.');
    expect(within(region()).getByText(W.NO_RELEASE_YET)).toBeInTheDocument();
  });

  it("a preview refused because nothing is ready: the answer's words in the region", async () => {
    renderRegion({}, (r) =>
      new URL(r.url).pathname.endsWith('/releases/preview')
        ? answer(
            409,
            'invalid_state',
            'None of the chosen orders is ready, so there is nothing to release.',
            {
              state: 'nothing_ready',
            },
          )
        : null,
    );
    const user = userEvent.setup();
    await user.click(
      await within(region()).findByRole(
        'button',
        { name: "Review today's release (94 orders)" },
        { timeout: 20_000 },
      ),
    );
    expect(await within(region()).findByTestId('preview-error')).toHaveTextContent(
      'None of the chosen orders is ready, so there is nothing to release.',
    );
    expect(within(region()).queryByRole('dialog')).not.toBeInTheDocument();
  });
});

describe('the keyboard and the clock', () => {
  it('moves the focus in, keeps it there, leaves on Escape and gives it back to the opener; nothing is sent', async () => {
    const { approvals } = renderRegion();
    const user = userEvent.setup();
    const button = await within(region()).findByRole(
      'button',
      { name: "Review today's release (94 orders)" },
      { timeout: 20_000 },
    );
    button.focus();
    await user.keyboard('{Enter}');
    const dialog = await within(region()).findByRole('dialog', { name: 'Release review' });
    await waitFor(() => expect(dialog).toContainElement(document.activeElement as HTMLElement));
    const reached = new Set<string>();
    for (let i = 0; i < 8; i += 1) {
      await user.tab();
      expect(dialog).toContainElement(document.activeElement as HTMLElement);
      reached.add(document.activeElement?.textContent ?? '');
    }
    expect(reached).toContain('Show all 94 orders and their lots');
    expect(reached).toContain('Discard this preview');
    expect(reached).toContain('Release these 94 orders');
    await user.keyboard('{Escape}');
    await waitFor(() => expect(within(region()).queryByRole('dialog')).not.toBeInTheDocument());
    await waitFor(() => expect(button).toHaveFocus());
    expect(approvals()).toHaveLength(0);
    expect(within(region()).getByText(W.NO_RELEASE_YET)).toBeInTheDocument();

    // "Discard this preview" leaves the same way.
    await user.keyboard('{Enter}');
    const again = await within(region()).findByRole('dialog', { name: 'Release review' });
    await user.click(within(again).getByRole('button', { name: 'Discard this preview' }));
    await waitFor(() => expect(within(region()).queryByRole('dialog')).not.toBeInTheDocument());
    await waitFor(() => expect(button).toHaveFocus());
    expect(approvals()).toHaveLength(0);
  });

  it("counts down from the answer's expiry and turns the Release button off at zero", async () => {
    // The mock's clock runs 892 s behind, so its preview of 900 s expires eight seconds after the page receives it:
    // room for a busy machine to open the review before it ends.
    renderRegion({ now: () => Date.now() - 892_000 });
    const { dialog } = await openToday();
    const timer = within(dialog).getByRole('timer');
    const left = (text: string | null) => Number(/^Preview valid for 00:(\d\d)$/.exec(text ?? '')?.[1]);
    const first = left(timer.textContent);
    expect(first).toBeLessThanOrEqual(8);
    // In its last two minutes the clock turns amber.
    expect(timer).toHaveAttribute('data-soon', 'true');
    // It counts down: a later second is shown before the end.
    await waitFor(() => expect(left(timer.textContent)).toBeLessThan(first), { timeout: 20_000 });
    await waitFor(() => expect(timer).toHaveTextContent('This preview has expired; review again.'), {
      timeout: 20_000,
    });
    expect(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ })).toBeDisabled();
    expect(within(dialog).getByTestId('release-review-stale')).toHaveTextContent('Review again');
    await act(() => Promise.resolve());
  });
});

describe("the tour's sixth step", () => {
  it('points at one element at a time: the waiting line, then the Release button, then the packing list', async () => {
    localStorage.setItem(
      tourKey(),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: APPROVE_STEP, completed: [], dismissed: false }),
    );
    let store: TourStore | null = null;
    function OpenStep() {
      const ctx = useTourContext();
      useEffect(() => {
        store = ctx.store;
        ctx.store.getState().resume();
      }, [ctx]);
      return null;
    }
    renderRegion(
      {},
      () => null,
      [],
      (page) => (
        <TourProvider tour={TOUR} welcomeTitle={W.TAKE_THE_TOUR} autoWelcome={false} location="/">
          <OpenStep />
          {page}
        </TourProvider>
      ),
    );
    const holders = () => document.querySelectorAll('[data-kit-tour="release-next"]');
    const wait = await within(region()).findByTestId('release-tour-wait');
    expect(wait).toHaveTextContent(R.TOUR_ASKS);
    expect(wait).toHaveAttribute('role', 'status');
    expect(holders()).toHaveLength(1);
    const opened = store!.getState().openedAt;

    const { user, dialog } = await openToday();
    expect(within(region()).queryByTestId('release-tour-wait')).not.toBeInTheDocument();
    expect(holders()).toHaveLength(1);
    expect(within(dialog).getByTestId('release-approve').parentElement).toHaveAttribute(
      'data-kit-tour',
      'release-next',
    );
    // The step is opened again, so its card is placed by its new target.
    await waitFor(() => expect(store!.getState().openedAt).toBeGreaterThan(opened));
    expect(store!.getState().progress.at).toBe(APPROVE_STEP);

    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    const link = await within(region()).findByTestId('release-rel-1-1-packing-list');
    await waitFor(() => expect(link.parentElement).toHaveAttribute('data-kit-tour', 'release-next'));
    expect(holders()).toHaveLength(1);
  });

  it('offers the tour its dock only while the review is open, never while it fades out after the approval', async () => {
    renderRegion();
    const { user, dialog } = await openToday();
    expect(within(dialog).getByTestId('kit-tour-dock')).toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    // The moment the new release's line is drawn the review has closed: a card placed now belongs on the page, by
    // its "Packing list", not in a dialog that is on its way out and would carry the card off with it.
    await within(region()).findByTestId('release-rel-1-1-packing-list');
    expect(screen.queryByTestId('kit-tour-dock')).toBeNull();
  });
});

describe('while the workspace is reset', () => {
  it("turns today's release off, and on again once the reset has answered", async () => {
    function ResetButton() {
      const reset = useResetWorkspace();
      return (
        <button type="button" onClick={() => reset.mutate(newAction())}>
          reset for the test
        </button>
      );
    }
    // The reset's answer waits until the button has been seen off.
    const resetAnswer = gate();
    renderRegion(
      { delayMs: (path) => (path === '/workspace/reset' ? resetAnswer.closed : 0) },
      () => null,
      [],
      (page) => (
        <>
          <ResetButton />
          {page}
        </>
      ),
    );
    const user = userEvent.setup();
    const today = await within(region()).findByRole(
      'button',
      { name: "Review today's release (94 orders)" },
      { timeout: 20_000 },
    );
    expect(today).toBeEnabled();
    await user.click(screen.getByRole('button', { name: 'reset for the test' }));
    // From the press nothing of the workspace that ends is offered: the box says the plan is made again.
    await waitFor(() => expect(today).not.toBeInTheDocument());
    expect(within(region()).getByTestId('todays-release-planning')).toHaveTextContent('Planning again.');
    resetAnswer.open();
    await waitFor(() =>
      expect(
        within(region()).getByRole('button', { name: "Review today's release (94 orders)" }),
      ).toBeEnabled(),
    );
  });
});

describe("the release review's total row", () => {
  it('lies in the table after its last row, never held over the rows as they scroll', () => {
    // Every rule of the review's style sheet (web/ is where the tests run) that names the total row.
    const releaseCss = readFileSync('src/panels/release/release.css', 'utf8');
    const rules = [...releaseCss.matchAll(/([^{}]+)\{([^}]*)\}/g)].filter(([, selector]) =>
      selector.includes('.release-parts-total'),
    );
    expect(rules.length).toBeGreaterThan(0);
    for (const [, selector, body] of rules)
      expect(`${selector.trim()} ${body}`).not.toMatch(/position:\s*sticky/);
  });
});

/** Every rule of the review's style sheet as [selectors, declarations], the rules inside a media query included. */
function releaseRules(): [string[], string][] {
  const css = readFileSync('src/panels/release/release.css', 'utf8')
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/@media[^{]*\{/g, '');
  return [...css.matchAll(/([^{}]+)\{([^}]*)\}/g)].map(([, selectors, body]) => [
    selectors.split(',').map((x) => x.trim()),
    body,
  ]);
}

const matches = (element: Element, selector: string) => {
  try {
    return element.matches(selector);
  } catch {
    return false;
  }
};

/** The review's ingredient table, its head's cells and its total row, once the review shows `orders` orders. */
async function partsTable(orders: number) {
  const dialog = await within(region()).findByRole('dialog', { name: 'Release review' });
  await waitFor(() =>
    expect(within(dialog).getByRole('button', { name: W.releaseThese(orders) })).toBeInTheDocument(),
  );
  const parts = within(dialog).getByRole('table', { name: R.BY_INGREDIENT });
  const head = [...parts.querySelectorAll('thead tr > *')];
  const rows = [...parts.querySelectorAll('tbody tr')];
  const total = within(parts).getByTestId('release-review-parts-total');
  const tiles = [
    ...within(dialog).getByTestId('release-review-tiles').querySelectorAll('.release-total-figure'),
  ];
  return { parts, head, rows, total, figures: tiles.map((t) => t.textContent) };
}

describe("the release review's total, a row of its table", () => {
  async function holds(orders: number) {
    const { parts, head, rows, total, figures } = await partsTable(orders);
    // The last row of the table's body, after every ingredient's row, in the same table.
    expect(rows.length).toBeGreaterThan(1);
    expect(rows.at(-1)).toBe(total);
    expect(total.closest('table')).toBe(parts);
    // One cell per column: its name under the ingredients, then one figure under each figure's column.
    const cells = [...total.children];
    expect(cells).toHaveLength(head.length);
    expect(cells[0]).toHaveTextContent(R.TOTAL);
    expect(cells[0].tagName).toBe('TH');
    cells.forEach((cell, i) =>
      expect(cell.classList.contains('num')).toBe(head[i].classList.contains('num')),
    );
    const figureCells = cells.filter((c) => c.tagName === 'TD');
    expect(figureCells).toHaveLength(head.filter((h) => h.classList.contains('num')).length);
    // Units, lots and orders as the tiles over the tables give them: orders, baskets, units, lots.
    const [ordersTile, , unitsTile, lotsTile] = figures;
    expect(figureCells.map((c) => c.textContent)).toEqual([unitsTile, lotsTile, ordersTile]);
    expect(ordersTile).toBe(orders.toLocaleString('en-US'));
    // No rule of the review's style sheet draws the row or its cells as anything but a table's row and cells: a
    // rule that made it a box would stack its figures one over the other, away from their columns.
    for (const [selectors, body] of releaseRules()) {
      const onRow = selectors.filter((x) => matches(total, x));
      const onCell = selectors.filter((x) => cells.some((c) => matches(c, x)));
      for (const x of [...onRow, ...onCell])
        expect(`${x} {${body}}`).not.toMatch(/(^|[;\s{])(display|flex-direction|position|float)\s*:/);
    }
  }

  it("is the table's last row, a cell under each column, for today's 94 orders", async () => {
    renderRegion();
    await openToday();
    await holds(after.releasedOrders);
  });

  it('is the same for one ticked order and for three', async () => {
    // The first ready orders in queue order, as a person would tick them on the board.
    const ready = createMockApi()
      .rows()
      .filter((r) => r.state === 'ready')
      .sort((a, b) => a.position - b.position);
    for (const n of [1, 3]) {
      const user = userEvent.setup();
      renderRegion({}, () => null, ready.slice(0, n));
      await user.click(
        await within(region()).findByRole('button', { name: W.previewSelected(n) }, { timeout: 20_000 }),
      );
      await holds(n);
      cleanup();
    }
  });
});
