// The tour walked on the whole page in each state of its table: the development data is brought to the state (a
// decision, a release, a receipt, the last release), the page opened on a first visit, and every card and the finish
// read in turn. Each card's words must be the table's for that state, and must agree with what the page shows under
// it at that moment: "Start here", the proposal's pick, the cards and their Decide button or the decided line, the
// release box, the packing task's words, the receipt. A state between (the reader's own action, its reads not
// answered again yet) is brought by that action on the page, its reads held, and the card that is up is read beside
// the part it speaks of.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { reference } from '@/devmock/reference';
import { createMockApi } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';
import { forwardLabel } from '@/kit/tour';
import {
  asksFor,
  COUNTS,
  RECEIPT_ON_VIEW_WORDS,
  TOUR_TABLE,
  type TourCell,
  type TourHold,
} from '@/test/tourTable';
import { cardTitle } from '@/tour';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

type Api = ReturnType<typeof createMockApi>;
let keys = 0;
async function post(api: Api, path: string, body: unknown) {
  const answer = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method: 'POST',
      headers: {
        'X-Contrast-Request': '1',
        'Content-Type': 'application/json',
        'Idempotency-Key': `5d0c9e1a-1f2d-4c3b-9a8e-${String(++keys).padStart(12, '0')}`,
      },
      body: JSON.stringify(body),
    }),
  );
  expect(answer.status).toBeLessThan(300);
  return answer.json();
}

/** The 117 packs of candy canes expected today, as the guide's seventh step records them. */
async function recordReceipt(api: Api) {
  const body = {
    shipmentId: A91,
    lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
  };
  const preview = await post(api, '/receipts/preview', body);
  await post(api, '/receipts', { ...body, basedOnPlanId: preview.basis.planId });
}

const EPISODE = 'se-1-PART001-1';
const A91 = receiptReference().shipments.a91f55ee.id;

/** The orders due now that are ready: after the receipt, the last three. */
async function releaseDueNow(api: Api) {
  const preview = await post(api, '/releases/preview', { selection: 'due_now' });
  await post(api, '/releases', { previewToken: preview.previewToken });
}

/** Every read the reader's own action may change, held from the moment it is armed until opened. */
function heldReads(which: RegExp) {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    answerDelayMs: (path: string, method: string) =>
      armed && which.test(`${method} ${path}`) ? held.closed : 0,
  };
}

/** The reads a hold keeps back: the board's for a receipt the card follows on it, every read for the others. */
const HELD_READS: Record<TourHold['action'], RegExp> = {
  receipt: /^GET /,
  'receipt-then-board': /^GET \/board/,
  'receipt-on-view': /^GET \/board/,
  'last-release': /^GET /,
  reset: /^GET |^POST \/workspace\/reset/,
};

/** Opens the page at the address of the order the tour follows, with the development data brought to the cell's state. */
async function openIn(cell: TourCell, answerDelayMs?: (path: string, method: string) => Promise<void> | 0) {
  const w = cell.work;
  // A state between starts from the state before its action: a receipt already recorded only for the actions after it.
  const received = cell.hold
    ? cell.hold.action === 'last-release' || cell.hold.action === 'reset'
    : w.received;
  const { api } = renderPage(`#/orders/${reference().demonstration.orderId}`, {
    startState: w.decision === 'decided' || w.decidedBefore ? 'decided' : 'awaiting_decision',
    startReleased: w.released,
    ...cell.mock,
    ...(answerDelayMs ? { answerDelayMs } : {}),
  });
  if (received) await recordReceipt(api);
  if (!cell.hold && w.received && w.released && !w.toRelease) await releaseDueNow(api);
  await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
  // Opened at that order's address, the page shows its window, and its answer is read.
  await waitFor(() => expect(screen.getByTestId('evidence-heading')).not.toHaveTextContent('Loading'), {
    timeout: 20_000,
  });
}

const card = () => screen.findByRole('region', { name: 'Tour' });

const has = (id: string) => document.querySelector(`[data-testid="${id}"]`) !== null;
const text = (id: string) => document.querySelector(`[data-testid="${id}"]`)?.textContent ?? '';
/** What the Released banner and rows say of each release's packing task. */
const packingWords = () =>
  [...document.querySelectorAll('[data-testid^="released-packing-"]')]
    .filter((e) => !e.getAttribute('data-testid')!.startsWith('released-packing-list-'))
    .map((e) => e.textContent ?? '')
    .join(' | ');

/** What the page shows under the card at that moment, read for each card. */
function pageFacts(n: number): Record<string, boolean> {
  switch (n) {
    case 0:
      return {
        startHere: (document.querySelector('[data-kit-tour="board-queue"]')?.textContent ?? '').includes(
          'Start here',
        ),
      };
    case 1:
      return { whyNot: text('evidence-heading') === 'Why not?' };
    case 2:
      return {
        // The pick line names an option, or says "Waiting", "Analysing" or "Not analysed" in its place.
        pickShown: has('proposal-source'),
        tryAgain:
          within(screen.getByTestId('decision-area')).queryAllByRole('button', { name: /Try again/ }).length >
          0,
      };
    case 3:
      return {
        refresh: has('evidence-changed'),
        decideOffered: within(screen.getByTestId('decision-area'))
          .queryAllByRole('radio', { name: /Ask the dock/ })
          .some((r) => !(r as HTMLInputElement).disabled),
        decidedLine: has('decided-line'),
        tryAgain:
          within(screen.getByTestId('decision-area')).queryAllByRole('button', { name: /Try again/ }).length >
          0,
      };
    case 4:
      return {
        approved:
          has('todays-release-approved') ||
          /Released \d\d:\d\d/.test(screen.getByRole('region', { name: 'Release' }).textContent ?? ''),
        reviewOffered:
          has('review-today') && !(screen.getByTestId('review-today') as HTMLButtonElement).disabled,
      };
    case 5:
      return {
        // The release box reads "Planning again." in place of today's release.
        boxPlanning: has('todays-release-planning'),
        banner: has('released-banner'),
        releasedTab:
          within(screen.getByRole('region', { name: 'Orders' })).queryAllByRole('tab', { name: /^Released/ })
            .length > 0,
        packingList:
          within(screen.getByRole('region', { name: 'Release' })).queryAllByRole('link', {
            name: 'Packing list',
          }).length > 0,
        packingWaitsOrFailed: /Creating the packing task|Packing task not sent/.test(packingWords()),
      };
    case 6:
      return { ordersPlanning: /Planning again\./.test(text('board-due-now')) };
    default:
      return {};
  }
}

/** Each card's words against the page: what the card says is so must be on the page under it. */
function agrees(n: number, words: string, facts: Record<string, boolean>) {
  if (n === 0) expect(/Start here/.test(words)).toBe(facts.startHere);
  if (n === 1) expect(/cannot be packed/.test(words)).toBe(facts.whyNot);
  if (n === 2) {
    expect(/their pick/.test(words)).toBe(facts.pickShown);
    if (/Try again/.test(words)) expect(facts.tryAgain).toBe(true);
  }
  if (n === 3) {
    expect(/Refresh/.test(words)).toBe(facts.refresh);
    expect(/^(Decide|Choose a card, then press Decide)/.test(words)).toBe(facts.decideOffered);
    expect(/recorded/.test(words)).toBe(facts.decidedLine);
    expect(/Try again/.test(words)).toBe(facts.tryAgain);
  }
  if (n === 4) {
    expect(/orders are (already )?released[;:]/.test(words)).toBe(facts.approved);
    expect(/offers a review|Before anything is reserved/.test(words)).toBe(facts.reviewOffered);
  }
  if (n === 6 && facts.ordersPlanning) expect(words).not.toMatch(COUNTS);
  if (n === 5) {
    expect(/Here is the release's Packing list/.test(words)).toBe(facts.packingList);
    if (/are reserved/.test(words)) expect(facts.boxPlanning).toBe(false);
    if (/banner/.test(words)) expect(facts.banner).toBe(true);
    if (/Released tab/.test(words)) expect(facts.releasedTab).toBe(true);
    if (facts.packingWaitsOrFailed) expect(words).not.toMatch(/created|is made/);
  }
}

/** The receipt of the 117 packs, recorded on the shortage view through its dialog, the press left to the caller. */
async function previewReceipt(user: ReturnType<typeof userEvent.setup>) {
  await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: 20_000 }));
  const dialog = await screen.findByRole('dialog');
  await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
  await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
  await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
  await user.click(within(dialog).getByTestId('receipt-see'));
  await within(dialog).findByTestId('receipt-preview', {}, { timeout: 20_000 });
  return within(dialog).getByTestId('receipt-record');
}

const cardWords = () => document.querySelector('[data-kit-tour-card]')?.textContent ?? '';
const mainText = () => document.querySelector('main')?.textContent ?? '';

/**
 * Whether the card says more than the part it speaks of shows, in one sample: the options and their pick while the
 * pick line names none or the view is planning again, the orders line's counts while it reads "Planning again.".
 */
function saysMore(n: number, card: string): string | null {
  if (!card) return null;
  if (
    n === 3 &&
    /their pick/.test(card) &&
    (has('shortage-planning') || has('fix-pick-wait') || !has('fix-pick'))
  )
    return 'the options and their pick while the pick line names none';
  if (n === 7 && COUNTS.test(card) && /Planning again\./.test(text('board-due-now')))
    return 'the orders line\'s counts while it reads "Planning again."';
  if (n === 7 && /Planning again/.test(card) && !/Planning again\./.test(mainText()))
    return '"Planning again" over a view at rest';
  if (n === 6 && /are reserved/.test(card) && has('todays-release-planning'))
    return 'the lots reserved while the release box reads "Planning again."';
  return null;
}

/** Brings the page into the cell's state between, reads the card that is up beside its part, then lets it rest. */
async function inHold(cell: TourCell, hold: TourHold) {
  const user = userEvent.setup();
  const reads = heldReads(HELD_READS[hold.action]);
  await openIn(cell, reads.answerDelayMs);
  await user.click(screen.getByRole('button', { name: 'Take the tour' }));
  for (let n = 1; n <= hold.card; n += 1) {
    const c = await waitFor(
      async () => {
        const shown = await card();
        expect(within(shown).getByText(`The tour: step ${n} of 7`)).toBeInTheDocument();
        return shown;
      },
      { timeout: 15_000 },
    );
    if (n < hold.card) await user.click(within(c).getByTestId('kit-tour-forward'));
  }
  // The action, as the route takes it with that card up.
  let press: () => Promise<void>;
  if (hold.action === 'receipt') {
    const record = await previewReceipt(user);
    press = () => user.click(record);
  } else if (hold.action === 'receipt-then-board' || hold.action === 'receipt-on-view') {
    await user.click(
      within(screen.getByTestId(`shortage-${EPISODE}`)).getByRole('link', { name: 'See the shortage' }),
    );
    const record = await previewReceipt(user);
    press = () => user.click(record);
  } else if (hold.action === 'last-release') {
    const box = screen.getByRole('region', { name: 'Release' });
    await user.click(
      await within(box).findByRole('button', { name: /^Review today's release/ }, { timeout: 20_000 }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: 20_000 });
    press = () => user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
  } else {
    await user.click(screen.getByTestId('header-reset'));
    const dialog = await screen.findByRole('dialog', { name: /Reset/ }, { timeout: 20_000 });
    press = () => user.click(within(dialog).getByTestId('header-reset-confirm'));
  }
  const faults: string[] = [];
  const seen: string[] = [];
  const take = () => {
    const words = cardWords();
    if (words && !seen.includes(words)) seen.push(words);
    const fault = saysMore(hold.card, words);
    if (fault) faults.push(fault);
  };
  const observer = new MutationObserver(take);
  observer.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
  try {
    await pressAndRead(cell, hold, reads, press, user);
  } finally {
    observer.disconnect();
  }
  take();
  expect(faults).toEqual([]);
  expect(seen.length).toBeGreaterThan(0);
}

/** Presses the action with its reads held, reads the card while they are, then lets the page rest. */
async function pressAndRead(
  cell: TourCell,
  hold: TourHold,
  reads: ReturnType<typeof heldReads>,
  press: () => Promise<void>,
  user: ReturnType<typeof userEvent.setup>,
) {
  reads.arm();
  await press();
  if (hold.action === 'receipt-on-view') {
    // The view comes to rest on the new plan while the reader stays on it; the board is not read there.
    await screen.findByTestId('receipt-recorded', {}, { timeout: 20_000 });
    await waitFor(
      () => {
        expect(has('shortage-planning')).toBe(false);
        expect(mainText()).not.toMatch(/Planning again\./);
        expect(cardWords()).toContain(cell.onView!);
      },
      { timeout: 20_000 },
    );
    await new Promise((done) => setTimeout(done, 500));
    expect(cardWords()).toContain(cell.onView!);
    expect(cardWords()).not.toMatch(/Planning again/);
    reads.open();
    await user.click(screen.getByTestId('back-to-board'));
    await waitFor(() => expect(cardWords()).toMatch(COUNTS), { timeout: 20_000 });
    return;
  }
  if (hold.action === 'receipt-then-board') {
    await screen.findByTestId('receipt-recorded', {}, { timeout: 20_000 });
    // On the shortage view the card says the receipt is recorded and names the way back; on the board, the table's.
    await waitFor(() => expect(cardWords()).toContain(RECEIPT_ON_VIEW_WORDS), { timeout: 20_000 });
    await user.click(screen.getByTestId('back-to-board'));
    await waitFor(() => expect(screen.getByTestId('board-due-now')).toHaveTextContent('Planning again.'), {
      timeout: 20_000,
    });
  }
  // While the reads are held, the card is the table's for this state.
  await waitFor(() => expect(cardWords()).toContain(cell.words[hold.card - 1]), { timeout: 20_000 });
  if (hold.card === 7 && has('board-due-now'))
    expect(screen.getByTestId('board-due-now')).toHaveTextContent('Planning again.');
  if (hold.card === 3) expect(screen.getByTestId('shortage-planning')).toBeInTheDocument();
  reads.open();
  // Then the page rests, and the card follows it.
  await waitFor(() => expect(cardWords()).not.toContain(cell.words[hold.card - 1]), { timeout: 20_000 });
}

describe('the tour on the page, in each state of its table', () => {
  for (const cell of TOUR_TABLE.filter((c) => c.hold))
    it(`says only what is so: ${cell.name}`, () => inHold(cell, cell.hold!), 120_000);
  for (const cell of TOUR_TABLE.filter((c) => !c.hold))
    it(`says only what is so: ${cell.name}`, async () => {
      const user = userEvent.setup();
      await openIn(cell);
      // With a release approved, the cards are read beside the tab the page opens on, as a visitor taking the tour
      // later meets it: the sixth names no part that tab does not show.
      if (cell.work.released) {
        expect(cell.tab).toBeDefined();
        expect(
          within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { selected: true }),
        ).toHaveTextContent(new RegExp(`^${cell.tab}`));
      }
      await walk(cell, user);
      // Where the state is about the packing task, the cards are read again on the Released tab, whose banner says
      // where it stands.
      if (/packing task/.test(cell.name)) {
        await user.click(screen.getByRole('tab', { name: /^Released/ }));
        await waitFor(() => expect(packingWords()).not.toBe(''), { timeout: 20_000 });
        await walk(cell, user);
      }
    }, 120_000);
});

/** Starts the tour and reads every card and the finish against the table and the page under each. */
async function walk(cell: TourCell, user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole('button', { name: 'Take the tour' }));
  for (let n = 0; n < 7; n += 1) {
    const c = await waitFor(
      async () => {
        const shown = await card();
        expect(within(shown).getByText(`The tour: step ${n + 1} of 7`)).toBeInTheDocument();
        expect(within(shown).getByRole('heading', { name: cardTitle(n, cell.work) })).toBeInTheDocument();
        expect(shown).toHaveTextContent(cell.words[n]);
        return shown;
      },
      { timeout: 15_000 },
    );
    agrees(n, cell.words[n], pageFacts(n));
    // While the shortage is analysed the third and fourth cards say so and Next waits: it is never pressed for the
    // reader, so the walk ends there (each later card's words in this state are held by tour.test.tsx).
    const forward = within(c).getByTestId('kit-tour-forward');
    if (cell.work.decision === 'analysing' && (n === 2 || n === 3)) {
      expect(forward).toBeDisabled();
      expect(within(c).getByTestId('kit-tour-next')).toHaveTextContent(/^Next waits until /);
      return;
    }
    // The forward button says what pressing it does: it skips a step whose act is still the reader's to do.
    expect(forward).toHaveTextContent(forwardLabel(n === 6, asksFor(n + 1, cell.work)));
    expect(!!within(c).queryByTestId('kit-tour-turn')).toBe(asksFor(n + 1, cell.work));
    await user.click(within(c).getByTestId('kit-tour-forward'));
  }
  expect(await screen.findByText(cell.words[7])).toBeInTheDocument();
}
