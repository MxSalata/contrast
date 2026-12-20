import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { ReactNode } from 'react';
import { afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import {
  finishFor,
  stepForRole,
  TourProvider,
  tourKey,
  useTourContext,
  WORD_BUDGET,
  wordCount,
} from '@/kit/tour';
import { dueNowCalmLine, releaseThese } from '@/api/words';
import { renderUi } from '@/test/render';
import {
  APPROVE_STEP,
  APPROVE_TARGET,
  HEADLINE_TARGET,
  PACKING_BACK_TARGET,
  PACKING_CARD,
  PACKING_PAGE,
  RECEIPT_END_CARD,
  RECEIPT_STEP,
  RECEIPT_TARGET,
  SHORTAGE_PAGE,
  TOUR,
  TOUR_ROUTE,
  TOUR_TITLES,
  cardTitle,
  decisionOf,
  RECEIPT_TITLE_UNRELEASED,
  shownTitle,
  EVERY_STATE,
  finishOf,
  HELD_CARD,
  RECEIPT_HELD_CARD,
  RECEIPT_RECORDED_CARD,
  RECEIPT_VIEW_CARD,
  RESET_OFFER,
  roleOf,
  routeEnded,
  TOUR_CHAPTER,
  NEXT,
  type Work,
  choiceLineOf,
} from '@/tour';
import type { ShortageDetail } from '@/api/types';
import { createMockApi } from '@/devmock/api';
import { lineText, plainForms } from '@/panels/board/firstLine';
import countsAnswer from '@/panels/shortage/packs-counts.json';
import { asksFor, COUNTS, standsBy, TOUR_TABLE } from '@/test/tourTable';
import { TourOffer } from '@/TourOffer';

beforeAll(() => {
  window.scrollTo = () => {};
});
afterEach(() => {
  localStorage.clear();
  vi.restoreAllMocks();
});

const steps = () => TOUR.chapters.flatMap((c) => c.steps);

/** A mark's number in a card's words, "(1)": a button to its section, not a figure. */
const MARK_NUMBERS = /\(\d\)/g;

/**
 * The headline at the route's end as the page writes it (BoardSummary's calm line): every order due now released,
 * and the shortages for later dates waiting for their decisions.
 */
const ROUTE_END_LINE = (() => {
  const line = dueNowCalmLine({
    ready: 0,
    open: 0,
    short: 0,
    noLastingStock: 0,
    released: 97,
    laterShortages: 2,
    laterDecisions: 2,
  });
  if (!line) throw new Error("The route's end has no calm line.");
  return `${line.head} ${line.tail}`;
})();

describe("the tour's data", () => {
  it("reads its seven titles, in order, from the one JSON file the README and the judges' page are held to", () => {
    const file: unknown = JSON.parse(readFileSync(resolve(__dirname, 'tour-titles.json'), 'utf8'));
    expect(file).toEqual([
      'The board',
      "What Lakeview Supermarket's order needs",
      'The shortage and its options',
      'Choose Ask the dock, then Decide',
      "Review today's release",
      'Release these 94 orders',
      'Record the 117 packs and release the last 3',
    ]);
    expect(TOUR_TITLES).toEqual(file);
    // Shown, a title keeps a short figure at its end on one line with the word before it: the seventh's "last 3".
    expect(steps().map((s) => s.title)).toEqual(TOUR_TITLES.map(shownTitle));
    expect(steps()[6].title).toBe('Record the 117 packs and release the last\u00a03');
    expect(
      steps()
        .slice(0, 6)
        .map((s) => s.title),
    ).toEqual(TOUR_TITLES.slice(0, 6));
    expect(TOUR.order[TOUR_ROUTE]).toHaveLength(7);
  });

  it("titles the seventh card by the release made: the last 3 once one is made, today's orders while none is", () => {
    for (const w of EVERY_STATE) {
      const shown = stepForRole(steps()[6], roleOf(w)).title;
      expect(shown, roleOf(w)).toBe(
        w.released ? 'Record the 117 packs and release the last\u00a03' : RECEIPT_TITLE_UNRELEASED,
      );
      expect(cardTitle(6, w), roleOf(w)).toBe(shown);
      expect(wordCount(shown)).toBeLessThanOrEqual(WORD_BUDGET.title);
      // The other cards keep the list's titles in every state.
      for (let n = 0; n < 6; n += 1) expect(stepForRole(steps()[n], roleOf(w)).title).toBe(TOUR_TITLES[n]);
    }
  });

  it("names the review's own Release button on the sixth card, as the review draws it for today's 94 orders", () => {
    expect(TOUR_TITLES[5]).toBe(releaseThese(94));
    expect(NEXT.approve).toBe(`Your turn: press ${releaseThese(94)} in Review today's release.`);
    expect(NEXT.approve).not.toMatch(/the Release button/);
  });

  it('points each step at a section the page carries, and names no figure', () => {
    expect(steps().map((s) => [s.id, s.target, s.page])).toEqual([
      ['board', 'board-queue', '/'],
      ['why-not', 'evidence', '/'],
      ['options', 'shortage', '/shortages'],
      ['decide', 'shortage-decide', '/shortages'],
      ['release', 'release', '/'],
      ['approve', APPROVE_TARGET, '/'],
      ['receipt', RECEIPT_TARGET, '/'],
    ]);
    // The seventh stands on the board and on the shortage view, where the person goes to record the receipt; the sixth
    // on the board and on the release's Packing list, which its card speaks of.
    expect(steps().find((s) => s.id === 'receipt')?.alsoOn).toEqual([SHORTAGE_PAGE]);
    expect(steps().find((s) => s.id === 'approve')?.alsoOn).toEqual([PACKING_PAGE]);
    expect(steps().filter((s) => s.id !== 'receipt' && s.id !== 'approve' && s.alsoOn)).toEqual([]);
    // The reading steps are titled as what they show, not as orders: their cards ask for no press.
    for (const s of steps().slice(0, 3)) {
      expect(s.title).not.toMatch(/^(Open|See|Why not\?)/);
      expect(s.turn).toBeFalsy();
    }
    // The second names the control that opens its window, so the tour can open it when the board shows none.
    expect(steps().map((s) => s.open)).toEqual([undefined, 'why-not', ...Array(5).fill(undefined)]);
    for (const s of steps()) expect(s.say.replace(MARK_NUMBERS, '')).not.toMatch(/\d/);
    // On a first visit nothing is decided: the decision's card asks for the decision, and says nothing is recorded.
    expect(steps().find((s) => s.id === 'decide')?.say).toBe(
      'Choose a card, then press Decide under the cards. Contrast does not contact the dock or the supplier: that call is yours. Nothing is released.',
    );
    expect(TOUR.routes[0]).toMatchObject({
      label: 'The tour',
      stepLine: 'The tour: step {n} of {m}',
      estimate: false,
      finish: 'The tour showed the route from the board to the last release.',
    });
    expect(TOUR.chapters[0].title).toBe('From the board to the last release');
  });
});

describe("the decision's state the fourth card follows", () => {
  const shortage = (state: string, issue: string | null, more: Record<string, unknown> = {}) =>
    ({
      state,
      decisionIssue: issue === null ? null : { state: issue, chosen: null, failureCause: null, ...more },
    }) as unknown as Parameters<typeof decisionOf>[0];

  it('reads it as the decision area under the card shows it', () => {
    expect(decisionOf(undefined)).toBe('awaiting');
    expect(decisionOf(shortage('decision_required', 'awaiting_decision'))).toBe('awaiting');
    expect(decisionOf(shortage('decision_required', null))).toBe('analysing');
    expect(decisionOf(shortage('decision_required', 'raising'))).toBe('analysing');
    expect(decisionOf(shortage('decision_required', 'analysing'))).toBe('analysing');
    expect(decisionOf(shortage('decision_required', 'deciding'))).toBe('saving');
    // Contrast already holds the action ("Decided" above) while the product's issue is still deciding.
    expect(decisionOf(shortage('action_outstanding', 'deciding'))).toBe('held');
    expect(decisionOf(shortage('action_outstanding', 'decided'))).toBe('decided');
    expect(decisionOf(shortage('decision_required', 'failed'))).toBe('failed');
    expect(decisionOf(shortage('decision_required', 'failed', { chosen: { optionId: 'ask_dock' } }))).toBe(
      'kept',
    );
    expect(decisionOf(shortage('decision_required', 'failed', { failureCause: 'worklist' }))).toBe(
      'worklist',
    );
    expect(decisionOf(shortage('resolved', 'decided'))).toBe('closed');
    expect(decisionOf(shortage('resolved', 'awaiting_decision'))).toBe('closed');
    // "The evidence changed" and "Refresh" in place of the Decide row: a kept proposal, a changed evidence, an issue
    // replaced.
    expect(decisionOf(shortage('decision_required', 'awaiting_decision'), true)).toBe('changed');
    expect(decisionOf(shortage('decision_required', 'superseded'))).toBe('changed');
    expect(decisionOf(shortage('decision_required', null), true)).toBe('analysing');
    expect(decisionOf(shortage('resolved', 'awaiting_decision'), true)).toBe('closed');
  });
});

describe('the tour says only what is so, in every state', () => {
  const say = (id: string, w: Work) =>
    stepForRole(
      steps().find((s) => s.id === id)!,
      roleOf(w),
    ).say;
  const ids = ['board', 'why-not', 'options', 'decide', 'release', 'approve', 'receipt'];
  const DECIDE = '[data-testid="decide-button"]';
  /** The seventh step as it reads on the shortage view, where the reader goes to record the receipt. */
  const onView = (w: Work) =>
    stepForRole(
      steps().find((s) => s.id === 'receipt')!,
      roleOf(w),
      SHORTAGE_PAGE,
    );
  const finish = (w: Work) => finishFor(TOUR.routes[0], roleOf(w));

  it('names each state by what holds in it, and tells every state apart', () => {
    expect(EVERY_STATE).toHaveLength(20480);
    expect(new Set(EVERY_STATE.map(roleOf)).size).toBe(20480);
    expect(roleOf(TOUR_TABLE[0].work)).toBe('awaiting toRelease');
    expect(roleOf(TOUR_TABLE[8].work)).toBe('awaiting released received orderReady');
  });

  it('reads each card and the finish as the table has them, in each state of the table', () => {
    for (const cell of TOUR_TABLE) {
      const words = [...ids.map((id) => say(id, cell.work)), finish(cell.work)];
      expect({ state: cell.name, words }).toEqual({ state: cell.name, words: cell.words });
      // Where the table reads the seventh card on the shortage view, its words there.
      if (cell.onView) expect([cell.name, onView(cell.work).say]).toEqual([cell.name, cell.onView]);
    }
  });

  it('never says a thing is done that still waits, nor asks for a thing done, in any state', () => {
    for (const held of EVERY_STATE) {
      const state = roleOf(held);
      // While what a card speaks of is held back after the reader's own change, the card says so, and nothing else.
      const heldBack: Record<string, boolean> = {
        board: held.planning || held.releasesHeld,
        'why-not': held.planning,
        // A view that draws no shortage shows no "Planning again." either: those two cards take its own form.
        options: held.shortageHeld && !held.shortageUnread,
        decide: held.shortageHeld && !held.shortageUnread,
        release: held.planning || held.releasesHeld,
        approve: held.releasesHeld,
        receipt: held.planning && !held.received,
      };
      for (const id of ids)
        expect([state, id, say(id, held) === HELD_CARD]).toEqual([state, id, heldBack[id]]);
      // The seventh card names the orders line's counts only while that line shows them: while it shows none after a
      // receipt (it reads "Planning again.", or the reader is on the shortage view) the card says the receipt is
      // recorded, and that the line gives the counts once the new plan is read; never "Planning again" once one is.
      expect([state, say('receipt', held) === RECEIPT_HELD_CARD]).toEqual([
        state,
        held.received && held.noCounts,
      ]);
      if (held.noCounts) expect([state, COUNTS.test(say('receipt', held))]).toEqual([state, false]);
      if (held.received) expect([state, /Planning again/.test(say('receipt', held))]).toEqual([state, false]);
      // The sixth card names the Released tab, never a banner the page may not be showing.
      expect([state, /banner/.test(say('approve', held))]).toEqual([state, false]);
      if (held.planning || held.releasesHeld)
        expect([state, /^You followed/.test(finish(held)!)]).toEqual([state, false]);
      if (held.planning || held.releasesHeld || held.shortageHeld) continue;
      // While the shortage view draws no shortage the third and fourth cards have their own form, checked below for
      // every state; every other check reads the state as the view would draw it.
      expect([state, /not on the page yet/.test(say('options', held))]).toEqual([state, held.shortageUnread]);
      expect([state, /not on the page yet/.test(say('decide', held))]).toEqual([state, held.shortageUnread]);
      const w = { ...held, shortageUnread: false };
      const card = Object.fromEntries(ids.map((id) => [id, say(id, w)]));
      const made = ['decided', 'saving', 'held', 'kept'].includes(w.decision);
      // The first card names "Start here" only while it is on the board: before any decision or release.
      expect([state, /Start here/.test(card.board)]).toEqual([
        state,
        !made && !w.decidedBefore && !w.released,
      ]);
      expect([state, /already made/.test(card.board)]).toEqual([
        state,
        made || (w.decidedBefore && !w.received),
      ]);
      // After a receipt that followed a decision, with no new one, the shortage asks for one again.
      expect([state, /asks for a new decision/.test(card.board)]).toEqual([
        state,
        !made && w.decidedBefore && w.received,
      ]);
      expect([state, /orders are (already )?released here/.test(card.board)]).toEqual([state, w.released]);
      // The second: why the order cannot be packed, only while the order beside the board is short.
      expect([state, /cannot be packed/.test(card['why-not'])]).toEqual([state, !w.orderReady]);
      // The fourth: "recorded" only once the decision is; "Decide" only while the cards and their Decide button wait;
      // being saved only while it is; "Try again" only where the page offers it; and no decision asked for before the
      // options are there.
      expect([state, /recorded/.test(card.decide)]).toEqual([
        state,
        w.decision === 'decided' || w.decision === 'held',
      ]);
      expect([state, /still saving/.test(card.decide)]).toEqual([state, w.decision === 'held']);
      expect([state, /^(Decide|Choose a card, then press Decide)/.test(card.decide)]).toEqual([
        state,
        w.decision === 'awaiting',
      ]);
      expect([state, /being saved/.test(card.decide)]).toEqual([state, w.decision === 'saving']);
      expect([state, /Try again/.test(card.decide)]).toEqual([
        state,
        ['failed', 'kept', 'worklist'].includes(w.decision),
      ]);
      expect([state, /is analysing the shortage\. Its options appear here/.test(card.decide)]).toEqual([
        state,
        w.decision === 'analysing',
      ]);
      // "Refresh", and no "Decide", where the page shows the evidence changed in place of the Decide row.
      expect([state, /Refresh/.test(card.decide)]).toEqual([state, w.decision === 'changed']);
      // The third: the options and their pick only while the pick line names one; else when they come, or that the
      // analysis did not finish and "Try again".
      expect([
        state,
        /the options the rules produce, kept in Supply Chain Orchestrator's issue analysis, \(3\) their pick/.test(
          card.options,
        ),
      ]).toEqual([state, !w.noOptions]);
      expect([state, /appear once Supply Chain Orchestrator has analysed it/.test(card.options)]).toEqual([
        state,
        w.noOptions && !['failed', 'kept', 'worklist'].includes(w.decision),
      ]);
      expect([state, /Try again/.test(card.options)]).toEqual([
        state,
        w.noOptions && ['failed', 'kept', 'worklist'].includes(w.decision),
      ]);
      expect([state, /analysis did not finish/.test(card.options)]).toEqual([
        state,
        w.noOptions && w.decision === 'failed',
      ]);
      if (/Nothing is released/.test(card.decide)) expect([state, w.released]).toEqual([state, false]);
      // The fifth and sixth: released and reserved only once a release is made.
      expect([state, /orders are (already )?released[;:]/.test(card.release)]).toEqual([state, w.released]);
      expect([state, /are reserved/.test(card.approve)]).toEqual([state, w.released]);
      expect([state, /the Released tab says where its packing task stands/.test(card.approve)]).toEqual([
        state,
        w.released,
      ]);
      // Approval asks the product for the packing task; the card never says it is made.
      expect([state, /created/.test(card.approve)]).toEqual([state, false]);
      expect([state, /offers a review/.test(card.release)]).toEqual([state, w.released && w.toRelease]);
      // The seventh: before any receipt, the shipment expected today and the press that leads to it; once one is
      // recorded and the orders line shows its counts, the release it made possible while orders are ready to
      // release, then the route's end once they are released, or the orders ready to pack where none was released.
      expect([state, /A shipment of candy canes is expected today/.test(card.receipt)]).toEqual([
        state,
        !w.received,
      ]);
      expect([state, COUNTS.test(card.receipt)]).toEqual([state, w.received && !w.noCounts]);
      expect([state, /ready to release\. Press Review today's release/.test(card.receipt)]).toEqual([
        state,
        w.received && !w.noCounts && w.toRelease,
      ]);
      expect([state, /every order ready today is released/.test(card.receipt)]).toEqual([
        state,
        w.received && !w.noCounts && !w.toRelease && w.released,
      ]);
      expect([state, /orders are ready to pack, and how many are short/.test(card.receipt)]).toEqual([
        state,
        w.received && !w.noCounts && !w.toRelease && !w.released,
      ]);
      // The fourth card's failed form says no option is here only when the view shows none, as the third card tests.
      if (w.decision === 'failed')
        expect([state, /no option is here/.test(card.decide)]).toEqual([state, w.noOptions]);
      expect([state, /^A receipt is recorded here/.test(card.receipt)]).toEqual([
        state,
        w.received && w.noCounts,
      ]);
      // The finish says the reader followed the route only once its last release is made.
      expect([state, /^You followed/.test(finish(w)!)]).toEqual([
        state,
        w.received && w.released && !w.toRelease,
      ]);
      // No card says the tour waits: none holds the reader back.
      for (const id of ids) expect(card[id]).not.toMatch(/wait/i);
    }
  });

  it("marks a card as the reader's turn only while its act is still to do, and names the control to press", () => {
    for (const w of EVERY_STATE) {
      const state = roleOf(w);
      ids.forEach((id, i) => {
        const s = stepForRole(
          steps().find((x) => x.id === id)!,
          state,
          '/',
        );
        expect([state, id, !!s.turn]).toEqual([state, id, asksFor(i + 1, w)]);
        // A control is named only on a card that asks for its press, or whose Next makes it.
        if (s.press && !s.nextPress) expect([state, id, !!s.turn]).toEqual([state, id, true]);
        // The fourth card names the Decide button while the decision is the reader's, so the page keeps it in view.
        if (id === 'decide') expect([state, s.press]).toEqual([state, s.turn ? [DECIDE] : undefined]);
        // Three cards stand above another section than their own: the sixth above the whole release box once the
        // release is made (its lines in view under the card); the seventh above the release box from the receipt
        // until the last release is made, then above the board's headline, which it marks, at the route's end.
        const near =
          id === 'approve' && w.released && !w.releasesHeld
            ? 'release'
            : id === 'receipt' && w.received && (w.noCounts || w.toRelease)
              ? 'release'
              : id === 'receipt' && w.received && w.released
                ? HEADLINE_TARGET
                : undefined;
        expect([state, id, s.near]).toEqual([state, id, near]);
        // On a release's Packing list the sixth card says so and stands above the way back, in every state.
        if (id === 'approve') {
          const there = stepForRole(steps()[5], state, PACKING_PAGE);
          expect([state, there.say, there.near, !!there.turn, there.press]).toEqual([
            state,
            PACKING_CARD,
            PACKING_BACK_TARGET,
            false,
            undefined,
          ]);
        }
        // Only the first card offers anything: the reset, on a workspace already worked in and not planning again.
        const worked =
          ['decided', 'saving', 'held', 'kept'].includes(w.decision) ||
          w.decidedBefore ||
          w.released ||
          w.received;
        expect([state, id, s.offer]).toEqual([
          state,
          id,
          id === 'board' && worked && !w.planning && !w.releasesHeld ? RESET_OFFER : undefined,
        ]);
      });
      // The fifth card's act is the press that opens the review: it holds until that press, not until other words.
      expect([state, stepForRole(steps()[4], state, '/').turn]).toEqual([
        state,
        asksFor(5, w) ? 'press' : undefined,
      ]);
      // On the shortage view the seventh card names the marked row until a receipt is recorded, then the way back.
      const there = onView(w);
      expect([state, there.say]).toEqual([
        state,
        w.received ? RECEIPT_RECORDED_CARD : w.planning ? HELD_CARD : RECEIPT_VIEW_CARD,
      ]);
      expect([state, there.turn, there.near]).toEqual([state, true, undefined]);
      expect([state, !!there.press]).toEqual([state, w.received || !w.planning]);
      expect(wordCount(there.say)).toBeLessThanOrEqual(WORD_BUDGET.say);
      expect(there.say.replace(MARK_NUMBERS, '')).not.toMatch(/\d/);
    }
  });

  it('keeps every card within its word budget and names no figure, in every state', () => {
    for (const w of EVERY_STATE)
      for (const [n, s] of steps().entries()) {
        const words = stepForRole(s, roleOf(w));
        expect(wordCount(words.say)).toBeLessThanOrEqual(WORD_BUDGET.say);
        expect(words.say.replace(MARK_NUMBERS, '')).not.toMatch(/\d/);
        // Each state's title is the list's, but for the seventh's while no release is made (its own test, above).
        expect(words.title).toBe(cardTitle(n, w));
        if (words.offer) {
          expect(wordCount(words.offer.say)).toBeLessThanOrEqual(WORD_BUDGET.offer);
          expect(words.offer.say).not.toMatch(/\d/);
        }
      }
    expect(EVERY_STATE.map(finishOf).every((f) => !/\d/.test(f))).toBe(true);
  });

  it('shows the words of the state on the first card when started', async () => {
    const user = userEvent.setup();
    renderUi(
      <Tour role={roleOf({ ...TOUR_TABLE[3].work })}>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>,
    );
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    const first = await card();
    expect(await within(first).findByRole('heading', { name: 'The board' })).toBeInTheDocument();
    expect(first).toHaveTextContent(
      "A decision is already made and today's orders are released here, so this tour shows what is on the page now.",
    );
    // No reset on this page to press: the card offers none.
    expect(within(first).queryByTestId('kit-tour-offer')).toBeNull();
  });

  it("offers the reset on the first card of a workspace already worked in, and the header's own reset does it", async () => {
    const user = userEvent.setup();
    const reset = vi.fn();
    const ui = (role: string) => (
      <Tour role={role}>
        <button data-testid="header-reset" onClick={reset} hidden>
          Reset this workspace
        </button>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>
    );
    const view = renderUi(ui(roleOf(TOUR_TABLE[1].work)));
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    const offer = await within(await card()).findByTestId('kit-tour-offer');
    expect(offer).toHaveTextContent(
      'To walk the seven steps as a first visit shows them, reset this workspace first.',
    );
    // The header's reset is folded away (a phone's More): the card's button presses it all the same.
    await user.click(within(offer).getByRole('button', { name: 'Reset this workspace' }));
    expect(reset).toHaveBeenCalledTimes(1);
    // Once reset, nothing is done here: the first card's own words, and no offer.
    view.rerender(ui(roleOf(TOUR_TABLE[0].work)));
    await waitFor(async () => expect(await card()).toHaveTextContent('Orders take stock in queue order'));
    expect(within(await card()).queryByTestId('kit-tour-offer')).toBeNull();
  });
});

/** The provider as the page mounts it: nothing opens by itself. */
function Tour({ children, role }: { children: ReactNode; role?: string }) {
  return (
    <TourProvider
      role={role}
      tour={TOUR}
      storageKey={tourKey('tour-test')}
      welcomeTitle="Tour"
      autoWelcome={false}
      location="/"
    >
      <header>
        <TourOffer />
      </header>
      {children}
    </TourProvider>
  );
}

const card = () => screen.findByRole('region', { name: 'Tour' });

describe("the header's tour button", () => {
  it('is marked on a first visit, starts nothing by itself, and starts the tour when pressed', async () => {
    const user = userEvent.setup();
    renderUi(
      <Tour>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>,
    );
    const button = screen.getByRole('button', { name: 'Take the tour' });
    expect(button).toHaveAttribute('data-marked', 'true');
    // Beside it, a visible "Hide" whose name says in full what it hides; the button itself carries no unexplained mark.
    expect(screen.getByRole('button', { name: 'Hide the tour hint' })).toHaveTextContent(/^Hide$/);
    expect(button.querySelector('.mantine-Button-section[data-position="right"]')).toBeNull();
    expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();

    await user.click(button);
    expect(await within(await card()).findByRole('heading', { name: 'The board' })).toBeInTheDocument();
    expect(within(await card()).getByText('The tour: step 1 of 7')).toBeInTheDocument();
    // Used: the mark has gone.
    expect(screen.getByRole('button', { name: 'Take the tour' })).not.toHaveAttribute('data-marked');
    expect(screen.queryByRole('button', { name: 'Hide the tour hint' })).toBeNull();
  });

  it('loses its mark for good when the suggestion is hidden', async () => {
    const user = userEvent.setup();
    const first = renderUi(<Tour>{null}</Tour>);
    await user.click(screen.getByRole('button', { name: 'Hide the tour hint' }));
    expect(screen.getByRole('button', { name: 'Take the tour' })).toHaveFocus();
    expect(screen.getByRole('button', { name: 'Take the tour' })).not.toHaveAttribute('data-marked');
    first.unmount();
    renderUi(<Tour>{null}</Tour>);
    expect(screen.getByRole('button', { name: 'Take the tour' })).not.toHaveAttribute('data-marked');
    expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull();
  });

  it('says in full what Hide does, on hover and focus, in a tooltip', async () => {
    const user = userEvent.setup();
    renderUi(<Tour>{null}</Tour>);
    const hide = screen.getByRole('button', { name: 'Hide the tour hint' });
    await user.hover(hide);
    expect(
      await screen.findByTestId('header-tour-dismiss-tooltip', {}, { timeout: 2_000 }),
    ).toHaveTextContent('Hide the tour hint');
  });

  it('keeps the widest it has been, so nothing beside it moves when its mark goes', async () => {
    const user = userEvent.setup();
    // jsdom lays nothing out: the button's place measures 190 px wide while Hide is drawn, 130 px after.
    vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (this: HTMLElement) {
      const marked = !!this.querySelector('[data-testid="header-tour-dismiss"]');
      const width = this.dataset.testid === 'header-tour-place' ? (marked ? 190 : 130) : 0;
      return { width, height: 36, top: 0, left: 0, right: width, bottom: 36, x: 0, y: 0, toJSON: () => ({}) };
    });
    renderUi(<Tour>{null}</Tour>);
    const place = screen.getByTestId('header-tour-place');
    expect(place.style.minWidth).toBe('190px');
    await user.click(screen.getByRole('button', { name: 'Hide the tour hint' }));
    expect(screen.queryByTestId('header-tour-dismiss')).toBeNull();
    expect(place.style.minWidth).toBe('190px');
  });

  it('takes a tour left part way up again at the step where it stopped', async () => {
    const user = userEvent.setup();
    renderUi(
      <Tour>
        <section data-kit-tour="board-queue" aria-label="Orders" />
        <section data-kit-tour="evidence" aria-label="Why not?" />
      </Tour>,
    );
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    await within(await card()).findByRole('heading', { name: 'The board' });
    await user.click(within(await card()).getByRole('button', { name: /Next/ }));
    await within(await card()).findByRole('heading', { name: "What Lakeview Supermarket's order needs" });
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull());
    // Left part way: the button names the step it takes the tour up again at.
    await user.click(screen.getByRole('button', { name: 'Resume at step 2' }));
    expect(
      await within(await card()).findByRole('heading', { name: "What Lakeview Supermarket's order needs" }),
    ).toBeInTheDocument();
  });

  it('offers the tour again once it was taken to its end, and starts it from its first card', async () => {
    const user = userEvent.setup();
    const ended = roleOf(EVERY_STATE.find(routeEnded)!);
    const going = roleOf(EVERY_STATE.find((w) => !routeEnded(w))!);
    const leftAt = (at: string | null, completed: string[]) =>
      localStorage.setItem(
        tourKey('tour-test'),
        JSON.stringify({ version: 1, route: TOUR_ROUTE, at, completed, dismissed: at === null }),
      );
    // Left at the last card while its act is still to do: the button takes it up again there.
    leftAt(RECEIPT_STEP, []);
    const first = renderUi(
      <Tour role={going}>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>,
    );
    expect(screen.getByRole('button', { name: 'Resume at step 7' })).toBeInTheDocument();
    first.unmount();
    // Left at the last card once the route's end is reached: no step is left, so it offers the tour again.
    const second = renderUi(
      <Tour role={ended}>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>,
    );
    expect(screen.queryByRole('button', { name: 'Resume at step 7' })).toBeNull();
    await user.click(screen.getByRole('button', { name: 'Take the tour again' }));
    expect(await within(await card()).findByRole('heading', { name: 'The board' })).toBeInTheDocument();
    second.unmount();
    // Finished: the same offer.
    leftAt(null, [TOUR_CHAPTER]);
    renderUi(
      <Tour role={going}>
        <section data-kit-tour="board-queue" aria-label="Orders" />
      </Tour>,
    );
    expect(screen.getByRole('button', { name: 'Take the tour again' })).toBeInTheDocument();
  });
});

/**
 * The Release region as the sixth step meets it: one element at a time carries the step's target, and when it moves
 * the region opens the same step again, so the card follows it.
 */
function Release({ stage }: { stage: 'waiting' | 'reviewing' | 'released' }) {
  const { store } = useTourContext();
  return (
    <section aria-label="Release">
      {stage === 'waiting' ? (
        <p role="status" data-kit-tour={APPROVE_TARGET}>
          Waiting for your release
        </p>
      ) : stage === 'reviewing' ? (
        <div data-kit-tour={APPROVE_TARGET}>
          <button>Release these 94 orders</button>
        </div>
      ) : (
        <a href="#/releases/rel-1-1/packing" data-kit-tour={APPROVE_TARGET}>
          Packing list
        </a>
      )}
      <button onClick={() => store.getState().resume()}>Moved</button>
    </section>
  );
}

/**
 * The board and a release's Packing list as the sixth step meets them once the release is made: the release box with
 * its Packing list on the board; the list's way back on its own page, drawn first while the list loads and again once
 * it has loaded.
 */
function ReleasedPages({ page, loaded }: { page: 'board' | 'packing'; loaded: boolean }) {
  return page === 'board' ? (
    <section data-kit-tour="release" aria-label="Release">
      <p>94 orders released, 116 baskets; 813 units reserved from 23 lots.</p>
      <a href="#/releases/rel-1-1/packing" data-kit-tour={APPROVE_TARGET}>
        Packing list
      </a>
    </section>
  ) : (
    <section key={loaded ? 'list' : 'loading'} aria-label={loaded ? 'Packing list' : 'Loading'}>
      <a href="#/" data-kit-tour={PACKING_BACK_TARGET}>
        Back to the board
      </a>
    </section>
  );
}

describe('the sixth step', () => {
  it('stands above the whole release once it is made, and stays with the person on its Packing list and back', async () => {
    const user = userEvent.setup();
    localStorage.setItem(
      tourKey('tour-test'),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: APPROVE_STEP, completed: [], dismissed: false }),
    );
    const role = roleOf(TOUR_TABLE[2].work);
    const visited: string[] = [];
    const ui = (location: string, page: 'board' | 'packing', loaded = true) => (
      <TourProvider
        role={role}
        tour={TOUR}
        storageKey={tourKey('tour-test')}
        welcomeTitle="Tour"
        autoWelcome={false}
        location={location}
        navigate={(to) => visited.push(to)}
      >
        <header>
          <TourOffer />
        </header>
        <ReleasedPages page={page} loaded={loaded} />
      </TourProvider>
    );
    const view = renderUi(ui('/', 'board'));
    await user.click(screen.getByRole('button', { name: 'Resume at step 6' }));
    const placed = async () => standsBy(await card());
    // On the board the card stands above the release box, whose own lines stay in view under it.
    await waitFor(async () => expect(await placed()).toHaveAttribute('data-kit-tour', 'release'));
    expect(await card()).toHaveTextContent(
      "The lots are reserved. Here is the release's Packing list to print; the Released tab says where its packing task stands.",
    );
    // The person opens the Packing list: the card goes with them, says where they are, and stands above the way back,
    // through the list drawn again once it has loaded.
    view.rerender(ui(PACKING_PAGE, 'packing', false));
    await waitFor(async () => expect(await placed()).toHaveTextContent('Back to the board'));
    view.rerender(ui(PACKING_PAGE, 'packing', true));
    await waitFor(async () =>
      expect((await placed())?.closest('section')).toHaveAttribute('aria-label', 'Packing list'),
    );
    expect(await card()).toHaveTextContent(PACKING_CARD);
    expect(
      within(await card()).getByRole('heading', { name: 'Release these 94 orders' }),
    ).toBeInTheDocument();
    expect(within(await card()).getByTestId('kit-tour-forward')).toHaveTextContent('Next');
    // The step opened on its own page, and the person went to the Packing list by hand: the tour moved nobody.
    expect(visited).toEqual([]);
    // Back on the board, the card is there again, above the release.
    view.rerender(ui('/', 'board'));
    await waitFor(async () => expect(await placed()).toHaveAttribute('data-kit-tour', 'release'));
    expect(await card()).toHaveTextContent(
      "The lots are reserved. Here is the release's Packing list to print",
    );
  });

  it('waits on the waiting line before a release, then follows the Release button and the new "Packing list"', async () => {
    const user = userEvent.setup();
    localStorage.setItem(
      tourKey('tour-test'),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: APPROVE_STEP, completed: [], dismissed: false }),
    );
    const view = renderUi(
      <Tour>
        <Release stage="waiting" />
      </Tour>,
    );
    // Left at the sixth step: the button takes it up there, and says so.
    await user.click(screen.getByRole('button', { name: 'Resume at step 6' }));
    const host = async () => {
      const c = await card();
      expect(within(c).getByRole('heading', { name: 'Release these 94 orders' })).toBeInTheDocument();
      expect(within(c).getByText('The tour: step 6 of 7')).toBeInTheDocument();
      return standsBy(c);
    };
    expect(await host()).toHaveTextContent('Waiting for your release');

    for (const [stage, text] of [
      ['reviewing', 'Release these 94 orders'],
      ['released', 'Packing list'],
    ] as const) {
      view.rerender(
        <Tour>
          <Release stage={stage} />
        </Tour>,
      );
      await act(async () => {
        screen.getByRole('button', { name: 'Moved' }).click();
      });
      await waitFor(async () => expect(await host()).toHaveTextContent(text));
    }
  });
});

/**
 * The seventh step's two pages as the page draws them: on the board the first shortage, or once a receipt is recorded
 * the orders' heading; on the shortage view its shipments. The page opens the step again when the carrier moves.
 */
function ReceiptPages({ page, received }: { page: 'board' | 'shortage'; received: boolean }) {
  const { store } = useTourContext();
  return (
    <>
      {page === 'board' ? (
        <>
          <section aria-label="Shortages">
            <div data-kit-tour={received ? undefined : RECEIPT_TARGET}>
              <a href="#/shortages/se-1-PART001-1">See the shortage</a>
            </div>
          </section>
          <section aria-label="Shortages and the headline">
            <div data-kit-tour={HEADLINE_TARGET}>{ROUTE_END_LINE}</div>
          </section>
          <section aria-label="Orders">
            <div data-kit-tour={received ? RECEIPT_TARGET : undefined}>All dates: 97 released.</div>
          </section>
        </>
      ) : (
        <div data-kit-tour={RECEIPT_TARGET}>
          <button>Record receipt</button>
        </div>
      )}
      <button onClick={() => store.getState().resume()}>Moved</button>
    </>
  );
}

describe('the seventh step', () => {
  it('stands at the shortage, stays with the person on the shortage view, and says so once the receipt is recorded', async () => {
    const user = userEvent.setup();
    localStorage.setItem(
      tourKey('tour-test'),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: RECEIPT_STEP, completed: [], dismissed: false }),
    );
    const visited: string[] = [];
    const ui = (location: string, page: 'board' | 'shortage', received: boolean, role?: string) => (
      <TourProvider
        role={role}
        tour={TOUR}
        storageKey={tourKey('tour-test')}
        welcomeTitle="Tour"
        autoWelcome={false}
        location={location}
        navigate={(to) => visited.push(to)}
      >
        <header>
          <TourOffer />
        </header>
        <ReceiptPages page={page} received={received} />
      </TourProvider>
    );
    const view = renderUi(ui('/', 'board', false));
    await user.click(screen.getByRole('button', { name: 'Resume at step 7' }));
    const host = async () => {
      const c = await card();
      expect(
        within(c).getByRole('heading', { name: 'Record the 117 packs and release the last\u00a03' }),
      ).toBeInTheDocument();
      expect(within(c).getByText('The tour: step 7 of 7')).toBeInTheDocument();
      return c;
    };
    await waitFor(async () => expect(standsBy(await host())).toHaveTextContent('See the shortage'));
    expect(await host()).toHaveTextContent(
      'A shipment of candy canes is expected today. To record that it came, press See the shortage.',
    );
    // The press it asks for carries the halo, and the forward button says what passing it does.
    await waitFor(() =>
      expect(screen.getByRole('link', { name: 'See the shortage' })).toHaveAttribute('data-kit-tour-try'),
    );
    expect(within(await host()).getByTestId('kit-tour-forward')).toHaveTextContent('End the tour here');
    expect(within(await host()).getByTestId('kit-tour-turn')).toHaveTextContent('Your turn');

    // The person opens the shortage view: the step is opened again there and is not taken back to the board.
    view.rerender(ui(SHORTAGE_PAGE, 'shortage', false));
    await act(async () => {
      screen.getByRole('button', { name: 'Moved' }).click();
    });
    await waitFor(async () => expect(standsBy(await host())).toHaveTextContent('Record receipt'));
    expect(await host()).toHaveTextContent(RECEIPT_VIEW_CARD);
    // The step opened on the board, where the reader already was, and the reader went to the view by hand: the tour
    // moved nobody.
    expect(visited).toEqual([]);

    // Recorded, and back on the board with every order released: the card says so, stands above the headline it
    // speaks of and marks it.
    view.rerender(ui('/', 'board', true, roleOf(TOUR_TABLE[9].work)));
    await act(async () => {
      screen.getByRole('button', { name: 'Moved' }).click();
    });
    const headline = screen.getByText(ROUTE_END_LINE);
    await waitFor(async () => expect(standsBy(await host())).toBe(headline));
    await waitFor(() => expect(headline).toHaveAttribute('data-kit-tour-active', 'true'));
    expect(await host()).toHaveTextContent(RECEIPT_END_CARD);
    expect(await host()).toHaveTextContent('every order ready today is released, as the marked line says');
    expect(within(await host()).queryByTestId('kit-tour-turn')).toBeNull();
    expect(document.querySelectorAll(`[data-kit-tour="${RECEIPT_TARGET}"]`)).toHaveLength(1);

    // The seventh is the last: the finish card says the route ended at the last release.
    await user.click(within(await host()).getByRole('button', { name: 'Finish' }));
    expect(
      await screen.findByText('You followed the route from the board to the last release.'),
    ).toBeInTheDocument();
  });
});

describe('the third card', () => {
  /** The shortage's answer as the instance gives it (the development data's, from the default reference). */
  async function shortageAnswer(): Promise<ShortageDetail> {
    const api = createMockApi();
    const get = async (path: string) =>
      (await api.handle(new Request(`http://localhost/contrast/api/v1${path}`))).json();
    const list = (await get('/shortages')) as { items: { episodeId: string }[] };
    return (await get(`/shortages/${encodeURIComponent(list.items[0].episodeId)}`)) as ShortageDetail;
  }

  /**
   * The same answer under the other reading of the 21st day: the late shipment's effect as that reading's packs answer
   * gives it at its full quantity, every other figure as it was.
   */
  function underTheOtherReading(detail: ShortageDetail): ShortageDetail {
    const step = countsAnswer.packs.steps.find(
      (s) => s.from <= countsAnswer.packs.fullQuantity && countsAnswer.packs.fullQuantity <= s.to,
    )!;
    const late = (ship: ShortageDetail['evidence']['inbound'][number]) => ({
      ...ship,
      whatItFrees: { ...ship.whatItFrees, ordersGained: step.ordersGained, ordersLost: step.ordersLost },
    });
    return {
      ...detail,
      evidence: {
        ...detail.evidence,
        inbound: detail.evidence.inbound.map((ship) => (ship.pastCommitted ? late(ship) : ship)),
      },
    };
  }

  it("says under its first line exactly the board's grey line for the answer, under either reading, and no other figure", async () => {
    const answer = await shortageAnswer();
    for (const detail of [answer, underTheOtherReading(answer)]) {
      const line = choiceLineOf(detail);
      expect(line).toBe(lineText(plainForms(detail).forms[0]));
      const late = detail.evidence.inbound.find((s) => s.pastCommitted)!.whatItFrees;
      expect(line).toContain(`free ${late.ordersGained}`);
      if (late.ordersLost) expect(line).toContain(`lose ${late.ordersLost} ready orders`);
    }
    // The two readings' lines differ only where their figures do.
    expect(choiceLineOf(answer)).not.toBe(choiceLineOf(underTheOtherReading(answer)));
  });

  it('says nothing more where the answer gives no delivery its effect', async () => {
    const answer = await shortageAnswer();
    const none = {
      ...answer,
      evidence: {
        ...answer.evidence,
        inbound: answer.evidence.inbound.map((s) => ({
          ...s,
          whatItFrees: { ...s.whatItFrees, computed: false },
        })),
      },
    };
    expect(choiceLineOf(none)).toBeNull();
    expect(choiceLineOf(undefined)).toBeNull();
  });
});
