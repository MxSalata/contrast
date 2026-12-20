import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { approveRelease, getNextLot, newAction, previewRelease } from '@/api/client';
import { cellDate, sentenceDate } from '@/api/format';
import { keys } from '@/api/hooks';
import type { LotView, NextLotResponse } from '@/api/types';
import * as S from '@/panels/packing/scanWords';
import { laterRefused, previewLots, standingRelease } from '@/scanPreviewLots';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
});

const lot = (lotId: string, expiry: string | null, freeQuantity: number): LotView => ({
  lotId,
  partId: 'PART004',
  expiry,
  quantity: freeQuantity,
  freeQuantity,
  lotKind: 'supplied',
  simulated: false,
  status: 'candidate',
  pickedQuantity: null,
});
const FIRST = lot('7c6c1fec-05e8-4c04-864c-c1be8d6d942e', '2027-01-04T16:46:00', 93);
const SAME_DAY = lot('11111111-0000-4000-8000-000000000001', '2027-01-04T20:00:00', 10);
const EMPTY = lot('22222222-0000-4000-8000-000000000002', '2027-01-10T08:00:00', 0);
const LATER = lot('258f96f8-0007-4008-9ec4-00623a2778ea', '2027-01-14T13:52:00', 50);
const answerOf = (first: LotView | null, candidates: LotView[]) =>
  ({ lot: first, candidates, partName: 'Gingerbread Cookies (10 ct)' }) as unknown as NextLotResponse;

describe('the two lots of the preview', () => {
  it('takes the lot to use first and the first lot after it with free units that expires on a later day', () => {
    const { use, later } = previewLots(answerOf(FIRST, [FIRST, SAME_DAY, EMPTY, LATER]));
    expect(use).toBe(FIRST);
    // A lot that expires the same day, or one with no free units, is passed over, as the scan bar's own later lot is.
    expect(later).toBe(LATER);
  });

  it('has no later lot where none may ship after the first, and no lots where none may ship', () => {
    expect(previewLots(answerOf(FIRST, [FIRST, SAME_DAY, EMPTY]))).toEqual({ use: FIRST, later: null });
    expect(previewLots(answerOf(null, []))).toEqual({ use: null, later: null });
  });
});

describe("the later lot's refusal", () => {
  it("is the scan bar's own sentence, naming both lots and both expiry dates", () => {
    const words = laterRefused(FIRST, LATER, 'Gingerbread Cookies (10 ct)', '2026-12-11');
    expect(words).toBe(
      S.earlierLotFirst('7c6c1fec', cellDate('2027-01-04'), '258f96f8', cellDate('2027-01-14')),
    );
    expect(words).toBe(
      'Not picked. Use lot 7c6c1fec first: it expires on Mon 4 Jan 2027, before lot 258f96f8 (Thu 14 Jan 2027).',
    );
  });

  it('names a date in the planning week as the scan bar does, without its year', () => {
    const soon = lot('33333333-0000-4000-8000-000000000003', '2026-12-12T10:00:00', 5);
    const words = laterRefused(FIRST, soon, 'Gingerbread Cookies (10 ct)', '2026-12-11');
    expect(words).toContain(`(${sentenceDate('2026-12-12', '2026-12-11')}).`);
    expect(words).toContain('(Sat 12 Dec).');
  });
});

describe('the newest release that stands', () => {
  it('is the newest release not cancelled, or none', () => {
    const r = (releaseId: string, state: string, approvedAt: string) => ({ releaseId, state, approvedAt });
    const items = [
      r('rel-1-1', 'released', '2026-12-11T10:00:00Z'),
      r('rel-1-2', 'released', '2026-12-11T11:00:00Z'),
      r('rel-1-3', 'cancelled', '2026-12-11T12:00:00Z'),
    ] as unknown as Parameters<typeof standingRelease>[0];
    expect(standingRelease(items)?.releaseId).toBe('rel-1-2');
    expect(standingRelease(items!.slice(2))).toBeNull();
    expect(standingRelease(undefined)).toBeNull();
  });
});

describe('the link under the next lot and its preview', () => {
  const WAIT = 20_000;
  const PART = 'PART004';
  const link = () => screen.getByTestId('contest-task-see-scan');

  it('opens a preview with both lots, and each button says what the scan bar answers, sending nothing', async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/', { humidity: 'replay', lotExample: PART });
    await waitFor(() => expect(link()).toHaveTextContent('See a scan refuse a later lot'), { timeout: WAIT });
    // The link is inside the next lot's item of the block, under its row, and is no fifth row.
    const item = screen.getByTestId('contest-task-next-lot').closest('li')!;
    expect(item).toContainElement(link());
    expect(
      within(screen.getByRole('navigation', { name: 'Contest tasks' })).getAllByRole('listitem'),
    ).toHaveLength(4);
    expect(link().tagName).toBe('BUTTON');
    await user.click(link());
    const dialog = await screen.findByRole('dialog', { name: 'Preview: nothing is released or recorded' });
    await within(dialog).findByTestId('scan-preview-body', {}, { timeout: WAIT });
    // Both lots from the mock's own answer, never typed here.
    const answer = await getNextLot({ part: PART, quantity: 1 });
    const { use, later } = previewLots(answer);
    expect(use && later, 'the mock names a later lot').toBeTruthy();
    const date = (e: string) => cellDate(e).replace(/^\w+ /, '');
    expect(within(dialog).getByTestId('scan-preview-use')).toHaveTextContent(
      `Lot to use firstLot ${use!.lotId.slice(0, 8)}expires ${date(use!.expiry!)}`,
    );
    expect(within(dialog).getByTestId('scan-preview-later')).toHaveTextContent(
      `A later lotLot ${later!.lotId.slice(0, 8)}expires ${date(later!.expiry!)}`,
    );
    expect(dialog).toHaveTextContent(answer.partName);
    expect(dialog).toHaveTextContent('This preview sends no scan and records nothing');
    const sent = calls.length;
    await user.click(within(dialog).getByRole('button', { name: 'Scan the right lot' }));
    expect(within(dialog).getByTestId('scan-preview-said')).toHaveTextContent(
      `Taken: lot ${use!.lotId.slice(0, 8)} is the lot to use first, so on a packing list this scan picks the next line, in queue order, that takes from it.`,
    );
    await user.click(within(dialog).getByRole('button', { name: 'Scan a later lot' }));
    expect(within(dialog).getByTestId('scan-preview-refusal')).toHaveTextContent(
      S.earlierLotFirst(
        use!.lotId.slice(0, 8),
        sentenceDate(use!.expiry!.slice(0, 10), answer.context.planningDate),
        later!.lotId.slice(0, 8),
        sentenceDate(later!.expiry!.slice(0, 10), answer.context.planningDate),
      ),
    );
    // The two presses sent no scan and no change; the page's own reads may go on meanwhile.
    const after = calls.slice(sent).map((r) => `${r.method} ${new URL(r.url).pathname}`);
    expect(after.filter((c) => !c.startsWith('GET ') || /\/picks|\/lots\/next/.test(c))).toEqual([]);
    expect(calls.filter((r) => r.method !== 'GET').map((r) => new URL(r.url).pathname)).not.toContainEqual(
      expect.stringMatching(/\/picks/),
    );
    expect(await axeViolations(dialog)).toEqual([]);
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  }, 60_000);

  it("opens the packing list of the reader's release where there is one", async () => {
    renderPage('#/', { humidity: 'replay', lotExample: PART, startReleased: true, handoffMs: 0 });
    await waitFor(() => expect(link().tagName).toBe('A'), { timeout: WAIT });
    expect(link()).toHaveAttribute('href', '#/releases/rel-1-1/packing');
    expect(link()).toHaveTextContent('See a scan refuse a later lot');
  }, 60_000);

  it('stays open when a release appears meanwhile, says so, links its packing list and keeps the focus', async () => {
    const user = userEvent.setup();
    const { client } = renderPage('#/', { humidity: 'replay', lotExample: PART });
    await waitFor(() => expect(link().tagName).toBe('BUTTON'), { timeout: WAIT });
    await user.click(link());
    const dialog = await screen.findByRole('dialog', { name: 'Preview: nothing is released or recorded' });
    await within(dialog).findByTestId('scan-preview-body', {}, { timeout: WAIT });
    // Today's orders are released elsewhere while the preview is open, and the page reads its releases again.
    const today = await previewRelease({ selection: 'due_now' });
    const { release } = await approveRelease(today.previewToken, newAction());
    await act(async () => {
      await client.invalidateQueries({ queryKey: keys.releases });
    });
    const open = await within(dialog).findByTestId('scan-preview-packing-list', {}, { timeout: WAIT });
    expect(screen.getByRole('dialog', { name: "Your release's packing list" })).toBe(dialog);
    expect(dialog).toHaveTextContent('You have a release now: its packing list holds the real scan bar.');
    expect(open).toHaveAttribute('href', `#/releases/${release.releaseId}/packing`);
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    await waitFor(() => expect(link().tagName).toBe('A'));
    expect(link()).toHaveAttribute('href', `#/releases/${release.releaseId}/packing`);
    // The keyboard's place is kept: the link that took the button's place has the focus.
    await waitFor(() => expect(link()).toHaveFocus());
  }, 60_000);

  it('keeps its line while the ingredient is not known, with nothing to press', async () => {
    renderPage('#/', { biDashboard: '/contrast/bi/viewer', humidity: 'replay' });
    await waitFor(
      () =>
        expect(
          within(screen.getByRole('navigation', { name: 'Contest tasks' })).getAllByRole('link'),
        ).toHaveLength(4),
      { timeout: WAIT },
    );
    expect(screen.queryByTestId('contest-task-see-scan')).toBeNull();
    expect(
      screen.getByTestId('contest-task-next-lot').closest('li')!.querySelector('.scan-see'),
    ).not.toBeNull();
  }, 60_000);
});
