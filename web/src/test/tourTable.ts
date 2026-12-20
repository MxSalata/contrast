// The tour's words as a table: every card, and the finish, in every state a workspace can be in when the tour is opened
// or walked. The tests hold the tour to it card by card, and walk the page through each state against it.
import type { MockOptions } from '@/devmock/api';
import type { Work } from '@/tour';

const W = {
  boardFirst: 'Orders take stock in queue order, due today first. Start here marks the order we follow.',
  boardDecided:
    'A decision is already made here, so this tour shows what is on the page now, from the board to the last release.',
  boardReceivedAfter:
    'A receipt was recorded after a decision here, so the shortage asks for a new decision. The tour shows the page as it is now.',
  boardReceivedAfterReleased:
    "A receipt was recorded after a decision and today's orders are released here, so the shortage asks for a new decision.",
  boardReleased:
    "Today's orders are already released here, so this tour shows what is on the page now, from the board to the last release.",
  boardBoth:
    "A decision is already made and today's orders are released here, so this tour shows what is on the page now.",
  whyNot:
    'Why this order cannot be packed today: (1) what it needs, (2) what is left at its turn, (3) the shipments on the way, expected, not stock.',
  notShort: 'This order is not short now: the panel shows what it needs and the lots it takes at its turn.',
  options:
    "(1) What each delivery frees and leaves short, (2) the options the rules produce, kept in Supply Chain Orchestrator's issue analysis, (3) their pick.",
  optionsToCome:
    "The shortage is here; its options and the rules' pick appear once Supply Chain Orchestrator has analysed it.",
  optionsNotShown:
    'The shortage is here, but no option or pick is shown: "Try again" below asks Supply Chain Orchestrator once more.',
  optionsFailed:
    'The analysis did not finish in Supply Chain Orchestrator, so no option or pick is shown here: "Try again" below asks once more.',
  decide:
    'Choose a card, then press Decide under the cards. Contrast does not contact the dock or the supplier: that call is yours. Nothing is released.',
  decideReleased:
    'Choose a card, then press Decide under the cards. Contrast does not contact the dock or the supplier: that call is yours.',
  decideAgain:
    'Decide again here: the shortage changed since the decision shown above. Contrast does not contact the dock or the supplier: that call is yours.',
  decided:
    'Your decision is recorded. Contrast has not contacted the dock or the supplier: that call is still yours. Nothing is released.',
  decidedReleased:
    'Your decision is recorded. Contrast has not contacted the dock or the supplier: that call is still yours.',
  analysing:
    'Supply Chain Orchestrator is analysing the shortage. Its options appear here; then you choose one and press Decide.',
  changed: 'The evidence changed since these options were made: "Refresh" here reads the shortage again.',
  analysisFailed:
    'The analysis did not finish, so no option is here and nothing is decided: "Try again" under it asks Supply Chain Orchestrator once more.',
  kept: 'Your decision is kept in Contrast, but Supply Chain Orchestrator has not taken it: "Try again" under the options sends it once more.',
  worklist:
    'The task was answered in Supply Chain Orchestrator\'s worklist, which Contrast does not take: "Try again" opens a new one, to decide here.',
  saving:
    'Your decision is being saved in Supply Chain Orchestrator. Contrast has not contacted the dock or the supplier. Nothing is released.',
  review:
    'Before anything is reserved: the orders, baskets, units and lots, the short orders left out, and how long this preview holds.',
  reviewMore:
    "Today's first orders are released; this box now offers a review of the orders ready since, before anything is reserved.",
  reviewDone:
    "Today's orders are already released: this box says when, and the Released tab lists what was reserved.",
  approve:
    'Releasing reserves the lots once and asks Supply Chain Orchestrator for a packing task; then its Packing list is here to print.',
  approved:
    "The lots are reserved. Here is the release's Packing list to print; the Released tab says where its packing task stands.",
  receipt: 'A shipment of candy canes is expected today. To record that it came, press See the shortage.',
  receiptOnView:
    'Press Record receipt on the marked row, the shipment expected today. The page shows what the receipt changes before you record it.',
  receiptRelease:
    "A receipt is recorded, and orders due today are ready to release. Press Review today's release, then the Release button in the review.",
  receiptEnd:
    "A receipt is recorded and every order ready today is released, as the marked line says. That is the route's end.",
  receivedOnView:
    'The receipt is recorded and counts as stock in this plan. Press Back to the board: its orders line and release box show what changed.',
  receivedHeld:
    "A receipt is recorded here. Once the new plan is read, the board's orders line says how many of today's orders are released.",
  held: 'Planning again. This card follows the page once the new plan is read.',
  showed: 'The tour showed the route from the board to the last release.',
  followed: 'You followed the route from the board to the last release.',
};

const work = (w: Partial<Work>): Work => ({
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
  ...w,
});

/**
 * A state the page holds only for a moment: from the reader's own action until the reads it may change answer again.
 * The test brings the page to rest with the tour on `card` (numbered from 1), presses the action with those reads held,
 * and reads that card while they are held.
 */
export interface TourHold {
  /**
   * The reader's own action, as the route takes it with that card up. `receipt-on-view`: the receipt recorded from the
   * shortage view, which then comes to rest while the reader stays there, the board not read again.
   */
  action: 'receipt' | 'receipt-then-board' | 'receipt-on-view' | 'last-release' | 'reset';
  card: number;
}

export interface TourCell {
  /** The state's name, as the table in the hand-over names it. */
  name: string;
  work: Work;
  /** How the development data starts for this state, where its decision is not the default one. */
  mock?: MockOptions;
  /** For a state between: the action that brings it, and the card read while it holds. */
  hold?: TourHold;
  /** With a release approved and at rest: the board's tab the page shows when the tour is opened, as it opens. */
  tab?: 'Due now' | 'Released';
  /** The words of cards 1 to 7, then the finish. */
  words: [string, string, string, string, string, string, string, string];
  /** The seventh card's words on the shortage view, where the page is read while the reader stands there. */
  onView?: string;
}

export const TOUR_TABLE: TourCell[] = [
  {
    name: 'nothing decided',
    work: work({}),
    words: [W.boardFirst, W.whyNot, W.options, W.decide, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: 'decided, nothing released',
    work: work({ decision: 'decided' }),
    words: [W.boardDecided, W.whyNot, W.options, W.decided, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: 'released, nothing decided, its packing task being created',
    tab: 'Due now',
    work: work({ released: true, toRelease: false }),
    words: [
      W.boardReleased,
      W.whyNot,
      W.options,
      W.decideReleased,
      W.reviewDone,
      W.approved,
      W.receipt,
      W.showed,
    ],
  },
  {
    name: 'decided and released',
    tab: 'Due now',
    work: work({ decision: 'decided', released: true, toRelease: false }),
    words: [
      W.boardBoth,
      W.whyNot,
      W.options,
      W.decidedReleased,
      W.reviewDone,
      W.approved,
      W.receipt,
      W.showed,
    ],
  },
  {
    name: 'a receipt recorded, nothing decided or released',
    work: work({ received: true, orderReady: true }),
    words: [W.boardFirst, W.notShort, W.options, W.decide, W.review, W.approve, W.receiptRelease, W.showed],
  },
  {
    name: 'a receipt recorded after a decision, nothing released',
    work: work({ decidedBefore: true, received: true, orderReady: true }),
    words: [
      W.boardReceivedAfter,
      W.notShort,
      W.options,
      W.decideAgain,
      W.review,
      W.approve,
      W.receiptRelease,
      W.showed,
    ],
  },
  {
    name: 'released, then a receipt recorded, nothing decided',
    tab: 'Due now',
    work: work({ released: true, received: true, orderReady: true }),
    words: [
      W.boardReleased,
      W.notShort,
      W.options,
      W.decideReleased,
      W.reviewMore,
      W.approved,
      W.receiptRelease,
      W.showed,
    ],
  },
  {
    name: 'decided and released, then a receipt recorded',
    tab: 'Due now',
    work: work({ decidedBefore: true, released: true, received: true, orderReady: true }),
    words: [
      W.boardReceivedAfterReleased,
      W.notShort,
      W.options,
      W.decideAgain,
      W.reviewMore,
      W.approved,
      W.receiptRelease,
      W.showed,
    ],
  },
  {
    name: 'the last three released, nothing decided',
    tab: 'Due now',
    work: work({ released: true, received: true, toRelease: false, orderReady: true }),
    words: [
      W.boardReleased,
      W.notShort,
      W.options,
      W.decideReleased,
      W.reviewDone,
      W.approved,
      W.receiptEnd,
      W.followed,
    ],
  },
  {
    name: 'the last three released, after a decision',
    tab: 'Due now',
    work: work({ decidedBefore: true, released: true, received: true, toRelease: false, orderReady: true }),
    words: [
      W.boardReceivedAfterReleased,
      W.notShort,
      W.options,
      W.decideAgain,
      W.reviewDone,
      W.approved,
      W.receiptEnd,
      W.followed,
    ],
  },
  {
    name: 'the issue raised or analysed, no option yet',
    work: work({ decision: 'analysing', noOptions: true }),
    mock: { startState: 'raising', analysisMs: 600_000 },
    words: [W.boardFirst, W.whyNot, W.optionsToCome, W.analysing, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: 'the analysis failed, nothing chosen, no option shown',
    work: work({ decision: 'failed', noOptions: true }),
    mock: { startState: 'failed' },
    words: [
      W.boardFirst,
      W.whyNot,
      W.optionsFailed,
      W.analysisFailed,
      W.review,
      W.approve,
      W.receipt,
      W.showed,
    ],
  },
  {
    name: 'a decision kept that the product did not take',
    work: work({ decision: 'kept' }),
    mock: { startState: 'failed', failedWithChoice: true },
    words: [W.boardDecided, W.whyNot, W.options, W.kept, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: "the task answered in the product's worklist",
    work: work({ decision: 'worklist', noOptions: true }),
    mock: { startState: 'failed', failureCause: 'worklist' },
    words: [W.boardFirst, W.whyNot, W.optionsNotShown, W.worklist, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: 'the evidence changed under an awaited shortage',
    work: work({ decision: 'changed' }),
    mock: { evidenceChanged: () => true },
    words: [W.boardFirst, W.whyNot, W.options, W.changed, W.review, W.approve, W.receipt, W.showed],
  },
  {
    name: 'released, its packing task not sent',
    tab: 'Due now',
    work: work({ released: true, toRelease: false }),
    mock: { startReleased: true, handoffMs: 50, packingFailures: 1 },
    words: [
      W.boardReleased,
      W.whyNot,
      W.options,
      W.decideReleased,
      W.reviewDone,
      W.approved,
      W.receipt,
      W.showed,
    ],
  },
  {
    name: 'a receipt being recorded with the third card up',
    work: work({ released: true, toRelease: false, planning: true, shortageHeld: true, noCounts: true }),
    mock: { startReleased: true },
    hold: { action: 'receipt', card: 3 },
    words: [W.held, W.held, W.held, W.held, W.held, W.approved, W.held, W.showed],
  },
  {
    name: 'a receipt recorded, the board not read again yet',
    work: work({ released: true, received: true, planning: true, releasesHeld: true, noCounts: true }),
    mock: { startReleased: true },
    hold: { action: 'receipt-then-board', card: 7 },
    words: [W.held, W.held, W.options, W.decideReleased, W.held, W.held, W.receivedHeld, W.showed],
  },
  {
    name: 'a receipt recorded, the reader still on the shortage view at rest',
    work: work({ released: true, received: true, planning: true, noCounts: true }),
    mock: { startReleased: true },
    hold: { action: 'receipt-on-view', card: 7 },
    words: [W.held, W.held, W.options, W.decideReleased, W.held, W.approved, W.receivedHeld, W.showed],
    onView: W.receivedOnView,
  },
  {
    name: 'the last release in flight after a receipt',
    work: work({
      released: true,
      received: true,
      orderReady: true,
      planning: true,
      releasesHeld: true,
      shortageHeld: true,
      noCounts: true,
    }),
    mock: { startReleased: true },
    hold: { action: 'last-release', card: 7 },
    words: [W.held, W.held, W.held, W.held, W.held, W.held, W.receivedHeld, W.showed],
  },
  {
    name: 'a reset in flight after a receipt',
    work: work({
      released: true,
      received: true,
      orderReady: true,
      planning: true,
      releasesHeld: true,
      shortageHeld: true,
      noCounts: true,
    }),
    mock: { startReleased: true },
    hold: { action: 'reset', card: 7 },
    words: [W.held, W.held, W.held, W.held, W.held, W.held, W.receivedHeld, W.showed],
  },
];

/** The fourth card while the reader's own decision is being saved, before the product has taken it. */
export const SAVING_WORDS = W.saving;
/** The fourth card once it is recorded, nothing released. */
export const DECIDED_WORDS = W.decided;
/** The words of a card while what it speaks of is held back. */
export const HELD_WORDS = W.held;
/** The seventh card after a receipt while the board's orders line shows no counts. */
export const RECEIPT_HELD_WORDS = W.receivedHeld;
/** The sixth card once a release is approved and the release box draws its Packing list. */
export const APPROVED_WORDS = W.approved;
/** The seventh card on the board before any receipt. */
export const RECEIPT_BOARD_WORDS = W.receipt;
/** The seventh card on the shortage view before any receipt. */
export const RECEIPT_VIEW_WORDS = W.receiptOnView;
/** The seventh card on the shortage view once a receipt is recorded. */
export const RECEIPT_ON_VIEW_WORDS = W.receivedOnView;
/** The seventh card on the board once a receipt is recorded and orders due today are ready to release. */
export const RECEIPT_RELEASE_WORDS = W.receiptRelease;
/** The seventh card on the board once every order ready today is released after a receipt. */
export const RECEIPT_END_WORDS = W.receiptEnd;

/**
 * The words by which the seventh card speaks of what the board's orders line and release box show after a receipt:
 * orders ready to release, every ready order released, or the orders ready to pack.
 */
export const COUNTS =
  /orders due today are ready to release|every order ready today is released|orders are ready to pack, and how many are short/;

/**
 * Whether the card numbered `n` (from 1) asks the reader for an act that is still to do in a state, read on the board:
 * the card is then marked "Your turn" and its forward button says that it skips. The fifth card's act is the press
 * that opens the review, so it holds only until that press.
 */
export function asksFor(n: number, w: Work): boolean {
  if (n === 4) return w.decision === 'awaiting' && !w.shortageUnread && !w.shortageHeld;
  // The fifth card's press, Review today's release, is made by Next (or by the reader): never the reader's turn.
  if (n === 5) return false;
  if (n === 6) return !w.released && !w.releasesHeld;
  if (n === 7) return !w.received || w.noCounts || w.toRelease;
  return false;
}

/**
 * What a tour card stands by: a card in the page's flow, the section just after its place; a bubble (drawn in its own
 * container, first in the body), the element it stands beside and rings. Null for a card in neither (a panel's dock).
 */
export function standsBy(card: Element): Element | null {
  const host = card.closest('.kit-tour-host');
  if (host) return host.nextElementSibling;
  if (card.closest('[data-kit-tour-bubble]')) return document.querySelector('[data-kit-tour-beside="true"]');
  return null;
}
