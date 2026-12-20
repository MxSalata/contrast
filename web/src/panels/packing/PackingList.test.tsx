import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  approveRelease,
  cancelRelease,
  createWorkspace,
  getWorkspace,
  newAction,
  previewRelease,
} from '@/api/client';
import { actionTime, cellDate } from '@/api/format';
import { createQueryClient, PENDING_READ_MS } from '@/api/hooks';
import type { ManifestOrder, Release } from '@/api/types';
import type { MockOptions } from '@/devmock/api';
import { gate, mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { rememberHome } from '@/routes';
import { axeViolations } from '@/test/a11y';
import extrasText from '../../../../tests/reference/extras.json?raw';
import { PackingList } from './index';
import { UNCONFIRMED_AFTER_MS } from './PackingStart';

const extras = JSON.parse(extrasText) as {
  afterReleaseOfDueNow: {
    releasedOrders: number;
    releasedBaskets: number;
    reservedLots: number;
    reservedUnitsByPart: Record<string, number>;
  };
};
const after = extras.afterReleaseOfDueNow;

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

const API = '/contrast/api/v1';
const pathOf = (r: Request) => new URL(r.url).pathname;

/** A fresh mock, its workspace, and the release of every ready order due now (the judges' release). */
async function released(options: MockOptions = {}) {
  const mock = mockApi({ packingStartMs: 50, ...options });
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  const { rules } = await getWorkspace();
  return { ...mock, release, timeZone: rules.timeZone };
}

function show(releaseId: string) {
  return render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={createQueryClient()}>
        <PackingList releaseId={releaseId} />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

const startCalls = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && pathOf(r).endsWith('/packing/start'));

/** Puts basket lines on orders of the release's answer, as the release will carry them once it names its baskets. */
function withBasketLines(
  lines: Record<string, { basketId: string; basketName: string; quantity: number }[]>,
) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const answer = await inner(input, init);
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://x',
    );
    if (!/\/releases\/[^/]+$/.test(url.pathname) || answer.status !== 200) return answer;
    const body = (await answer.clone().json()) as { release: Release };
    for (const o of body.release.orders ?? [])
      if (lines[o.orderId])
        Object.assign(o as ManifestOrder & { lines?: unknown }, { lines: lines[o.orderId] });
    return new Response(JSON.stringify(body), { status: 200, headers: answer.headers });
  });
}

describe('the packing list of the release of every ready order due now', () => {
  it("holds the reference's totals, each ingredient's units by key, and every order in queue order with tick boxes", async () => {
    const { release, timeZone } = await released();
    show(release.releaseId);
    await screen.findByTestId('packing-totals', {}, { timeout: 20_000 });
    const list = screen.getByTestId('packing-list');

    expect(within(list).getByRole('heading', { level: 2, name: 'Packing list' })).toBeInTheDocument();
    expect(
      within(list).getByRole('heading', { level: 3, name: `Release for ${cellDate(release.planningDate)}` }),
    ).toBeInTheDocument();
    const totals = within(list).getByTestId('packing-totals');
    expect(totals).toHaveTextContent(`Orders${after.releasedOrders}`);
    expect(totals).toHaveTextContent(`Baskets${after.releasedBaskets}`);
    const units = Object.values(after.reservedUnitsByPart).reduce((n, u) => n + u, 0);
    expect(totals).toHaveTextContent(`Units to pick${units} from ${after.reservedLots} lots`);
    expect(totals).toHaveTextContent('Snapshot (supplied data)Fri 11 Dec 2026');
    expect(within(list).getByTestId('packing-release-id')).toHaveTextContent(`Release ${release.releaseId}`);
    expect(within(list).getByTestId('packing-approver')).toHaveTextContent(
      `Released ${actionTime(release.approvedAt, timeZone)} on this installation`,
    );
    // The rules in the header's words; the snapshot is already among the totals.
    const rules = within(list).getByTestId('packing-rules');
    expect(rules).toHaveTextContent('Priority: committed ship date, then date placed');
    expect(rules).toHaveTextContent('Shelf life: 21 days, last day does not count');
    expect(rules).not.toHaveTextContent('Snapshot:');

    // Each ingredient's units, by part id, as the reference reserves them; then the release's total.
    const parts = within(list).getByRole('table', { name: 'Totals for the release' });
    expect(Object.keys(after.reservedUnitsByPart)).toHaveLength(16);
    for (const [partId, u] of Object.entries(after.reservedUnitsByPart)) {
      const name = within(parts).getByTestId(`packing-part-${partId}`);
      expect(name.nextElementSibling).toHaveTextContent(String(u));
    }
    const total = within(parts).getByTestId('packing-parts-total');
    expect(total).toHaveTextContent('Total');
    expect(total.nextElementSibling).toHaveTextContent(String(units));
    expect(total.nextElementSibling?.nextElementSibling).toHaveTextContent(String(after.reservedLots));

    // Every order once, in queue order, each with its count of baskets and its short id, a tick box on every pick.
    const orders = within(list).getByRole('table', { name: 'By order, in queue order' });
    const blocks = orders.querySelectorAll('tbody');
    expect(blocks).toHaveLength(after.releasedOrders);
    const positions = [...blocks].map((b) => Number(b.dataset.testid?.replace('packing-order-', '')));
    expect(positions).toEqual([...positions].sort((a, b) => a - b));
    const manifest = release.orders!;
    let baskets = 0;
    for (const o of manifest) {
      // Plain queries in this loop over every order: role queries over the whole list are slow on a busy machine.
      const block = orders.querySelector<HTMLElement>(`[data-testid="packing-order-${o.position}"]`)!;
      const head = block.querySelectorAll<HTMLElement>('th[scope="rowgroup"]')[1];
      expect(head).toHaveTextContent(
        `${o.customerName} · ${o.baskets === 1 ? '1 basket' : `${o.baskets} baskets`}`,
      );
      expect(head).toHaveTextContent(`order ${o.orderId.slice(0, 8)}`);
      // The heading names the order's baskets: after a colon for one kind, one line per kind for several.
      const lines = (o as typeof o & { lines: { basketName: string; quantity: number }[] }).lines;
      if (lines.length === 1) expect(head).toHaveTextContent(`: ${lines[0].basketName}`);
      else for (const l of lines) expect(block).toHaveTextContent(`${l.quantity} × ${l.basketName}`);
      expect(block.querySelectorAll('.packing-tick')).toHaveLength(o.picks.length);
      baskets += o.baskets;
    }
    expect(baskets).toBe(after.releasedBaskets);

    // The first order's first pick: its ingredient, its lot's first eight characters, its quantity and its box.
    const first = manifest[0];
    const pick = within(orders).getByTestId(`packing-pick-${first.position}-0`);
    const partName = release.perPart.find((p) => p.partId === first.picks[0].partId)!.partName;
    expect(pick).toHaveTextContent(partName);
    expect(pick).toHaveTextContent(first.picks[0].lotId.slice(0, 8));
    expect(pick.querySelector('.packing-tick')).toHaveAttribute('aria-hidden', 'true');
    // The boxes are drawn marks to tick on paper, never controls.
    expect(within(orders).queryAllByRole('checkbox')).toHaveLength(0);

    expect(within(list).getByTestId('packing-footer')).toHaveTextContent(
      'Nothing is shipped and no production is posted.Packing completion and stock use are not recorded.',
    );
    expect(within(list).getByTestId('packing-state')).toHaveTextContent('Released; packing task pending');
    // Pending: no start yet, the cancel and Print are there.
    expect(within(list).queryByTestId('packing-start')).toBeNull();
    expect(within(list).getByRole('button', { name: 'Cancel release' })).toBeEnabled();
    expect(within(list).getByRole('link', { name: 'Back to the board' })).toHaveAttribute('href', '#/');
    expect(await axeViolations(list)).toEqual([]);
  }, 60_000);

  it("names an order's baskets: one kind after a colon, several kinds one line each", async () => {
    const { release } = await released();
    const one = release.orders![0];
    const two = release.orders!.find((o) => o.baskets === 2)!;
    withBasketLines({
      [one.orderId]: [{ basketId: 'PROD003', basketName: 'Classic Holiday Cookie Basket', quantity: 1 }],
      [two.orderId]: [
        { basketId: 'PROD007', basketName: 'Winter Wonderland Grand Basket', quantity: 1 },
        { basketId: 'PROD002', basketName: 'Peppermint Lovers Basket', quantity: 1 },
      ],
    });
    show(release.releaseId);
    const orders = await screen.findByRole(
      'table',
      { name: 'By order, in queue order' },
      { timeout: 20_000 },
    );
    const head = (o: ManifestOrder) =>
      within(within(orders).getByTestId(`packing-order-${o.position}`)).getAllByRole('rowheader')[1];
    expect(head(one)).toHaveTextContent(
      `${one.customerName} · 1 basket: Classic Holiday Cookie Basket order ${one.orderId.slice(0, 8)}`,
    );
    expect(head(two)).toHaveTextContent(`${two.customerName} · 2 baskets order ${two.orderId.slice(0, 8)}`);
    expect(head(two)).toHaveTextContent('1 × Winter Wonderland Grand Basket');
    expect(head(two)).toHaveTextContent('1 × Peppermint Lovers Basket');
    expect(head(two).textContent).not.toContain(': Winter');
  }, 60_000);

  it("on a phone's width lists the totals one ingredient a row and names each pick's lot, quantity and box", async () => {
    const real = window.matchMedia;
    const media = vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
      ...real(query),
      matches: query === '(max-width: 36em)',
      media: query,
    }));
    try {
      const { release } = await released();
      show(release.releaseId);
      const one = await screen.findByTestId('packing-parts-one', undefined, { timeout: 20_000 });
      // Every ingredient once, in the release's own order, then the total: the two printed halves read as one list.
      const rows = [...one.querySelectorAll('tbody tr')];
      expect(rows).toHaveLength(release.perPart.length + 1);
      expect(rows.map((r) => r.querySelector('th')?.getAttribute('data-testid'))).toEqual([
        ...release.perPart.map((p) => `packing-part-${p.partId}`),
        'packing-parts-total',
      ]);
      expect(rows.every((r) => r.querySelectorAll('th, td').length === 3)).toBe(true);
      expect(one.querySelectorAll('thead th')).toHaveLength(3);
      // The printed table with two ingredients a row is still there for paper.
      expect(screen.getByTestId('packing-parts').querySelectorAll('thead th')).toHaveLength(6);
      // Each pick's lot, quantity and box carry their column's name, which the phone's card shows beside them.
      const first = release.orders!.slice().sort((a, b) => a.position - b.position)[0];
      const pick = screen.getByTestId(`packing-pick-${first.position}-0`);
      expect(pick.querySelector('.packing-lot-cell')).toHaveAttribute('data-label', 'Lot');
      expect(pick.querySelector('.packing-qty-cell')).toHaveAttribute('data-label', 'Qty');
      expect(pick.querySelector('.packing-qty-cell')).toHaveTextContent(String(first.picks[0].quantity));
      expect(pick.querySelector('.packing-picked-cell')).toHaveAttribute('data-label', 'Picked');
      expect(pick.querySelector('.packing-picked-cell .packing-tick')).not.toBeNull();
    } finally {
      media.mockRestore();
    }
  }, 60_000);

  it('prints with Print, which calls the browser', async () => {
    const { release } = await released();
    const print = vi.fn();
    vi.stubGlobal('print', print);
    show(release.releaseId);
    await userEvent.click(await screen.findByRole('button', { name: 'Print' }, { timeout: 20_000 }));
    expect(print).toHaveBeenCalledTimes(1);
  }, 60_000);

  it('goes from Print to the next control: the picked boxes are marks for paper, not stops for the keyboard', async () => {
    const { release } = await released();
    const user = userEvent.setup();
    show(release.releaseId);
    const print = await screen.findByRole('button', { name: 'Print' }, { timeout: 20_000 });
    const orders = await screen.findByTestId('packing-orders');
    expect(orders.querySelectorAll('.packing-tick').length).toBeGreaterThan(0);
    expect(orders.querySelectorAll('input, button, a[href], [tabindex]')).toHaveLength(0);
    print.focus();
    await user.tab();
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cancel release' }));
    await user.tab();
    // Nothing in the list takes the focus after the controls.
    expect(orders.contains(document.activeElement)).toBe(false);
  }, 60_000);
});

describe('the packing task while it is pending', () => {
  it('shows a read of the release slower than the period: the next tick leaves it to finish', async () => {
    const set = vi.spyOn(globalThis, 'setInterval');
    const { api, release } = await released();
    const inner = globalThis.fetch;
    let holding = false;
    const held: ReturnType<typeof gate>[] = [];
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const path = new URL(url, 'http://localhost').pathname;
      if (holding && (init?.method ?? 'GET') === 'GET' && path.endsWith(`/releases/${release.releaseId}`)) {
        const g = gate();
        held.push(g);
        await g.closed;
      }
      return inner(input, init);
    });
    show(release.releaseId);
    expect(await screen.findByTestId('packing-state')).toHaveTextContent('Released; packing task pending');
    const [timer] = set.mock.calls
      .map((c, i) => ({ tick: c[0] as () => void, ms: c[1], id: set.mock.results[i].value }))
      .filter((c) => c.ms === PENDING_READ_MS);
    holding = true;
    api.setPacking(release.releaseId, 'open', '101');
    act(() => timer.tick());
    await vi.waitFor(() => expect(held).toHaveLength(1));
    // The period passes again while the first read has not answered.
    act(() => timer.tick());
    held[0].open();
    await waitFor(() =>
      expect(screen.getByTestId('packing-state')).toHaveTextContent('Released; packing task open (task 101)'),
    );
    set.mockRestore();
  });
});

describe('the packing start', () => {
  it('sends the start once with its key and follows the operation until packing has started', async () => {
    // The mock's clock stands still until the waiting words have been read, so the start cannot end before the test
    // looks, however slow the machine.
    let clock = Date.now();
    const { api, calls, release, timeZone } = await released({ now: () => clock });
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup();
    show(release.releaseId);
    const state = await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    expect(state).toHaveTextContent('Released; packing task open (task 82)');
    // Before the press, beside the button: what it gives up.
    expect(screen.getByTestId('packing-start-note').textContent).toBe(
      'Once packing is marked started, the release cannot be cancelled.',
    );
    expect(screen.getByRole('button', { name: 'Mark packing started' })).toHaveAccessibleDescription(
      'Once packing is marked started, the release cannot be cancelled.',
    );
    await user.click(screen.getByRole('button', { name: 'Mark packing started' }));
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(await screen.findByTestId('packing-start-pending')).toHaveTextContent('Marking packing started');
    clock += 50;

    await waitFor(
      () =>
        expect(screen.getByTestId('packing-state')).toHaveTextContent(/^Packing started \d\d:\d\d [A-Z]+/),
      {
        timeout: 20_000,
      },
    );
    const started = api.audit().find((e) => e.type === 'packing_started')!;
    expect(screen.getByTestId('packing-state')).toHaveTextContent(
      `Packing started ${actionTime(started.at, timeZone)}Cancelling now needs a recorded correction, which Contrast does not offer`,
    );
    expect(screen.queryByRole('button', { name: 'Cancel release' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    const sent = startCalls(calls);
    expect(sent).toHaveLength(1);
    expect(sent[0].headers.get('Idempotency-Key')).toBeTruthy();
    expect(calls.some((r) => pathOf(r).startsWith(`${API}/operations/`))).toBe(true);
  }, 60_000);

  it('shows a failed start in its own words and offers a new start with a new key', async () => {
    const { api, calls, release } = await released({ packingStartOutcome: 'failed' });
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup();
    show(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(await screen.findByTestId('packing-error', {}, { timeout: 20_000 })).toHaveTextContent(
      'The product did not mark the packing task started.',
    );
    await user.click(screen.getByRole('button', { name: 'Mark packing started' }));
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await waitFor(() => expect(startCalls(calls)).toHaveLength(2));
    const [a, b] = startCalls(calls).map((r) => r.headers.get('Idempotency-Key'));
    expect(a).not.toBe(b);
  }, 60_000);

  it('says a start with no answer for a minute is still being checked, keeps checking and offers no new start', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const { api, calls, release } = await released({ packingStartOutcome: 'unanswered' });
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    show(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    const pending = await screen.findByTestId('packing-start-pending');
    expect(pending).toHaveTextContent('Marking packing started');
    const polled = () => calls.filter((r) => pathOf(r).startsWith(`${API}/operations/`)).length;
    await act(() => vi.advanceTimersByTimeAsync(UNCONFIRMED_AFTER_MS + 1_000));
    expect(screen.getByTestId('packing-start-pending')).toHaveTextContent(
      'The start was sent and is still being checked.',
    );
    const before = polled();
    await act(() => vi.advanceTimersByTimeAsync(3_000));
    expect(polled()).toBeGreaterThan(before);
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    expect(screen.queryByTestId('packing-error')).toBeNull();
    expect(startCalls(calls)).toHaveLength(1);
  }, 60_000);

  it('offers "Try again" with the same key while the production is stopped', async () => {
    const { api, calls, release } = await released();
    api.setPacking(release.releaseId, 'open', '82');
    api.stopProduction(true);
    const user = userEvent.setup();
    show(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(await screen.findByTestId('packing-error')).toHaveTextContent(
      'The production is stopped; try again once it runs.',
    );
    api.stopProduction(false);
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/^Packing started/), {
      timeout: 20_000,
    });
    const [a, b] = startCalls(calls).map((r) => r.headers.get('Idempotency-Key'));
    expect(startCalls(calls)).toHaveLength(2);
    expect(b).toBe(a);
  }, 60_000);

  it("reads a start's operation no more once the page that followed it is gone", async () => {
    const { api, calls, release } = await released({ packingStartOutcome: 'unanswered' });
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup();
    const view = show(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByTestId('packing-start-pending');
    const polled = () => calls.filter((r) => pathOf(r).startsWith(`${API}/operations/`)).length;
    await waitFor(() => expect(polled()).toBeGreaterThanOrEqual(1));
    // The operation never ends; the page that followed it is closed. Nothing more is asked for it.
    view.unmount();
    const after = polled();
    await act(() => new Promise((done) => setTimeout(done, 2_500)));
    expect(polled()).toBe(after);
  }, 60_000);

  it('takes the started release from the answer itself where the installation keeps packing in its own table', async () => {
    const { api, calls, release } = await released({ packingRoute: 'table' });
    api.setPacking(release.releaseId, 'open', '');
    const user = userEvent.setup();
    show(release.releaseId);
    const state = await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    await waitFor(() =>
      expect(state).toHaveTextContent(/^Released; packing task openPacking list kept by Contrast\.$/),
    );
    await user.click(screen.getByRole('button', { name: 'Mark packing started' }));
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/^Packing started/));
    expect(calls.some((r) => pathOf(r).startsWith(`${API}/operations/`))).toBe(false);
  }, 60_000);
});

describe("the packing task while the product is making it, on the product's route", () => {
  it('says the task is being created, never that the list is kept by Contrast, then shows the task once it has its id', async () => {
    const clock = { t: Date.now() };
    const { release } = await released({ handoffMs: 50, packingTaskIdMs: 60_000, now: () => clock.t });
    clock.t += 100;
    show(release.releaseId);
    const state = await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    await waitFor(() =>
      expect(state).toHaveTextContent(/^Creating the packing task in Supply Chain Orchestrator\.$/),
    );
    expect(state).not.toHaveTextContent(/kept by Contrast/);
    // The product gives the task its id; the list's beat reads it.
    clock.t += 60_000;
    await waitFor(() => expect(state).toHaveTextContent(/^Released; packing task open \(task 101\)$/), {
      timeout: PENDING_READ_MS * 3,
    });
  }, 60_000);

  it('says nothing about where the list is kept while neither the release nor the installation says its packing route', async () => {
    const { api, release } = await released();
    api.setPacking(release.releaseId, 'open', null);
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (url.endsWith('/health/ready')) return new Response('{"code":"server_error"}', { status: 500 });
      const r = await inner(input, init);
      // An older installation's release does not carry its packing task's route.
      if (!/\/releases\b/.test(url) || !r.ok) return r;
      const body = JSON.parse(await r.text(), (key, value) => (key === 'route' ? undefined : value));
      return new Response(JSON.stringify(body), { status: r.status, headers: r.headers });
    });
    show(release.releaseId);
    const state = await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    expect(state).toHaveTextContent(/^Released; packing task open$/);
  }, 60_000);
});

describe("the packing task's route, as its release gives it", () => {
  it('says the list is kept by Contrast from the release itself, with no readiness answer, only on its own table', async () => {
    const { release } = await released({ packingRoute: 'table', handoffMs: 0 });
    let readyReads = 0;
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (url.endsWith('/health/ready')) {
        readyReads += 1;
        return Promise.resolve(new Response('{"code":"server_error"}', { status: 500 }));
      }
      return inner(input, init);
    });
    show(release.releaseId);
    const state = await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    await waitFor(() =>
      expect(state.textContent).toBe('Released; packing task openPacking list kept by Contrast.'),
    );
    expect(readyReads).toBe(0);
  }, 60_000);

  it('carries the route on every packing task the development data answers', async () => {
    const { api, release } = await released();
    expect(release.packingTask.route).toBe('workflow');
    const table = await released({ packingRoute: 'table' });
    expect(table.release.packingTask.route).toBe('table');
    expect(api).toBeDefined();
  }, 60_000);
});

describe('the cancel', () => {
  it('asks for an optional reason, sends it once, and leaves a list that says it was cancelled', async () => {
    const { calls, release, timeZone } = await released();
    const user = userEvent.setup();
    show(release.releaseId);
    await user.click(await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 }));
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    expect(dialog).toHaveTextContent(
      'The stock is free again and the orders return to the board in their plan state.',
    );
    await user.type(within(dialog).getByRole('textbox', { name: 'Reason (optional)' }), 'Wrong day');
    expect(dialog).toHaveTextContent('9 of 500 characters');
    expect(await axeViolations(dialog)).toEqual([]);
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));

    const gone = await screen.findByTestId('packing-gone', {}, { timeout: 20_000 });
    const sent = calls.filter((r) => r.method === 'POST' && pathOf(r).endsWith('/cancel'));
    expect(sent).toHaveLength(1);
    expect(await sent[0].json()).toEqual({ reason: 'Wrong day' });
    const cancelled = (await (await fetch(`${API}/releases/${release.releaseId}`)).json()).release as Release;
    expect(gone).toHaveTextContent(
      `Cancelled ${actionTime(cancelled.cancelledAt!, timeZone)}. The stock is free again.`,
    );
    expect(within(gone).getByRole('link', { name: 'Back to the board' })).toHaveAttribute('href', '#/');
    expect(screen.queryByRole('table')).toBeNull();
    // The control that opened the dialog has gone with the list: focus moves to the page's heading, not the body.
    await waitFor(() => expect(screen.getByRole('heading', { name: 'Packing list' })).toHaveFocus());
  }, 60_000);

  it('gives focus back to "Cancel release" when the release is kept', async () => {
    const { calls, release } = await released();
    const user = userEvent.setup();
    show(release.releaseId);
    const opener = await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 });
    await user.click(opener);
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    await user.click(within(dialog).getByRole('button', { name: 'Keep the release' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull(), { timeout: 20_000 });
    await waitFor(() => expect(opener).toHaveFocus());
    expect(calls.some((r) => pathOf(r).endsWith('/cancel'))).toBe(false);
  }, 60_000);

  it('shows the refusal in its words once packing has started', async () => {
    const { api, release } = await released();
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup();
    show(release.releaseId);
    await user.click(await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 }));
    // A packer takes the task while the dialog is open.
    api.setPacking(release.releaseId, 'started', '82');
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    expect(await within(dialog).findByTestId('cancel-error')).toHaveTextContent(
      'Packing has started; record a correction instead.',
    );
  }, 60_000);

  it('shows the refusal in its words when the release was already cancelled', async () => {
    const { api, release } = await released();
    api.setPacking(release.releaseId, 'open', '82');
    const user = userEvent.setup();
    show(release.releaseId);
    await user.click(await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 }));
    // Cancelled from elsewhere while the dialog is open.
    await cancelRelease(release.releaseId, newAction());
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    expect(await within(dialog).findByTestId('cancel-error')).toHaveTextContent(
      'This release is already cancelled.',
    );
  }, 60_000);
});

describe('an address with no list to pack from', () => {
  it('says when a cancelled release was cancelled, and when a packer marked it started after that', async () => {
    const { api, release, timeZone } = await released();
    const { release: cancelled } = await cancelRelease(release.releaseId, newAction());
    const at = Date.parse(cancelled.cancelledAt!) + 60_000;
    api.latePackingStart(release.releaseId, at);
    show(release.releaseId);
    const gone = await screen.findByTestId('packing-gone', {}, { timeout: 20_000 });
    const c = actionTime(cancelled.cancelledAt!, timeZone);
    await waitFor(() =>
      expect(gone).toHaveTextContent(
        `Cancelled ${c}. The stock is free again.` +
          `Packing was marked started at ${actionTime(new Date(at).toISOString(), timeZone)}, after the release was cancelled at ${c}. Check the shelf.`,
      ),
    );
    expect(within(gone).getByRole('link', { name: 'Back to the board' })).toHaveAttribute('href', '#/');
    expect(screen.queryByRole('table')).toBeNull();
    expect(await axeViolations(screen.getByTestId('packing-list'))).toEqual([]);
  }, 60_000);

  it('says a release that does not exist is not in this workspace', async () => {
    mockApi();
    await createWorkspace();
    show('rel-1-9');
    const gone = await screen.findByTestId('packing-gone', {}, { timeout: 20_000 });
    expect(gone).toHaveTextContent('Release rel-1-9 is not in this workspace.');
    expect(within(gone).getByRole('link', { name: 'Back to the board' })).toHaveAttribute('href', '#/');
  }, 60_000);

  it('takes "Back to the board" to the board as it was last shown, also when the release is gone', async () => {
    mockApi();
    await createWorkspace();
    rememberHome('/orders/o-7');
    try {
      show('rel-1-9');
      const gone = await screen.findByTestId('packing-gone', {}, { timeout: 20_000 });
      expect(within(gone).getByRole('link', { name: 'Back to the board' })).toHaveAttribute(
        'href',
        '#/orders/o-7',
      );
    } finally {
      rememberHome('/');
    }
  }, 60_000);

  it('does not ask for a release of an earlier generation, and says it is not in this workspace', async () => {
    const { calls } = mockApi();
    await createWorkspace();
    show('rel-0-1');
    const gone = await screen.findByTestId('packing-gone', {}, { timeout: 20_000 });
    expect(gone).toHaveTextContent('Release rel-0-1 is not in this workspace.');
    expect(calls.some((r) => pathOf(r).startsWith(`${API}/releases/`))).toBe(false);
  }, 60_000);
});
