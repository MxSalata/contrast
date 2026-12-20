// The tour of the page, as data: the judges' route from the board to the packing list and the receipt, in seven steps. Their titles are
// plain data in tour-titles.json, the one list the README's table and docs/JUDGES.md are held to; what each step says
// under its title is here. Each step names the section it shows by its data-kit-tour name.
import { createElement, Fragment } from 'react';
import { useLocation } from 'react-router';
import {
  defineTour,
  type RoleWords,
  type StepAsk,
  type StepHood,
  type StepNextPress,
  type TourStep,
} from '@/kit/tour';
import { API_PAGE } from '@/api/client';
import { useHeldShortage } from '@/api/hooks';
import type { Shortage, ShortageDetail } from '@/api/types';
import { lineText, plainForms } from '@/panels/board/firstLine';
import { usePacks } from '@/panels/shortage/packs';
import { usePacksShown } from '@/panels/shortage/packsShown';
import { PACKS_HEADING } from '@/panels/shortage/words';
import { TASKS_PATH } from '@/routes';
import titles from './tour-titles.json';

/** The route the header's tour button starts. */
export const TOUR_ROUTE = 'quick';

/** The tour's name for the shortage view; the page opens the first shortage of the list for it. */
export const SHORTAGE_PAGE = '/shortages';

/**
 * The header button's words while a tour left part way through waits: the step it takes up again at. Kept short: the
 * button is no wider than it is on a first visit with its mark, so the header keeps its lines.
 */
export const resumeLabel = (n: number) => `Resume at step ${n}`;

/** The header button's words once the tour has been taken to its end: no step is left to take up again. */
export const TOUR_AGAIN = 'Take the tour again';

/** The tour's one chapter. */
export const TOUR_CHAPTER = 'route';

/** The seven titles, checked when the page loads: a list of another length or shape stops the build's tests at once. */
export const TOUR_TITLES: readonly string[] = (() => {
  const list: unknown = titles;
  if (!Array.isArray(list) || list.length !== 7 || !list.every((t) => typeof t === 'string' && t.trim()))
    throw new Error('tour-titles.json must hold exactly seven titles');
  return list as string[];
})();

/**
 * A title as its card shows it: a short figure at its end ("the last 3") is kept on one line with the word before it,
 * so it never stands alone on a line of its own.
 */
export const shownTitle = (title: string) => title.replace(/ (\d{1,3})$/, '\u00a0$1');

/**
 * The seventh card's title while no release is made here (the reader skipped the release, or reset): the list's title
 * speaks of the last 3 orders, left once today's first release is made, which have not been reached in that state.
 */
export const RECEIPT_TITLE_UNRELEASED = "Record the 117 packs and release today's orders";

const path = (id: string) => `${TOUR_CHAPTER}/${id}`;
export const BOARD_STEP = path('board');
export const WHY_NOT_STEP = path('why-not');
export const OPTIONS_STEP = path('options');
export const DECIDE_STEP = path('decide');
export const RELEASE_STEP = path('release');
/** The sixth step: the Release button in the review, then the new release's "Packing list". */
export const APPROVE_STEP = path('approve');
/** The seventh step: the receipt of the shipment expected today, then the release of the orders it makes ready. */
export const RECEIPT_STEP = path('receipt');

/**
 * The section the sixth step shows. One element at a time carries it: the waiting line before any review, the review's
 * Release button while it is open, then the newest release's "Packing list" link. So the step always has its
 * target on the home page, waits for the release the person makes, and is never skipped.
 */
export const APPROVE_TARGET = 'release-next';

/**
 * The section the seventh step shows, also one element at a time: on the board, the first shortage with its "See the
 * shortage" link until a receipt is recorded, then the orders' heading with the line that counts today's orders
 * released; on the shortage view, its undelivered shipments with their "Record receipt" buttons, then the confirmation
 * of a receipt recorded there. The step stands on either page, and the page opens it again when the person moves
 * between them or the element changes, so the card follows.
 */
export const RECEIPT_TARGET = 'receipt-next';

/**
 * The marked row of the shortage view's undelivered shipments, the shipment expected today, while its section carries
 * the seventh step: the card stands beside that row, above or below it, so the row and its "Record receipt" stay in
 * view and clear of the card. Where it is not on the page (the board) the card stands beside the step's section.
 */
export const RECEIPT_ROW = 'receipt-row';

/** The tour's name for a release's Packing list page: the sixth step stays with the person who opens it there. */
export const PACKING_PAGE = '/packing';

/** The board's headline, which the seventh step's last card stands above and marks. */
export const HEADLINE_TARGET = 'headline';

/** The Packing list page's "Back to the board", which the sixth step's card stands above on that page. */
export const PACKING_BACK_TARGET = 'packing-back';

type Step = Omit<TourStep, 'title' | 'routes' | 'say' | 'forRole' | 'at' | keyof StepAsk>;

/** The API page, in a new tab: the board's and the order's answers, as the engine gives them. */
const API_LINK = { text: 'The API page', href: API_PAGE, newTab: true };
/** Contrast's page of the product's Workflow tasks, in a new tab. */
const WORKFLOW_LINK = { text: 'Workflow', href: `#${TASKS_PATH}`, newTab: true };

/**
 * Under the hood, a line for each step on what runs it, each read against the class it names: Contrast.Engine imports
 * the Python engine through Embedded Python and builds its input from the product's SC_Data.SalesOrder,
 * SC_Data.SalesOrderLine, SC_Data.ProductInventory and SC_Data.SupplyShipment tables; Contrast.Evidence builds every
 * read again from the current plan with the engine, and reads the order's SC_Data.SalesOrder row; Contrast.BP.ShortageAnalysis
 * is a BPL process that writes the issue's analysis, a scenario per option, and sends the decision as a Workflow task;
 * Contrast.Handoff.DecisionComplete sends the product's issue workflow call; Contrast.Release checks a release under the
 * workspace's lock (an IRIS lock on ^Contrast.Lock) with the engine's release check, whose input holds the lots of
 * SC_Data.ProductInventory, writes the release in one transaction, and checks a receipt against the shipment's lines in
 * SC_Data.SupplyShipmentLine before it plans again; Contrast.BP.PackingProcess sends the packing task as a Workflow task.
 */
export const HOOD: Record<string, StepHood> = {
  board: {
    say: "Contrast's engine plans the queue in Python inside InterSystems IRIS (Embedded Python, Contrast.Engine), from the product's SC_Data.SalesOrder and SC_Data.ProductInventory.",
    link: API_LINK,
  },
  'why-not': {
    say: "Built again on every open by Contrast.Evidence and the same engine, from the product's SC_Data.SalesOrder and SC_Data.SupplyShipment, never from a stored answer.",
    link: API_LINK,
  },
  options: {
    say: "Supply Chain Orchestrator runs Contrast's BPL process, Contrast.BP.ShortageAnalysis, on this issue: one scenario per option in its issue analysis.",
  },
  decide: {
    say: "The decision is a real InterSystems Workflow task, sent by Contrast.BP.ShortageAnalysis. Decide completes it through the product's issue workflow call.",
    link: WORKFLOW_LINK,
  },
  release: {
    say: "The preview runs the engine's release check under an InterSystems IRIS lock (Contrast.Release), on the product's SC_Data.ProductInventory lots. Nothing is reserved until you release.",
  },
  approve: {
    say: "One transaction writes the release and its reserved lots (Contrast.Release). Then Contrast's packing process sends the packing task to the product's Workflow.",
    link: WORKFLOW_LINK,
  },
  receipt: {
    say: "Contrast.Release checks the receipt against the product's SC_Data.SupplyShipmentLine, records it, and plans again with the same engine.",
  },
};

/**
 * What the third card adds under its first line: the board's grey line for the shortage the view shows, from the
 * function that draws it on the board, so the card and the board say the same. Null where the answer gives no such
 * line.
 */
export function choiceLineOf(detail: ShortageDetail | undefined): string | null {
  const form = detail ? plainForms(detail).forms[0] : undefined;
  return form ? lineText(form) : null;
}

/**
 * The third card's line on "How many packs are enough?", which stands below the first screen: its name, a button that
 * brings it into view, and its two quantities side by side, from the answer the control shows (the same read, so no
 * second request): the last with no ready order short and the first with one. Drawn only while the answer has both.
 */
export function packsLineOf(firstLoss: number | null | undefined): string | null {
  if (firstLoss === null || firstLoss === undefined || firstLoss - 1 < 1) return null;
  return `Up to ${firstLoss - 1} packs, no ready order becomes short; at ${firstLoss}, the first one does.`;
}

function PacksLine() {
  const shown = usePacksShown();
  const answer = usePacks(
    shown?.episodeId ?? '',
    shown?.planId ?? '',
    shown?.shipmentId ?? '',
    shown?.orderId ?? null,
    !!shown?.asked,
  ).data;
  const line = shown && answer ? packsLineOf(answer.packs.firstLoss) : null;
  if (!shown || !line) return null;
  return createElement(
    'p',
    { className: 'kit-tour-aside', 'data-testid': 'tour-packs-line' },
    createElement(
      'button',
      { type: 'button', className: 'kit-tour-link', onClick: () => shown.focus() },
      PACKS_HEADING,
    ),
    ` ${line}`,
  );
}

/** What the third card adds under its first line: the board's grey line, then the line on the packs. */
function ThirdCardAside() {
  return createElement(Fragment, null, createElement(ChoiceLine), createElement(PacksLine));
}

/** The third card's line, while the view shows the shortage and holds nothing back. */
function ChoiceLine() {
  const { pathname } = useLocation();
  const id = pathname.startsWith('/shortages/')
    ? decodeURIComponent(pathname.slice('/shortages/'.length))
    : null;
  const { shown, held } = useHeldShortage(id);
  const line = held ? null : choiceLineOf(shown);
  return line
    ? createElement('p', { className: 'kit-tour-aside', 'data-testid': 'tour-choice-line' }, line)
    : null;
}

/**
 * Where the shortage's decision stands, as the page shows it under the fourth card: `analysing` while the issue is raised
 * or analysed and no option is there yet; `changed` while the evidence changed since the options shown were made, and
 * "Refresh" stands in place of the Decide row; `failed` when the analysis did not finish and nothing was chosen;
 * `worklist` when the task was answered in the product's worklist; `awaiting` while the Decide row waits; `saving` from
 * the reader's choice until the product has taken it; `held` once Contrast holds the decision ("Decided" above) while
 * the product is still saving it; `kept` when a choice is kept that the product did not take; `decided` once it is
 * recorded; `closed` when nothing is left to decide.
 */
export type Decision =
  | 'analysing'
  | 'changed'
  | 'failed'
  | 'worklist'
  | 'awaiting'
  | 'saving'
  | 'held'
  | 'kept'
  | 'decided'
  | 'closed';

export const DECISIONS: readonly Decision[] = [
  'awaiting',
  'analysing',
  'changed',
  'failed',
  'worklist',
  'saving',
  'held',
  'kept',
  'decided',
  'closed',
];

/**
 * Where a shortage's decision stands, as the decision area under the fourth card shows it, tested in the area's own
 * order. `changed`: the area shows a proposal kept after the evidence moved, or the answer says the evidence changed.
 */
export function decisionOf(s: Shortage | undefined, changed = false): Decision {
  if (!s) return 'awaiting';
  const issue = s.decisionIssue;
  if (s.state === 'resolved' || issue?.state === 'cancelled') return 'closed';
  if (!issue) return 'analysing';
  if (changed || issue.state === 'superseded') return 'changed';
  switch (issue.state) {
    case 'failed':
      return issue.failureCause === 'worklist' ? 'worklist' : issue.chosen ? 'kept' : 'failed';
    case 'raising':
    case 'analysing':
      return 'analysing';
    // The decision area says the decision is being saved while the product's issue is still deciding; once Contrast
    // holds the action it led to, the line above already says "Decided": the card says both.
    case 'deciding':
      return s.state === 'action_outstanding' ? 'held' : 'saving';
    case 'decided':
      return 'decided';
    default:
      return 'awaiting';
  }
}

/**
 * Where the workspace stands while a card is read. Each card says only what is so in that state: it never says a thing
 * is done that still waits under it, and never asks for a thing already done. The page reads the state from what it
 * holds, the reader's own change included from the moment it is answered, so a decision, a release or a receipt made
 * while the tour runs changes the card's words as the page under it changes.
 */
export interface Work {
  /** Where the shortage's decision stands. */
  decision: Decision;
  /** A decision was made before the shortage changed (a receipt, say), and it asks for a new one since. */
  decidedBefore: boolean;
  /** A release is approved. */
  released: boolean;
  /** A receipt is recorded. */
  received: boolean;
  /** Orders due now are ready to release: the review offers them. */
  toRelease: boolean;
  /** The order the answer's window shows is not short. */
  orderReady: boolean;
  /**
   * The page is planning again after the reader's own receipt, release, cancel, reset or plan: the shortage, the board or
   * the order beside it is held back until read again, so a card that speaks of them says so instead.
   */
  planning: boolean;
  /**
   * The release box is held back after the reader's own change: it reads "Planning again." in place of today's
   * release, or its releases are not read again and the reader's own answer does not say what they are now.
   */
  releasesHeld: boolean;
  /**
   * The shortage the third and fourth cards stand over is held back after the reader's own change: the view says
   * "Planning again." in its place. Those cards follow it alone, not the board.
   */
  shortageHeld: boolean;
  /** The shortage view's proposal shows no option picked yet, as its pick line does ("Waiting", "Analysing"...). */
  noOptions: boolean;
  /**
   * The shortage view is open but draws no shortage: it is still reading it, or its read failed with nothing to show.
   * The third and fourth cards then speak of nothing it would show.
   */
  shortageUnread: boolean;
  /**
   * The board's orders line shows no counts: it reads "Planning again.", or it is not on the page (the reader is on
   * the shortage view).
   */
  noCounts: boolean;
}

export const NOTHING_DONE: Work = {
  decision: 'awaiting',
  decidedBefore: false,
  released: false,
  received: false,
  toRelease: true,
  orderReady: false,
  planning: false,
  releasesHeld: false,
  shortageHeld: false,
  noOptions: false,
  noCounts: false,
  shortageUnread: false,
};

const FLAGS = [
  'decidedBefore',
  'released',
  'received',
  'toRelease',
  'orderReady',
  'planning',
  'releasesHeld',
  'shortageHeld',
  'noOptions',
  'noCounts',
  'shortageUnread',
] as const;

/** The tour's name for a state, as the kit's "role": the decision's word, then one word for each part that holds. */
export function roleOf(work: Work): string {
  return [work.decision, ...FLAGS.filter((f) => work[f])].join(' ');
}

/** Every state the tour tells apart, the first being nothing done. */
export const EVERY_STATE: readonly Work[] = DECISIONS.flatMap((decision) =>
  Array.from(
    { length: 1 << FLAGS.length },
    (_, n) =>
      ({
        decision,
        ...Object.fromEntries(FLAGS.map((f, i) => [f, (n & (1 << i)) !== 0])),
      }) as unknown as Work,
  ),
);

/** A choice of the reader's stands on the shortage: recorded, being saved, or kept where the product did not take it. */
const choiceMade = (w: Work) =>
  w.decision === 'decided' || w.decision === 'saving' || w.decision === 'held' || w.decision === 'kept';

/** The fourth card's last sentence: the release is named only while none is made. */
const released = (w: Work, before: string) => (w.released ? before : `${before} Nothing is released.`);

/** What a card says while what it speaks of is held back after the reader's own change. */
export const HELD_CARD = 'Planning again. This card follows the page once the new plan is read.';

/**
 * The seventh card once a receipt is recorded while the board's orders line shows no counts: it reads "Planning
 * again.", or the reader is still on the shortage view, where the line is not on the page.
 */
export const RECEIPT_HELD_CARD =
  "A receipt is recorded here. Once the new plan is read, the board's orders line says how many of today's orders are released.";

/**
 * The seventh card on the board before any receipt: the shipment the dock was asked about is expected today, and the
 * press that leads to recording it. Like every card it names no figure: its title names the shipment's packs.
 */
export const RECEIPT_BOARD_CARD =
  'A shipment of candy canes is expected today. To record that it came, press See the shortage.';

/** The seventh card on the shortage view before any receipt: the one row, and what the page does before it records. */
export const RECEIPT_VIEW_CARD =
  'Press Record receipt on the marked row, the shipment expected today. The page shows what the receipt changes before you record it.';

/** The seventh card on the shortage view once a receipt is recorded: the way back, and where its effect shows. */
export const RECEIPT_RECORDED_CARD =
  'The receipt is recorded and counts as stock in this plan. Press Back to the board: its orders line and release box show what changed.';

/** The seventh card on the board once a receipt is recorded and orders due today are ready to release. */
export const RECEIPT_RELEASE_CARD =
  "A receipt is recorded, and orders due today are ready to release. Press Review today's release, then the Release button in the review.";

/**
 * The seventh card on the board once every order ready today is released after a receipt: the route's end. It stands
 * above the board's headline and marks it, so the line it speaks of is the one in view.
 */
export const RECEIPT_END_CARD =
  "A receipt is recorded and every order ready today is released, as the marked line says. That is the route's end.";

/** The sixth card on a release's Packing list page, where the person went from the card's own page. */
export const PACKING_CARD =
  "The release's Packing list, to print. To go on with the tour, press Next or the link Back to the board.";

/**
 * The first card's offer on a workspace already worked in (a decision, a release or a receipt made here): the header's
 * own reset, so the seven steps can be walked as a first visit shows them.
 */
export const RESET_OFFER = {
  say: 'To walk the seven steps as a first visit shows them, reset this workspace first.',
  text: 'Reset this workspace',
  press: '[data-testid="header-reset"]',
};

/**
 * The third and fourth cards while the shortage view draws no shortage: it is being read, or could not be (its error
 * form, with its own "Try again"). The words hold for both, and Next goes on: a read that failed never holds the tour.
 */
export const SHORTAGE_UNREAD_CARD =
  'The shortage is not on the page yet: this card says what it shows once the shortage is read.';

/** The words of each step for a state. */
const SAY: Record<string, (w: Work) => string> = {
  board: (w) => {
    if (w.planning || w.releasesHeld) return HELD_CARD;
    const made = choiceMade(w);
    if (!made && w.decidedBefore && w.received)
      return w.released
        ? "A receipt was recorded after a decision and today's orders are released here, so the shortage asks for a new decision."
        : 'A receipt was recorded after a decision here, so the shortage asks for a new decision. The tour shows the page as it is now.';
    const decided = made || w.decidedBefore;
    if (decided && w.released)
      return "A decision is already made and today's orders are released here, so this tour shows what is on the page now.";
    if (w.released)
      return "Today's orders are already released here, so this tour shows what is on the page now, from the board to the last release.";
    if (decided)
      return 'A decision is already made here, so this tour shows what is on the page now, from the board to the last release.';
    return 'Orders take stock in queue order, due today first. Start here marks the order we follow.';
  },
  'why-not': (w) =>
    w.planning
      ? HELD_CARD
      : w.orderReady
        ? 'This order is not short now: the panel shows what it needs and the lots it takes at its turn.'
        : 'Why this order cannot be packed today: (1) what it needs, (2) what is left at its turn, (3) the shipments on the way, expected, not stock.',
  options: (w) => {
    if (w.shortageUnread) return SHORTAGE_UNREAD_CARD;
    if (w.shortageHeld) return HELD_CARD;
    if (!w.noOptions)
      return "(1) What each delivery frees and leaves short, (2) the options the rules produce, kept in Supply Chain Orchestrator's issue analysis, (3) their pick.";
    if (w.decision === 'failed')
      return 'The analysis did not finish in Supply Chain Orchestrator, so no option or pick is shown here: "Try again" below asks once more.';
    if (w.decision === 'kept' || w.decision === 'worklist')
      return 'The shortage is here, but no option or pick is shown: "Try again" below asks Supply Chain Orchestrator once more.';
    return "The shortage is here; its options and the rules' pick appear once Supply Chain Orchestrator has analysed it.";
  },
  decide: (w) => {
    if (w.shortageUnread) return SHORTAGE_UNREAD_CARD;
    if (w.shortageHeld) return HELD_CARD;
    switch (w.decision) {
      case 'decided':
        return released(
          w,
          'Your decision is recorded. Contrast has not contacted the dock or the supplier: that call is still yours.',
        );
      case 'saving':
        return released(
          w,
          'Your decision is being saved in Supply Chain Orchestrator. Contrast has not contacted the dock or the supplier.',
        );
      case 'held':
        return released(
          w,
          'Your decision is recorded here, and Supply Chain Orchestrator is still saving it. Contrast has not contacted the dock or the supplier.',
        );
      case 'kept':
        return 'Your decision is kept in Contrast, but Supply Chain Orchestrator has not taken it: "Try again" under the options sends it once more.';
      case 'analysing':
        return 'Supply Chain Orchestrator is analysing the shortage. Its options appear here; then you choose one and press Decide.';
      case 'changed':
        return 'The evidence changed since these options were made: "Refresh" here reads the shortage again.';
      case 'failed':
        // The same test as the third card's: whether the view shows an option.
        return w.noOptions
          ? 'The analysis did not finish, so no option is here and nothing is decided: "Try again" under it asks Supply Chain Orchestrator once more.'
          : 'The analysis did not finish, so nothing is decided: "Try again" under the options asks Supply Chain Orchestrator once more.';
      case 'worklist':
        return 'The task was answered in Supply Chain Orchestrator\'s worklist, which Contrast does not take: "Try again" opens a new one, to decide here.';
      case 'closed':
        return 'Nothing is left to decide here: the shortage is closed.';
      case 'awaiting':
        if (w.decidedBefore)
          return 'Decide again here: the shortage changed since the decision shown above. Contrast does not contact the dock or the supplier: that call is yours.';
        return released(
          w,
          'Choose a card, then press Decide under the cards. Contrast does not contact the dock or the supplier: that call is yours.',
        );
    }
  },
  release: (w) => {
    if (w.planning || w.releasesHeld) return HELD_CARD;
    if (!w.released)
      return 'Before anything is reserved: the orders, baskets, units and lots, the short orders left out, and how long this preview holds.';
    return w.toRelease
      ? "Today's first orders are released; this box now offers a review of the orders ready since, before anything is reserved."
      : "Today's orders are already released: this box says when, and the Released tab lists what was reserved.";
  },
  // The release confirms the lots reserved and the release's packing list; its packing task is made by the product after
  // it, and the Released tab says where that stands (its banner is drawn on that tab alone). While the release box reads
  // "Planning again." the card is held with it.
  approve: (w) =>
    w.releasesHeld
      ? HELD_CARD
      : w.released
        ? "The lots are reserved. Here is the release's Packing list to print; the Released tab says where its packing task stands."
        : 'Releasing reserves the lots once and asks Supply Chain Orchestrator for a packing task; then its Packing list is here to print.',
  // The seventh card on the board. Until a receipt is recorded it names the shipment and the one press that leads to
  // it; once one is recorded it names the release it made possible, then the route's end. It names the orders line's
  // counts only while that line shows them. A receipt once recorded stays so; until one is, a page planning again
  // (from the press of "Record receipt") may be recording it.
  receipt: (w) =>
    w.received
      ? w.noCounts
        ? RECEIPT_HELD_CARD
        : w.toRelease
          ? RECEIPT_RELEASE_CARD
          : w.released
            ? RECEIPT_END_CARD
            : // With nothing released and nothing to release the line counts the orders ready to pack.
              "A receipt is already recorded here. The board's orders line says how many of today's orders are ready to pack, and how many are short."
      : w.planning
        ? HELD_CARD
        : RECEIPT_BOARD_CARD,
};

/** The seventh card on the shortage view, where its words differ from the board's. */
function receiptOnView(w: Work): string {
  if (!w.received) return w.planning ? HELD_CARD : RECEIPT_VIEW_CARD;
  return RECEIPT_RECORDED_CARD;
}

/** The orders ready today wait for a review: nothing holds the release box back. */
const reviewWaits = (w: Work) => w.toRelease && !w.planning && !w.releasesHeld;

/** The controls the cards ask for, as the page carries them. */
const REVIEW_BUTTON = '[data-kit-tour="release-today"] button';
const APPROVE_BUTTON = '[data-testid="release-approve"]';
const SEE_THE_SHORTAGE = `[data-kit-tour="${RECEIPT_TARGET}"] a[href*="/shortages/"]`;
const RECORD_ON_MARKED_ROW = 'tr[data-suggested] [data-testid^="record-receipt-"]';
const BACK_TO_THE_BOARD = ['[data-testid="receipt-back-to-board"]', '[data-testid="back-to-board"]'];
const DECIDE_BUTTON = '[data-testid="decide-button"]';
/** The receipt form's own Record receipt, which writes the receipt. */
const RECORD_RECEIPT = '[data-testid="receipt-record"]';
/** The Start here row's Why not?, and the window it opens. */
const START_WHY_NOT = '[data-kit-tour="why-not"]';
const ORDER_WINDOW = '[data-kit-tour="evidence"]';
/** The window's See the shortage, on the order's shortage. */
const SEE_SHORTAGE_IN_WINDOW = `${ORDER_WINDOW} [data-testid^="see-shortage-"]`;

/** The store's name of the order a control stands in, from the row's store cell, as the board shows it. */
const storeOf = (control: HTMLElement): string =>
  control.closest('tr')?.querySelector('.board-store-name')?.textContent?.trim() ?? '';

/** The presses Next makes for the reader: each only reads or moves. */
const PRESS_WHY_NOT: StepNextPress = {
  control: [START_WHY_NOT],
  name: 'Why not?',
  of: (control) => {
    const store = storeOf(control);
    return store ? ` on ${store}'s order` : ' on this order';
  },
  done: ORDER_WINDOW,
  doneNext: "The order's window is open: Next goes to it.",
};
const PRESS_SEE_SHORTAGE: StepNextPress = { control: [SEE_SHORTAGE_IN_WINDOW], name: 'See the shortage' };
const PRESS_REVIEW: StepNextPress = {
  control: [REVIEW_BUTTON],
  name: "Review today's release",
  opensDock: true,
};
/**
 * Going on from the sixth card with the review still open and nothing released: its forward button, Skip this step,
 * presses the review's own Discard this preview (it writes nothing), so the seventh card stands on the page and not
 * behind the dialog, and says "Skipped: the tour pressed Discard this preview." The reader's own press of it leaves the
 * tour on the sixth card.
 */
const PRESS_DISCARD: StepNextPress = {
  control: ['[data-testid="release-discard"]'],
  name: 'Discard this preview',
  forwardOnly: true,
};

/**
 * Each card's second line: what Next does, the press that is the reader's turn, or what Next waits for. Only a press the
 * tour or the reader really makes is named: Next presses the order's Why not?, the window's See the shortage and
 * Review today's release, showing each press first, and moves down to the choice; the reader presses the rest, and
 * every press that writes.
 */
export const NEXT = {
  board: 'Next presses Why not? on this order.',
  whyNot: 'Next presses See the shortage.',
  toShortage: 'Next goes to the shortage view.',
  options: 'Next moves down to the choice.',
  decide: 'Your turn: choose a card, then press Decide.',
  review: "Next presses Review today's release.",
  waitPlan: 'Next waits until the new plan is read.',
  waitAnalysis: 'Next waits until Supply Chain Orchestrator has analysed it.',
  waitOptions: 'Next waits until the options are here.',
  waitSaved: 'Next waits until the decision is saved.',
  // The review's own button by its name, as the sixth title gives it: "Release these 94 orders".
  approve: `Your turn: press ${TOUR_TITLES[5]} in Review today's release.`,
  seeShortage: 'Your turn: press See the shortage.',
  record: 'Your turn: press Record receipt on the marked row.',
  back: 'Your turn: press Back to the board.',
  releaseAfter: "Your turn: press Review today's release, then the Release button.",
} as const;

/** Every part of what a card asks, said or left out: a state's card replaces the first state's whole. */
const NO_ASK = {
  turn: undefined,
  press: undefined,
  near: undefined,
  offer: undefined,
  next: undefined,
  nextPress: undefined,
  wait: undefined,
};

/** A card: its words and what it asks, and where they differ on another page, the same there. */
type Card = StepAsk & { say: string; title?: string; at?: Record<string, StepAsk & { say: string }> };

/** A state's title for a step where it is not the list's: the seventh's while no release is made. */
const titleIn = (id: string, w: Work): string | undefined =>
  id === 'receipt' && !w.released ? RECEIPT_TITLE_UNRELEASED : undefined;

/** The title the card of a step (0 to 6) shows in a state. */
export function cardTitle(n: number, w: Work): string {
  return shownTitle(titleIn(STEPS[n].id, w) ?? TOUR_TITLES[n]);
}

/**
 * What each step asks of the reader in a state: whether the act is still theirs to do ("Your turn", and the forward
 * button says that it skips), the one control the act is a press of, and the section the card stands above when that
 * is not the step's own. The first three cards ask nothing: Next shows what they are about.
 */
const ASK: Record<string, (w: Work) => StepAsk> = {
  // On a workspace already worked in, and not planning again, the first card offers the reset.
  board: (w) =>
    !w.planning && !w.releasesHeld && (choiceMade(w) || w.decidedBefore || w.released || w.received)
      ? { offer: RESET_OFFER, next: NEXT.board, nextPress: PRESS_WHY_NOT }
      : { next: NEXT.board, nextPress: PRESS_WHY_NOT },
  // Next presses the window's See the shortage, which a short order's window shows; for an order not short, or one
  // held back while the plan is read again, it goes to the shortage view.
  'why-not': (w) =>
    w.planning || w.orderReady
      ? { next: NEXT.toShortage }
      : { next: NEXT.whyNot, nextPress: PRESS_SEE_SHORTAGE },
  // While the view plans again, or waits for its analysis, the card says so and Next waits. While it draws no shortage
  // (still read, or its read failed) the card says only that, and Next goes on.
  options: (w) =>
    w.shortageUnread
      ? {}
      : w.shortageHeld
        ? { wait: true, next: NEXT.waitPlan }
        : w.noOptions && w.decision === 'analysing'
          ? { wait: true, next: NEXT.waitAnalysis }
          : { next: NEXT.options },
  // The choice and the press of Decide are the reader's: until one is made and no other state stands in its way. The
  // Decide button is named, so the page keeps it in view, clear of the card, once a card is chosen.
  // Until the options are there, and while the reader's decision is being saved, Next waits.
  decide: (w) => {
    if (w.shortageUnread) return { turn: false };
    if (w.shortageHeld) return { turn: false, wait: true, next: NEXT.waitPlan };
    if (w.decision === 'analysing') return { turn: false, wait: true, next: NEXT.waitOptions };
    if (w.decision === 'saving') return { turn: false, wait: true, next: NEXT.waitSaved };
    return w.decision === 'awaiting'
      ? { turn: true, press: [DECIDE_BUTTON], next: NEXT.decide }
      : { turn: false };
  },
  // Next presses Review today's release (it reserves nothing); the reader's own press of it does the same.
  release: (w) =>
    reviewWaits(w) ? { press: [REVIEW_BUTTON], nextPress: PRESS_REVIEW, next: NEXT.review } : {},
  // Once released, the card stands above the whole release box, so the release's own lines stay in view under it
  // with the Packing list they lead to.
  approve: (w) =>
    w.releasesHeld
      ? {}
      : w.released
        ? { near: 'release' }
        : {
            turn: true,
            press: [APPROVE_BUTTON, REVIEW_BUTTON],
            next: NEXT.approve,
            nextPress: PRESS_DISCARD,
          },
  // On the board: the way to the shortage, then the release the receipt made possible, above the release box.
  receipt: (w) => {
    if (!w.received)
      return w.planning ? { turn: true } : { turn: true, press: [SEE_THE_SHORTAGE], next: NEXT.seeShortage };
    // While the board plans again after the receipt the card keeps its place above the release box, where the
    // release it leads to is made: it moves once, to the board's headline, when the route's end is reached.
    if (w.noCounts) return { turn: true, near: 'release' };
    if (w.toRelease)
      return { turn: true, press: [APPROVE_BUTTON, REVIEW_BUTTON], near: 'release', next: NEXT.releaseAfter };
    // The route's end: the card stands above the board's headline, which says what it speaks of, and marks it.
    return w.released ? { near: HEADLINE_TARGET } : {};
  },
};

/** What the seventh card asks on the shortage view. */
function receiptAskOnView(w: Work): StepAsk {
  if (!w.received)
    return w.planning ? { turn: true } : { turn: true, press: [RECORD_ON_MARKED_ROW], next: NEXT.record };
  return { turn: true, press: BACK_TO_THE_BOARD, next: NEXT.back };
}

/** Whether the route's end is reached: the last orders are released after the receipt. */
export function routeEnded(w: Work): boolean {
  return w.received && w.released && !w.toRelease && !w.planning && !w.releasesHeld;
}

/** The tour's names for the states in which the route's end is reached. */
const ENDED_ROLES = new Set(EVERY_STATE.filter(routeEnded).map(roleOf));

/** Whether the reader's state, by the tour's name for it, is one in which the route's end is reached. */
export const routeEndedFor = (role: string | undefined) => !!role && ENDED_ROLES.has(role);

/** What the finish card says: the route's end is reached once the last orders are released after the receipt. */
export function finishOf(w: Work): string {
  return routeEnded(w)
    ? 'You followed the route from the board to the last release.'
    : 'The tour showed the route from the board to the last release.';
}

/**
 * The sixth card on a release's Packing list page, in every state: it stands above the page's way back to the board.
 * It asks for no press: Next goes on with the tour from there as well.
 */
const PACKING_WORDS = { say: PACKING_CARD, ...NO_ASK, near: PACKING_BACK_TARGET };

/**
 * A state's card for a step: its words, what it asks, and where the step also stands, the same on that page: the
 * seventh step on the shortage view, the sixth on a release's Packing list.
 */
function cardOf(id: string, w: Work): Card {
  const card: Card = { say: SAY[id](w), ...NO_ASK, ...ASK[id](w), at: undefined };
  if (id === 'approve') return { ...card, at: { [PACKING_PAGE]: PACKING_WORDS } };
  if (id !== 'receipt') return card;
  const there = { say: receiptOnView(w), ...NO_ASK, ...receiptAskOnView(w) };
  return { ...card, at: { [SHORTAGE_PAGE]: there } };
}

const sameList = (a: readonly string[] | undefined, b: readonly string[] | undefined) =>
  a === b || (!!a && !!b && a.length === b.length && a.every((x, i) => x === b[i]));

/** Whether two cards say and ask the same, on their own page and on each page the step also stands on. */
function sameCard(a: Card, b: Card): boolean {
  const same = (x: StepAsk & { say: string }, y: StepAsk & { say: string }) =>
    x.say === y.say &&
    x.turn === y.turn &&
    x.near === y.near &&
    x.offer === y.offer &&
    x.next === y.next &&
    x.nextPress === y.nextPress &&
    x.wait === y.wait &&
    sameList(x.press, y.press);
  const pages = new Set([...Object.keys(a.at ?? {}), ...Object.keys(b.at ?? {})]);
  return (
    same(a, b) &&
    [...pages].every((p) => {
      const ax = a.at?.[p];
      const bx = b.at?.[p];
      return ax && bx ? same(ax, bx) : ax === bx;
    })
  );
}

/** A step with its card for nothing done, and for each other state where the card differs. */
function withWords(step: Step): Omit<TourStep, 'title' | 'routes'> {
  const first = cardOf(step.id, NOTHING_DONE);
  const forRole: Record<string, RoleWords> = {};
  // Equal cards share one object: most states read one of a handful of cards.
  const known: Card[] = [];
  for (const w of EVERY_STATE) {
    const card = cardOf(step.id, w);
    const title = titleIn(step.id, w);
    if (!title && sameCard(card, first)) continue;
    let shared = known.find((k) => k.title === title && sameCard(k, card));
    if (!shared) known.push((shared = title ? { ...card, title } : card));
    forRole[roleOf(w)] = shared;
  }
  return { ...step, ...first, forRole };
}

const STEPS: Step[] = [
  {
    id: 'board',
    // The queue itself: the bubble stands beside its Start here row, and the row stays in the same screen
    target: 'board-queue',
    page: '/',
    // The bubble stands beside the Start here row (queue order's first order not ready) and rings it.
    place: 'beside',
    point: { name: 'why-not', up: 'tr' },
    hood: HOOD.board,
  },
  {
    id: 'why-not',
    // The panel the press opens, outside the table: a card inside a row would be cut off by the table's scroll box
    target: 'evidence',
    page: '/',
    // The order's own "Why not?" on the board: pressed for the reader when the window is not open, as on Back from
    // the shortage view, where the board shows no window by itself.
    open: 'why-not',
    place: 'beside',
    marks: ['why-not-needs', 'why-not-left', 'why-not-shipments'],
    hood: HOOD['why-not'],
  },
  {
    id: 'options',
    // The whole shortage view, from its heading: the card stands above it, so the shortage's name and its picture are
    // in view under the card, and the next step moves down to the options and the Decide button.
    target: 'shortage',
    page: SHORTAGE_PAGE,
    // In the flow above the view, so the shortage's name and its picture show under it.
    marks: ['shortage-figures', 'shortage-options', 'shortage-pick'],
    hood: HOOD.options,
    aside: ThirdCardAside,
  },
  {
    id: 'decide',
    // The decision area: the Decide group while a decision is awaited, the decided line after it.
    target: 'shortage-decide',
    page: SHORTAGE_PAGE,
    // In the flow above the options, as the third card is: beside them no side has room, and a bubble over the view
    // would cover a card the reader is to choose.
    hood: HOOD.decide,
  },
  {
    id: 'release',
    target: 'release',
    page: '/',
    place: 'beside',
    hood: HOOD.release,
  },
  {
    id: 'approve',
    target: APPROVE_TARGET,
    page: '/',
    // The person may open the release's Packing list the card speaks of: the step stays with them there and back.
    alsoOn: [PACKING_PAGE],
    place: 'beside',
    hood: HOOD.approve,
  },
  {
    id: 'receipt',
    target: RECEIPT_TARGET,
    page: '/',
    // The person goes to the shortage view to record: the step stays with them there.
    alsoOn: [SHORTAGE_PAGE],
    place: 'beside',
    point: { name: RECEIPT_ROW },
    hood: HOOD.receipt,
  },
];

export const TOUR = defineTour({
  // The presses that write are the reader's alone: the tour never makes them.
  writes: [DECIDE_BUTTON, APPROVE_BUTTON, RECORD_RECEIPT],
  routes: [
    {
      id: TOUR_ROUTE,
      label: 'The tour',
      // Each card says only which step it is: the tour promises no time.
      stepLine: 'The tour: step {n} of {m}',
      estimate: false,
      finish: finishOf(NOTHING_DONE),
      finishForRole: Object.fromEntries(EVERY_STATE.map((w) => [roleOf(w), finishOf(w)])),
    },
  ],
  chapters: [
    {
      id: TOUR_CHAPTER,
      title: 'From the board to the last release',
      steps: STEPS.map((step, i) => ({
        ...withWords(step),
        title: shownTitle(TOUR_TITLES[i]),
        routes: [TOUR_ROUTE],
      })),
    },
  ],
});
