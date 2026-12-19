import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, createWorkspace, getNextLot, newAction, previewRelease } from '@/api/client';
import { sentenceDate } from '@/api/format';
import { createQueryClient } from '@/api/hooks';
import type { Release } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { axeViolations } from '@/test/a11y';
import { PackingList } from './index';
import * as S from './scanWords';

afterEach(() => {
  vi.unstubAllGlobals();
});

/** A fresh mock, its workspace, and the release of every ready order due now. */
async function released() {
  const mock = mockApi();
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  return { ...mock, release };
}

function show(releaseId: string, scheme: 'light' | 'dark' = 'light') {
  return render(
    <MantineProvider theme={theme} forceColorScheme={scheme}>
      <QueryClientProvider client={createQueryClient()}>
        <PackingList releaseId={releaseId} />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

const ordered = (r: Release) => [...(r.orders ?? [])].sort((a, b) => a.position - b.position);
const lineCount = (r: Release) => (r.orders ?? []).reduce((sum, o) => sum + o.picks.length, 0);

/** A free lot that may ship, of an ingredient the release takes, outside it, expiring after the release's own lot. */
async function laterLot(r: Release) {
  const inRelease = new Set(ordered(r).flatMap((o) => o.picks.map((k) => k.lotId)));
  for (const part of r.perPart) {
    const own = ordered(r)
      .flatMap((o) => o.picks)
      .filter((k) => k.partId === part.partId)
      .sort((a, b) => a.expiry.localeCompare(b.expiry))[0];
    const answer = await getNextLot({ part: part.partId, quantity: 1 });
    const later = answer.candidates.find(
      (l) =>
        !inRelease.has(l.lotId) &&
        l.freeQuantity > 0 &&
        (l.expiry ?? '').slice(0, 10) > own.expiry.slice(0, 10),
    );
    if (later) return { lot: later, own };
  }
  throw new Error('the development data has no later lot outside the release');
}

async function field() {
  return screen.findByRole('textbox', { name: S.LABEL }, { timeout: 20_000 });
}

describe('the scan bar of the packing list', () => {
  it('picks the first line of a typed lot, refuses a later lot, and takes the pick back with Undo', async () => {
    const { release, calls } = await released();
    show(release.releaseId);
    const input = await field();
    const user = userEvent.setup();
    const m = lineCount(release);
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(0, m));
    expect(screen.getByText(S.HINT)).toBeInTheDocument();

    const first = ordered(release)[0];
    const k = first.picks[0];
    const partName = release.perPart.find((p) => p.partId === k.partId)!.partName;
    await user.click(input);
    await user.type(input, `${k.lotId.slice(0, 8)}{Enter}`);

    const said = screen.getByTestId('scan-said');
    await waitFor(() =>
      expect(said).toHaveTextContent(`Picked ${k.quantity} from lot ${k.lotId.slice(0, 8)}`),
    );
    expect(said).toHaveTextContent(`${partName} for queue ${first.position}, ${first.customerName}`);
    expect(said).toHaveTextContent(`(1 of ${first.picks.length} lines)`);
    const row = screen.getByTestId(`packing-pick-${first.position}-0`);
    await waitFor(() =>
      expect(within(row).getByRole('img', { name: /^Picked at .+, on this page$/ })).toBeInTheDocument(),
    );
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(1, m));
    expect(screen.getByTestId(`packing-order-${first.position}`)).toHaveTextContent(
      S.orderPicked(1, first.picks.length),
    );
    expect(document.activeElement).toBe(input);
    expect(input).toHaveValue('');
    // One scan, sent with the change's headers and the page as its source.
    const scans = calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/picks'));
    expect(scans).toHaveLength(1);
    expect(scans[0].headers.get('Idempotency-Key')).toBeTruthy();
    expect(await scans[0].clone().json()).toEqual({ code: k.lotId.slice(0, 8), source: 'page' });

    // Undo: the line's box comes back, and the focus is in the field; the same lot then picks the same line again.
    const undo = within(said).getByRole('button', { name: S.UNDO });
    await user.click(undo);
    await waitFor(() =>
      expect(said).toHaveTextContent(S.undone(k.lotId.slice(0, 8), first.position, first.customerName)),
    );
    await waitFor(() => expect(within(row).queryByRole('img')).toBeNull());
    expect(within(row).getByText(S.NOT_PICKED)).toBeInTheDocument();
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(0, m));
    expect(document.activeElement).toBe(input);
    await user.type(input, `${k.lotId.slice(0, 8)}{Enter}`);
    await waitFor(() => expect(within(row).getByRole('img', { name: /^Picked at / })).toBeInTheDocument());

    // A later lot of an ingredient the release takes: refused, naming the release's own lot, and no cell changes.
    const { lot, own } = await laterLot(release);
    await user.type(input, `${lot.lotId.slice(0, 8)}{Enter}`);
    const refused = screen.getByTestId('scan-refused');
    const planning = release.planningDate;
    await waitFor(() =>
      expect(refused).toHaveTextContent(
        S.earlierLotFirst(
          own.lotId.slice(0, 8),
          sentenceDate(own.expiry.slice(0, 10), planning),
          lot.lotId.slice(0, 8),
          sentenceDate(lot.expiry!.slice(0, 10), planning),
        ),
      ),
    );
    expect(refused).toHaveTextContent(`Not picked. Use lot ${own.lotId.slice(0, 8)} first`);
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(1, m));
    expect(screen.getAllByTestId('pick-mark')).toHaveLength(1);

    // The same refusal again is announced again: the region is emptied, then holds it once more.
    const seen: string[] = [];
    const watch = new MutationObserver(() => seen.push(refused.textContent ?? ''));
    watch.observe(refused, { childList: true, subtree: true, characterData: true });
    await user.type(input, `${lot.lotId.slice(0, 8)}{Enter}`);
    await waitFor(() => expect(seen.at(-1)).toContain('Not picked. Use lot'));
    watch.disconnect();
    expect(seen).toContain('');

    // Escape clears the field.
    await user.type(input, 'abc');
    expect(input).toHaveValue('abc');
    await user.keyboard('{Escape}');
    expect(input).toHaveValue('');
  }, 120_000);

  it('tries a scan without a scanner: the next lot due is picked and a later lot refused, both by the scan route', async () => {
    const { release, calls } = await released();
    show(release.releaseId);
    await field();
    const user = userEvent.setup();
    const lines = ordered(release).flatMap((o) => o.picks.map((k) => ({ o, k })));
    const [one, two] = lines;
    const next = await screen.findByTestId('scan-try-next', {}, { timeout: 10_000 });
    expect(next).toHaveTextContent(S.tryNext(one.k.lotId.slice(0, 8)));
    expect(screen.getByRole('group', { name: S.TRY_GROUP })).toBeInTheDocument();

    // The next lot due: sent as a scanner sends a printed code, and picked like any scan.
    await user.click(next);
    const said = screen.getByTestId('scan-said');
    await waitFor(() =>
      expect(said).toHaveTextContent(`Picked ${one.k.quantity} from lot ${one.k.lotId.slice(0, 8)}`),
    );
    const scans = () =>
      calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/picks'));
    expect(scans()).toHaveLength(1);
    expect(await scans()[0].clone().json()).toEqual({
      code: `${release.releaseId} ${one.k.partId} ${one.k.lotId}`,
      source: 'page',
    });
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(1, lines.length));
    // Beside the pick, the reference of its message in the production, linked to its trace.
    const trace = within(said).getByTestId('scan-trace');
    const session = Number(/Message (\d+)/.exec(trace.textContent ?? '')?.[1]);
    expect(session).toBeGreaterThan(0);
    expect(trace).toHaveAttribute('href', expect.stringContaining(`SESSIONID=${session}&`));
    expect(trace).toHaveAccessibleName(S.traceLabel(session));
    // The hint has done its work once a scan is answered.
    expect(screen.queryByText(S.HINT)).toBeNull();
    // The button now names the next line's lot.
    await waitFor(() =>
      expect(screen.getByTestId('scan-try-next')).toHaveTextContent(S.tryNext(two.k.lotId.slice(0, 8))),
    );

    // A later lot the instance names: refused with the reason, and nothing is picked.
    const later = screen.getByTestId('scan-try-later');
    await user.click(later);
    const refused = screen.getByTestId('scan-refused');
    await waitFor(() => expect(refused).toHaveTextContent('Not picked. Use lot '));
    expect(scans()).toHaveLength(2);
    const sent = (await scans()[1].clone().json()) as { code: string; source: string };
    expect(sent.source).toBe('page');
    expect(sent.code.split(' ')).toHaveLength(3);
    expect(later).toHaveTextContent(S.tryLater(sent.code.split(' ')[2].slice(0, 8)));
    expect(screen.getAllByTestId('pick-mark')).toHaveLength(1);
    expect(screen.getByTestId('scan-count')).toHaveTextContent(S.linesPicked(1, lines.length));
  }, 120_000);

  it("brings the picked line's Picked cell into view once the sentence above it is drawn", async () => {
    const { release } = await released();
    show(release.releaseId);
    const input = await field();
    const user = userEvent.setup();
    // Each element brought into view, how, and the bar's sentence at that moment: a sentence drawn after the scroll
    // would push the line back out of the window.
    const seen: { tag: string; line: string | null; options: unknown; said: string }[] = [];
    const before = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = function (this: Element, options?: boolean | ScrollIntoViewOptions) {
      const said = document.querySelector('[data-testid="scan-said"]')?.textContent ?? '';
      seen.push({ tag: this.tagName, line: this.getAttribute('data-pick-line'), options, said });
    };
    try {
      const first = ordered(release)[0];
      const k = first.picks[0];
      await user.type(input, `${k.lotId.slice(0, 8)}{Enter}`);
      await screen.findByTestId('pick-mark', {}, { timeout: 10_000 });
      await waitFor(() => expect(seen.filter((c) => c.tag === 'TD' || c.tag === 'TR')).toHaveLength(1));
      expect(seen.filter((c) => c.tag === 'TD' || c.tag === 'TR')[0]).toEqual({
        tag: 'TD',
        line: `${first.orderId} ${k.lotId}`,
        options: { block: 'nearest', inline: 'nearest' },
        said: expect.stringContaining(`Picked ${k.quantity} from lot ${k.lotId.slice(0, 8)}`),
      });
      expect(document.activeElement).toBe(input);
    } finally {
      Element.prototype.scrollIntoView = before;
    }
  }, 60_000);

  it('says a stopped production and an unknown lot in words, and picks nothing', async () => {
    const { release, api } = await released();
    show(release.releaseId);
    const input = await field();
    const user = userEvent.setup();
    await user.type(input, 'zz-no-lot{Enter}');
    const refused = screen.getByTestId('scan-refused');
    await waitFor(() => expect(refused).toHaveTextContent(S.unknown('zz-no-lot')));
    api.stopProduction(true);
    await user.type(input, `${ordered(release)[0].picks[0].lotId.slice(0, 8)}{Enter}`);
    await waitFor(() => expect(refused).toHaveTextContent(S.PRODUCTION_STOPPED));
    expect(screen.queryAllByTestId('pick-mark')).toHaveLength(0);
  }, 60_000);

  for (const scheme of ['light', 'dark'] as const)
    it(`has no axe violation after a pick and a refusal, in ${scheme}`, async () => {
      const { release } = await released();
      show(release.releaseId, scheme);
      const input = await field();
      const user = userEvent.setup();
      await user.type(input, `${ordered(release)[0].picks[0].lotId.slice(0, 8)}{Enter}`);
      await screen.findByTestId('pick-mark', {}, { timeout: 10_000 });
      await user.type(input, 'zz-no-lot{Enter}');
      await waitFor(() => expect(screen.getByTestId('scan-refused')).toHaveTextContent('Not picked.'));
      // The bar, and the first order with its picked line.
      expect(await axeViolations(screen.getByTestId('scan-bar'))).toEqual([]);
      const order = screen.getByTestId(`packing-order-${ordered(release)[0].position}`);
      expect(await axeViolations(order.closest('table')!.parentElement!)).toEqual([]);
    }, 120_000);
});
