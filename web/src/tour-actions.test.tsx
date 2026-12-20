// The tour while the reader does what a card asks: each card is read on every change of the page from the press on,
// beside the part of the page it speaks of (the proposal's pick, the Decide row, the Released banner's packing words, the
// board's orders line), and its words must never be behind that part, nor say more than it shows. A decision, a release,
// a receipt and the last release each change the card as the page shows the change.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { receiptReference } from '@/devmock/receipts';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';
import {
  APPROVED_WORDS,
  COUNTS,
  DECIDED_WORDS,
  HELD_WORDS,
  RECEIPT_HELD_WORDS,
  RECEIPT_ON_VIEW_WORDS,
  SAVING_WORDS,
} from '@/test/tourTable';
import { NEXT, shownTitle, TOUR_TITLES } from '@/tour';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
const A91 = receiptReference().shipments.a91f55ee.id;

const card = () => screen.findByRole('region', { name: 'Tour' });
const region = (name: string) => screen.getByRole('region', { name });
const has = (id: string) => document.querySelector(`[data-testid="${id}"]`) !== null;
const words = () => document.querySelector('[data-kit-tour-card]')?.textContent ?? '';
const text = (id: string) => document.querySelector(`[data-testid="${id}"]`)?.textContent ?? '';
/** What the Released banner and rows say of each release's packing task. */
const packingWords = () =>
  [...document.querySelectorAll('[data-testid^="released-packing-"]')]
    .filter((e) => !e.getAttribute('data-testid')!.startsWith('released-packing-list-'))
    .map((e) => e.textContent ?? '')
    .join(' | ');

/** The parts of the page the cards speak of, as they read in one sample. */
function parts() {
  return {
    pickShown: has('proposal-source'),
    viewPlanning: has('shortage-planning'),
    refresh: has('evidence-changed'),
    decideOffered:
      document.querySelectorAll('[data-testid="decision-area"] [role="radiogroup"] input:not([disabled])')
        .length > 0,
    packing: packingWords(),
    ordersLine: text('board-due-now'),
    // The release box reads "Planning again." in place of today's release.
    boxPlanning: has('todays-release-planning'),
    banner: has('released-banner'),
    // Some part of the view says it is planning again; none does once it has come to rest.
    mainPlanning: /Planning again\./.test(document.querySelector('main')?.textContent ?? ''),
  };
}

/** Where a card says more than the part it speaks of shows, in one sample; null where it does not. */
function saysMore(card: string, p: ReturnType<typeof parts>): string | null {
  if (!card) return null;
  if (/their pick/.test(card) && (!p.pickShown || p.viewPlanning))
    return 'options and a pick the block does not show';
  if (/Decide here|press Decide/.test(card) && p.refresh)
    return 'a decision asked for while the row offers "Refresh"';
  if (/created/.test(card) && /Creating the packing task|Packing task not sent/.test(p.packing))
    return '"created" while the banner says the task is being created or was not sent';
  if (COUNTS.test(card) && /Planning again\./.test(p.ordersLine))
    return 'the orders line\'s counts while it reads "Planning again."';
  if (/step 6 of 7/.test(card) && /are reserved/.test(card) && p.boxPlanning)
    return 'the lots reserved while the release box reads "Planning again."';
  if (/banner/.test(card) && !p.banner) return 'a banner the page is not showing';
  if (/step 7 of 7/.test(card) && /Planning again/.test(card) && !p.mainPlanning)
    return '"Planning again" on the seventh card over a view at rest';
  return null;
}

/** Reads the card and every part it may speak of on every change of the page, until stopped. */
function watch() {
  const s = sample(parts);
  return {
    ...s,
    faults: () => s.samples.map((x) => saysMore(x.card, x.page)).filter((f): f is string => f !== null),
  };
}

/** Reads the card and the page under it on every change of the page, until stopped. */
function sample<T>(read: () => T) {
  const samples: { card: string; page: T }[] = [];
  const take = () => samples.push({ card: words(), page: read() });
  const observer = new MutationObserver(take);
  observer.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
  take();
  return { samples, stop: () => observer.disconnect() };
}

/** Opens the page on a first visit, starts the tour and goes to the card numbered `n`. */
async function tourAt(n: number, options: Parameters<typeof renderPage>[1] = {}) {
  const user = userEvent.setup();
  const view = renderPage('#/', options);
  await screen.findByTestId('board-summary', {}, { timeout: WAIT });
  await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
  await waitFor(() => expect(screen.getByTestId('evidence-heading')).not.toHaveTextContent('Loading'), {
    timeout: WAIT,
  });
  await user.click(screen.getByRole('button', { name: 'Take the tour' }));
  for (let i = 1; i <= n; i += 1) {
    const shown = await waitFor(
      async () => {
        const c = await card();
        expect(within(c).getByText(`The tour: step ${i} of 7`)).toBeInTheDocument();
        expect(within(c).getByRole('heading', { name: shownTitle(TOUR_TITLES[i - 1]) })).toBeInTheDocument();
        return c;
      },
      { timeout: WAIT },
    );
    if (i >= n) continue;
    // A card whose Next waits (the shortage still read or analysed) is gone on from once it can be.
    const forward = within(shown).getByTestId('kit-tour-forward');
    await waitFor(() => expect(forward).toBeEnabled(), { timeout: WAIT });
    await user.click(forward);
  }
  return { user, ...view };
}

/** Every read of the board held while armed. */
function boardReads() {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    answerDelayMs: (path: string, method: string) =>
      armed && method === 'GET' && path.startsWith('/board') ? held.closed : 0,
  };
}

/** Every read of the shortage and the board held while armed, as a slow instance answers them. */
function slowReads() {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    answerDelayMs: (path: string, method: string) =>
      armed && method === 'GET' && /^\/(shortages|board)/.test(path) ? held.closed : 0,
  };
}

describe('the tour while the reader does what its card asks', () => {
  it('says the decision is being saved from its answer, then recorded as the page says "Decided"', async () => {
    const slow = slowReads();
    // The board reads the list while the issue is still being raised; on the shortage view the list is not read again,
    // so the page holds an older state there than the shortage's own answer.
    const { user } = await tourAt(4, {
      answerDelayMs: slow.answerDelayMs,
      startState: 'raising',
      analysisMs: 2000,
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    // While the issue is still being raised the cards are drawn but cannot be chosen yet: the card is pressed once it can.
    await waitFor(() => expect(within(area).getByRole('radio', { name: /Ask the dock/ })).toBeEnabled(), {
      timeout: WAIT,
    });
    await user.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    expect(words()).toMatch(/Choose a card, then press Decide under the cards/);
    const s = sample(() => ({
      decided: has('decided-line'),
      // A button that decides: the next step named after the decision is not one, nor the copy of the message for
      // the call the decision leaves to the reader, nor "Not here yet", which opens what to do if the dock says no,
      // nor the link to the product's own record of the issue.
      offered: !!document.querySelector(
        '[data-testid="decision-area"] button:not([disabled]):not([data-testid="next-step"]):not([data-testid="dock-brief-copy"]):not([data-testid="not-here-yet"]):not([data-testid="decided-see-issue"])',
      ),
      text: document.querySelector('main')?.textContent ?? '',
    }));
    const beside = watch();
    // From the press on, every read of the state after it waits: what the page shows meanwhile comes from the answer.
    slow.arm();
    await user.click(ask);
    await waitFor(() => expect(words()).toContain(SAVING_WORDS), { timeout: WAIT });
    // Under the card: the choice is being saved, nothing asks for it, and the old state's sentences are gone.
    const main = screen.getByRole('main');
    expect(main).not.toHaveTextContent(/waiting for the decision|Decision needed/);
    expect(screen.queryByTestId('fix-decide')).toBeNull();
    expect(within(main).getByText(/Saving the decision in Supply Chain Orchestrator\./)).toBeInTheDocument();
    slow.open();
    await screen.findByTestId('decided-line', {}, { timeout: WAIT });
    await waitFor(() => expect(words()).toContain(DECIDED_WORDS), { timeout: WAIT });
    s.stop();
    beside.stop();
    expect(beside.faults()).toEqual([]);
    const from = s.samples.findIndex((x) => x.card.includes(SAVING_WORDS));
    expect(from).toBeGreaterThan(0);
    for (const x of s.samples.slice(from)) {
      // Never behind the page: once it says "Decided", so does the card; and nothing asks for the decision again.
      if (x.page.decided && x.card) expect(x.card).toContain(DECIDED_WORDS);
      expect(x.card).not.toMatch(/Decide here|press Decide/);
      expect(x.page.offered).toBe(false);
      expect(x.page.text).not.toMatch(/waiting for the decision|Decision needed/);
    }
    // Before the answer the card asks for the decision only while the page still offers it or is sending it.
    for (const x of s.samples.slice(0, from)) expect(x.page.decided).toBe(false);
  }, 90_000);

  it('keeps the sixth card when the reader closes the review with Escape', async () => {
    const { user } = await tourAt(5);
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    await waitFor(() => expect(words()).toMatch(/Releasing reserves the lots once/), { timeout: WAIT });
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull(), {
      timeout: WAIT,
    });
    // The review reserved nothing, and the tour stays where it is: the sixth card, its press still the reader's.
    await waitFor(() => expect(words()).toMatch(/The tour: step 6 of 7/), { timeout: WAIT });
    expect(words()).not.toMatch(/approved/);
  }, 90_000);

  it('goes on from the sixth card in an open review by pressing Discard this preview, so the seventh stands on the page', async () => {
    const { user, calls } = await tourAt(5);
    // The fifth card's Next opens the review; the sixth card stands in its dock.
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    await waitFor(() => expect(within(review).getByText('The tour: step 6 of 7')).toBeInTheDocument(), {
      timeout: WAIT,
    });
    const discard = within(review).getByTestId('release-discard');
    // Discard is not asked of the reader: it carries no mark of the tour's.
    expect(discard).not.toHaveAttribute('data-kit-tour-try');
    const skip = within(within(review).getByRole('region', { name: 'Tour' })).getByTestId('kit-tour-forward');
    expect(skip).toHaveTextContent('Skip this step');
    await user.click(skip);
    // The press is shown, then made: the review is put away, and the seventh card stands on the page, saying so.
    expect(await screen.findByTestId('kit-tour-press-pointer')).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull(), {
      timeout: WAIT,
    });
    const seventh = await waitFor(
      async () => {
        const c = await card();
        expect(within(c).getByText('The tour: step 7 of 7')).toBeInTheDocument();
        return c;
      },
      { timeout: WAIT },
    );
    expect(seventh.closest('[role="dialog"]')).toBeNull();
    expect(seventh).toHaveTextContent('Skipped: the tour pressed Discard this preview.');
    // Nothing was released.
    expect(calls.some((r) => r.method === 'POST' && /\/releases$/.test(new URL(r.url).pathname))).toBe(false);
    // Back from the seventh card is the sixth again, on the page, asking for the review.
    await user.click(within(seventh).getByRole('button', { name: 'Back' }));
    await waitFor(async () => expect(await card()).toHaveTextContent('The tour: step 6 of 7'), {
      timeout: WAIT,
    });
    expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull();
    expect(await card()).toHaveTextContent(NEXT.approve);
  }, 90_000);

  it('leaves the reader on the sixth card when they press Discard this preview themselves', async () => {
    const { user } = await tourAt(5);
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    await waitFor(() => expect(words()).toMatch(/Releasing reserves the lots once/), { timeout: WAIT });
    await user.click(within(review).getByTestId('release-discard'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull(), {
      timeout: WAIT,
    });
    await waitFor(() => expect(words()).toMatch(/The tour: step 6 of 7/), { timeout: WAIT });
    expect(words()).not.toMatch(/step 7 of 7|pressed Discard/);
  }, 90_000);

  it("goes on to the sixth card on the reader's own press of Review, and the sixth follows the approval", async () => {
    const slow = boardReads();
    const { user } = await tourAt(5, { answerDelayMs: slow.answerDelayMs });
    expect(words()).toMatch(/Before anything is reserved/);
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    const again = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    // The reader's press is the fifth card's: the tour goes on to the sixth, in the review, and says what was pressed.
    // The review reserves nothing: nothing is said to be approved.
    await waitFor(() => expect(words()).toMatch(/Releasing reserves the lots once/), { timeout: WAIT });
    expect(words()).toMatch(/You pressed Review today's release\./);
    expect(words()).not.toMatch(/approved/);
    const s = sample(() => ({
      packingList: within(region('Release')).queryAllByRole('link', { name: 'Packing list' }).length > 0,
      packing: packingWords(),
      boxPlanning: has('todays-release-planning'),
    }));
    const beside = watch();
    // The board's reads after the approval answer late: the release box reads "Planning again." meanwhile.
    slow.arm();
    await user.click(within(again).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await within(region('Release')).findByRole('link', { name: 'Packing list' }, { timeout: WAIT });
    await waitFor(() => expect(screen.getByTestId('todays-release-planning')).toBeInTheDocument(), {
      timeout: WAIT,
    });
    // While the box reads "Planning again." the sixth card is the held card, the Packing list drawn or not.
    await waitFor(() => expect(words()).toContain(HELD_WORDS), { timeout: WAIT });
    slow.open();
    await waitFor(() => expect(words()).toContain(APPROVED_WORDS), { timeout: WAIT });
    expect(has('todays-release-planning')).toBe(false);
    // The Released banner says the packing task is being made while the card is up, until the product makes it.
    await waitFor(() => expect(packingWords()).toMatch(/Creating the packing task/), { timeout: WAIT });
    s.stop();
    beside.stop();
    expect(beside.faults()).toEqual([]);
    for (const x of s.samples) {
      if (x.page.packingList && !x.page.boxPlanning && x.card)
        expect(x.card).toMatch(/The lots are reserved/);
      if (x.page.boxPlanning && /step 6 of 7/.test(x.card)) expect(x.card).toContain(HELD_WORDS);
      if (/The lots are reserved/.test(x.card)) {
        expect(x.page.packingList).toBe(true);
        expect(x.page.boxPlanning).toBe(false);
      }
      expect(x.card).not.toMatch(/created/);
    }
    expect(
      s.samples.some(
        (x) => /The lots are reserved/.test(x.card) && /Creating the packing task/.test(x.page.packing),
      ),
    ).toBe(true);
  }, 90_000);

  it('says on the sixth card where the packing task stands from the banner, when the product does not accept it', async () => {
    const { user } = await tourAt(6, { handoffMs: 300, packingFailures: 1 });
    expect(words()).toMatch(/asks Supply Chain Orchestrator for a packing task/);
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    const beside = watch();
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(() => expect(packingWords()).toMatch(/Packing task not sent/), { timeout: WAIT });
    await waitFor(() => expect(words()).toMatch(/the Released tab says where its packing task stands/), {
      timeout: WAIT,
    });
    beside.stop();
    expect(beside.faults()).toEqual([]);
    expect(
      beside.samples.some((x) => /Packing task not sent/.test(x.page.packing) && /reserved/.test(x.card)),
    ).toBe(true);
  }, 90_000);

  it('names the options and their pick on the third card only once the block shows them', async () => {
    // Each step of the analysis takes long enough that the card's waiting form is seen on a loaded machine too.
    const { user } = await tourAt(2, { startState: 'raising', analysisMs: 6000 });
    const beside = watch();
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await waitFor(() => expect(words()).toMatch(/The tour: step 3 of 7/), { timeout: WAIT });
    await waitFor(() => expect(words()).toMatch(/options and the rules' pick appear once/), {
      timeout: WAIT,
    });
    expect(screen.getByTestId('fix-pick-wait')).toBeInTheDocument();
    await waitFor(
      () =>
        expect(words()).toMatch(
          /the options the rules produce, kept in Supply Chain Orchestrator's issue analysis, \(3\) their pick/,
        ),
      {
        timeout: WAIT,
      },
    );
    expect(screen.queryByTestId('fix-pick-wait')).toBeNull();
    beside.stop();
    expect(beside.faults()).toEqual([]);
  }, 90_000);

  it('says on the fourth card that the evidence changed when the row offers "Refresh", and decides only after it', async () => {
    let changed = false;
    const { user } = await tourAt(4, { evidenceChanged: () => changed });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT });
    expect(words()).toMatch(/Choose a card, then press Decide under the cards/);
    const beside = watch();
    // The evidence moves under the awaited shortage: the view keeps the proposal it showed, read only, until "Refresh".
    changed = true;
    await screen.findByTestId('evidence-changed', {}, { timeout: WAIT });
    await waitFor(() => expect(words()).toMatch(/The evidence changed since these options were made/), {
      timeout: WAIT,
    });
    expect(words()).not.toMatch(/Decide here|press Decide/);
    changed = false;
    await user.click(screen.getByTestId('refresh'));
    await within(await screen.findByTestId('decision-area')).findByRole(
      'radio',
      { name: /Ask the dock/ },
      { timeout: WAIT },
    );
    await waitFor(() => expect(words()).toMatch(/Choose a card, then press Decide under the cards/), {
      timeout: WAIT,
    });
    beside.stop();
    expect(beside.faults()).toEqual([]);
    // From the moment the row shows the evidence changed, the card does in the same sample.
    for (const x of beside.samples)
      if (x.page.refresh && x.card)
        expect(x.card).toMatch(/The evidence changed since these options were made/);
  }, 90_000);

  it('says a receipt is recorded as its confirmation shows, and stays true through the last release', async () => {
    const { user } = await tourAt(7, { startReleased: true });
    expect(words()).toMatch(/A shipment of candy canes is expected today/);
    await user.click(
      within(screen.getByTestId(`shortage-${EPISODE}`)).getByRole('link', { name: 'See the shortage' }),
    );
    await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: WAIT }));
    const dialog = await screen.findByRole('dialog');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview', {}, { timeout: WAIT });
    const s = sample(() => ({ recorded: has('receipt-recorded') }));
    const beside = watch();
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded', {}, { timeout: WAIT });
    // Recorded, and the board not read again since: the card says so and follows the orders line once it is.
    await waitFor(() => expect(words()).toContain(RECEIPT_ON_VIEW_WORDS), { timeout: WAIT });
    // The view comes to rest on the new plan while the reader stays on it: the card says no "Planning again" there.
    await waitFor(() => expect(has('shortage-planning')).toBe(false), { timeout: WAIT });
    await new Promise((done) => setTimeout(done, 500));
    expect(words()).toContain(RECEIPT_ON_VIEW_WORDS);
    s.stop();
    for (const x of s.samples) {
      // A card being placed again for a moment has no words; any words it has are true.
      if (x.page.recorded && x.card) expect(x.card).toMatch(/The receipt is recorded and counts as stock/);
      if (/receipt is (already )?recorded/.test(x.card)) expect(x.page.recorded).toBe(true);
    }
    // The last three released with the card open: it stays true, and the finish says the route was followed.
    await user.click(screen.getByTestId('back-to-board'));
    await waitFor(() => expect(words()).toMatch(/orders due today are ready to release/), { timeout: WAIT });
    expect(screen.getByTestId('board-due-now')).not.toHaveTextContent('Planning again.');
    const review = await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT });
    await user.click(
      await within(review).findByRole('button', { name: /^Review today's release/ }, { timeout: WAIT }),
    );
    const dialogTwo = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    const after = sample(() => null);
    await user.click(within(dialogTwo).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(
      () => expect(screen.getByTestId('board-due-now')).toHaveTextContent(/97 of 97 orders released/),
      {
        timeout: WAIT,
      },
    );
    after.stop();
    beside.stop();
    // Through the last release the card names the orders line's counts only while that line shows them.
    expect(beside.faults()).toEqual([]);
    for (const x of after.samples) if (x.card) expect(x.card).toMatch(/A receipt is recorded/);
    expect(
      beside.samples.some(
        (x) => x.card.includes(RECEIPT_HELD_WORDS) && /Planning again\./.test(x.page.ordersLine),
      ),
    ).toBe(true);
    await user.click(within(await card()).getByRole('button', { name: 'Finish' }));
    expect(
      await screen.findByText('You followed the route from the board to the last release.'),
    ).toBeInTheDocument();
  }, 120_000);
});

describe('the tour with no order selected', () => {
  it("selects the order the tour follows on its second card, at once, and shows that order's answer", async () => {
    const user = userEvent.setup();
    renderPage('#/');
    await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).not.toHaveTextContent('Loading'), {
      timeout: WAIT,
    });
    const selected = window.location.hash;
    expect(selected).toMatch(/^#\/orders\//);
    // The board's address alone: no order is selected now.
    window.location.hash = '#/';
    await waitFor(() => expect(screen.queryByTestId('evidence-heading')).toBeNull(), { timeout: WAIT });
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    const started = Date.now();
    await waitFor(
      async () => {
        const c = await card();
        expect(within(c).getByText('The tour: step 2 of 7')).toBeInTheDocument();
        expect(c).toHaveTextContent(/Why this order cannot be packed today/);
      },
      { timeout: WAIT },
    );
    // Well before a missing section is given up on (ten seconds), and on the order the tour follows.
    expect(Date.now() - started).toBeLessThan(5_000);
    expect(window.location.hash).toBe(selected);
    expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?');
  }, 60_000);
});
