// The shortage view's own words: the decision issue as the product holds it, how a proposal was made, the lead-in to
// its reasons, the tags that name the evidence each reason rests on, and effects left out by the limit. The six reasons
// the API names keep the words the page already has.
import { inboundStatusInSentence } from './inbound';
import { count, quantityWithUnit, sentenceDate, shortPartName, unitsName } from '@/api/format';
import {
  lostByPartOf,
  type InboundView,
  type ShortageDetail,
  type LostPart,
  type DecisionIssue,
} from '@/api/types';
import * as W from '@/api/words';
import type { ProposalNow, ProposalReason } from './proposal';

type DecisionIssueState = DecisionIssue['state'];

/** The reason a model whose price is not listed gives: Contrast stays in Rules mode and no request was made. */
export const MODEL_NOT_PRICED = "the model's price is not listed, so it was not asked";

/** Every reason a proposal can come from the rules for, in the page's words. */
export const reasonWords = (reason: ProposalReason): string =>
  reason === 'model_not_priced' ? MODEL_NOT_PRICED : W.REASON_WORDS[reason];

export const RANKED_BY_RULES = 'Ranked by rules';

/**
 * "Ranked by rules", with the reason after it when a key is set but the model's ranking was not used; with no key
 * the plain words stand, since the rules ranking is the page's normal way.
 */
export const rankedByRules = (reason: ProposalReason | null): string =>
  reason === null || reason === 'no_key' ? RANKED_BY_RULES : `${RANKED_BY_RULES}: ${reasonWords(reason)}`;

/** "Ranked by <model>, within the rules", by the model the answer names (else its provider). */
export const rankedByModel = (
  provider: string | null | undefined,
  model: string | null | undefined,
): string => `Ranked by ${model || provider || 'a language model'}, within the rules`;

/** How this proposal was ranked, from what is recorded with it: the chip beside the proposal. */
export function proposalSourceLine(p: ProposalNow): string {
  if (p.source === 'rules') return rankedByRules(p.fallbackReason);
  return rankedByModel(p.provider, p.model);
}

/**
 * One sentence on what may rank the options, for the chip's title and "How this was calculated": a language model
 * may re-rank what the rules allow when a provider, a priced model and its key are set, and whether they are set here.
 */
export function rankingNote(source: 'rules' | 'model', reason: ProposalReason | null): string {
  const may =
    'A language model may re-rank the options the rules allow when a provider, a priced model and its key are set';
  if (source === 'model') return `${may}; they are set here.`;
  if (reason === 'no_key') return `${may}; they are not all set here.`;
  return reason
    ? `${may}; here the rules ranked them (${reasonWords(reason)}).`
    : `${may}; here the rules ranked them.`;
}

/** The note for a proposal, from what is recorded with it. */
export const proposalRankingNote = (p: ProposalNow): string =>
  rankingNote(p.source === 'rules' ? 'rules' : 'model', p.source === 'rules' ? p.fallbackReason : null);

/** The sentence under the shortage's heading that says how the analysis ran; empty while there is no proposal. */
export function analysisRanLine(p: ProposalNow | null): string {
  if (!p) return '';
  if (p.source === 'rules') return 'Analysis ran in Rules mode.';
  const named = `${p.provider ?? ''} ${p.model ?? ''}`.replace(/\s+/g, ' ').trim();
  return named ? `Analysis ran with the model ${named}.` : 'Analysis ran with the model.';
}

export const REASONS_LEAD = 'Reasons, each with the evidence it rests on:';
export const REASONS_LIST = 'Reasons';

// The shortage's decision issue in Supply Chain Orchestrator: its state, who raised it, and where the decision waits.

const ISSUE_CHIP: Record<Exclude<DecisionIssueState, 'raising'>, string> = {
  analysing: 'Analysing',
  awaiting_decision: 'Open',
  deciding: 'Saving the decision',
  decided: 'Decided',
  superseded: 'Replaced · the evidence changed',
  cancelled: 'Closed · no longer needed',
  failed: 'Analysis did not finish',
};

/** The decision issue's state as the product holds it, on the step of the product's three that it stands at. */
export function productIssueChip(
  state: DecisionIssueState,
  route: 'kpi' | 'api',
  uid: string | null,
): string {
  if (state === 'raising')
    return route === 'kpi' && !uid ? 'Waiting for the Business KPI' : 'Creating the issue';
  return ISSUE_CHIP[state];
}

/**
 * The product's three steps for a decision issue, on one line under the shortage's heading: short names, so the line
 * reads at a glance. The issue's id, the process's name and the sign-in note are in the product's record.
 */
export const IN_PRODUCT = 'In Supply Chain Orchestrator';
export const STEP_RAISED = 'Issue raised';
export const STEP_ANALYSED = 'Analysed';
export const stepTask = (taskId: string | null) => (taskId ? `Decision task ${taskId}` : 'Decision task');
/** In the product's record: how the issue was raised, by its Business KPI or through its issue API. */
export const STEP_RAISED_BY_KPI = 'Issue raised by its Business KPI';
export const STEP_CREATED_BY_API = 'Issue created through its issue API';
/** In the product's record: the analysis step, by the process's own name where the answer gives it. */
export const stepAnalysed = (processName: string | null) =>
  processName ? `Analysed by ${processName}` : 'Analysed by its analysis process';
/** The heading of the product's places in its record: each step's own record, where the product holds one. */
export const WHERE_IN_PRODUCT = 'Where the product holds it';
/** Beside the decision task, which opens it in Contrast's workflow view: the same task in the product's own list. */
export const STEP_ADMIN_LIST = "Administrator's list";
/** The issue's id on its first step, shortened as in a sentence, with when it was raised once the answer says. */
export const raisedEvidence = (shortId: string, time: string | null) =>
  time ? `${shortId} · raised ${time}` : shortId;
/** The analysis's step once it is done: when it finished, where the answer says. */
export const analysedAt = (time: string) => `Analysed ${time}`;
/** The heading of the three steps where the demo's profile simulates a visitor's issue. */
export const IN_PRODUCT_SIMULATED = 'In Supply Chain Orchestrator (simulated on this demo)';
export const STEP_DONE = 'Done';
export const STEP_WAITING = 'Waiting';
export const STEP_NOT_REACHED = 'Not reached';
/** What happened at each of the three steps of an issue that failed, in plain words. */
export const FAILED_STEP_WORDS = {
  raise: 'Issue not raised',
  analyse: 'Analysis did not finish',
  task: 'Decision task not opened',
} as const;
/** The analysis's step of a failed issue that was never raised, so never analysed. */
export const NOT_ANALYSED = 'Not analysed';
/** The decision task's step of a failed issue whose choice the product has not confirmed. */
export const DECISION_NOT_ANSWERED = 'Decision not confirmed yet';
/** The decision task's step of a failed issue whose task was opened, with no choice made. */
export const NO_DECISION_MADE = 'No decision made';
/**
 * The proposal's word while it has none yet, in the same state as the three steps: "Waiting" while the issue is
 * raised, "Analysing" while it is analysed, "Not analysed" once the analysis has failed.
 */
export const proposalWaitWord = (state: DecisionIssueState | null, asked = true) =>
  state === 'raising' || (state === null && !asked)
    ? STEP_WAITING
    : state === 'failed'
      ? NOT_ANALYSED
      : W.ANALYSING;
export const OPENS_NEW_TAB = W.OPENS_NEW_TAB;

/** Said once the analysing line has stood a while: the product starts analyses on its own minute. */
export const ANALYSIS_MAY_TAKE = 'Supply Chain Orchestrator checks once a minute; the analysis follows.';

/** Why the shortage asks for a decision again, after a decision was made. */
export const REVIEW_AGAIN: Record<ReReview, string> = {
  receipt: 'Review again: a receipt was recorded',
  next_day_review: 'Review again: the planning date moved',
  evidence_changed: 'Review again: the evidence changed',
};
export type ReReview = 'receipt' | 'next_day_review' | 'evidence_changed';
export const EARLIER_DECISION = 'Earlier decision, replaced: ';

/** The shortage's line once a plan finds the part no longer short. */
export const resolvedLine = (planId: string, time: string) => `No longer short since plan ${planId}, ${time}`;

// Effects past the limit: each says it was not calculated, and one note under the list says why.

/** A shipment whose effect was not calculated: what it carries, and no readiness figure. */
export const effectNotCalculated = (e: { supplierName: string; what: string; promised: string }) =>
  `The ${e.supplierName} shipment: ${e.what}, promised ${e.promised}. If it is received: not calculated.`;
export const NOT_CALCULATED = 'Not calculated.';

/**
 * The note under a list with effects not calculated: how many, and which are calculated first. `calculated` is how
 * many effects the answer worked out, which is the limit whenever any is left out.
 */
export const effectsLimitNote = (n: {
  notCalculated: number;
  shipments: number;
  calculated: number;
  overdueBasis: 'past_committed' | 'past_eta';
}) =>
  `Not calculated for ${count(n.notCalculated)} of these ${count(n.shipments)} shipments. ` +
  `Effects are calculated for up to ${count(n.calculated)} shipments: those past their ` +
  `${n.overdueBasis === 'past_eta' ? 'expected' : 'promised'} date first, then the rest by promised date, earliest first.`;

/** The tag words for one fact of a type, and for several (`<n>` stands for the count). */
export const FACT_TAG_WORDS: Record<string, { one: string; several: string }> = {
  shipment: { one: 'shipment', several: '<n> shipments' },
  effect: { one: 'effect', several: '<n> effects' },
  order: { one: 'order', several: '<n> orders' },
  option: { one: 'option <letter>', several: '<n> options' },
  supplier: { one: 'supplier record', several: '<n> supplier records' },
  shortage: { one: 'shortage', several: '<n> shortages' },
  part: { one: 'ingredient', several: '<n> ingredients' },
  lot: { one: 'lot', several: '<n> lots' },
  receipt: { one: 'receipt', several: '<n> receipts' },
  rule: { one: 'rule', several: '<n> rules' },
  line: { one: 'order line', several: '<n> order lines' },
  skip: { one: 'lot passed over', several: '<n> lots passed over' },
  fact: { one: 'fact', several: '<n> facts' },
};

/** A tag's words: the fact type in plain words, "<n> ..." for several of one type, an option with its letter. */
export function factTagWords(type: string, n: number, letter?: string): string {
  const w = Object.hasOwn(FACT_TAG_WORDS, type) ? FACT_TAG_WORDS[type] : FACT_TAG_WORDS.fact;
  if (n > 1) return w.several.replace('<n>', String(n));
  if (type === 'option' && !letter) return 'option';
  return w.one.replace('<letter>', letter ?? '');
}

/**
 * What a tag beside a reason says. One that leads to its evidence on the view says so ("See the shipment", "See 2
 * shipments", "See option A"); one whose evidence has no place of its own on the view names it ("Evidence: supplier
 * record").
 */
export function factTagLabel(type: string, n: number, letter: string | undefined, leads: boolean): string {
  const words = factTagWords(type, n, letter);
  if (!leads) return `Evidence: ${words}`;
  return n > 1 || type === 'option' ? `See ${words}` : `See the ${words}`;
}

export const PICTURE_RECEIPT = 'If this shipment is received';
export const PICTURE_CALCULATING = 'If it is received: calculating.';
export { EFFECT_NOT_CALCULATED_LIMIT as PICTURE_LIMIT } from '@/panels/evidence/words';
export const FEWER_SHIPMENTS = 'Fewer shipments';
export const moreShipmentChips = (n: number) => `+${count(n)} more`;
export const usableStock = (n: number, part: string) =>
  `${quantityWithUnit(n, part)} usable in all; too few are left when the blocked orders' turn comes.`;
export const shortStock = (n: number, part: string, blocked: number, due: number) =>
  `${quantityWithUnit(n, part)} short, over the ${count(blocked)} ${blocked === 1 ? 'order' : 'orders'} blocked; ${count(due)} ${due === 1 ? 'order' : 'orders'} due now.`;
export const balanceGain = (orders: number, baskets: number) =>
  `${count(orders)} ${orders === 1 ? 'order becomes' : 'orders become'} ready · ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
export const balanceCost = (orders: number, baskets: number, parts: LostPart[] | null | undefined) =>
  `${count(orders)} ready ${orders === 1 ? 'order becomes' : 'orders become'} short${orders ? W.shortOf(parts) : ''} · ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
export const gainNumber = (orders: number, baskets: number) =>
  `+${count(orders)} ${orders === 1 ? 'order' : 'orders'} ready · ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
export const costNumber = (orders: number) => `-${count(orders)}`;
/** Beside the bar's gain, the third figure: "net +103 orders". */
export const balanceNet = (orders: number) =>
  `net ${signedCount(orders)} ${Math.abs(orders) === 1 ? 'order' : 'orders'}`;
export const balanceName = (ship: InboundView) => {
  const e = ship.whatItFrees;
  return `${ship.supplierName}: ${balanceGain(e.ordersGained!, e.basketsGained!)}; ${balanceCost(e.ordersLost!, e.basketsLost!, lostByPartOf(e))}; ${balanceNet(e.ordersGained! - e.ordersLost!)}.`;
};
export const shipmentChip = (ship: InboundView, detail: ShortageDetail) => {
  const n = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((sum, l) => sum + l.quantity, 0);
  const unit = unitsName(detail.shortage.partName);
  const quantity =
    unit === 'packs'
      ? `${count(n)} ${n === 1 ? 'pack' : 'packs'}`
      : quantityWithUnit(n, detail.shortage.partName);
  const status = inboundStatusInSentence(ship, detail.context.planningDate).replace(
    ', not yet its promised date',
    '',
  );
  return `${ship.supplierName}: ${quantity} · ${ship.pastCommitted ? `promised ${sentenceDate(ship.committed, detail.context.planningDate)}, ` : ''}${status}`;
};

/** The one button under the option cards: it names the chosen option, as "Decide: ask the dock". */
export const decideAs = (label: string) => `Decide: ${label.charAt(0).toLowerCase()}${label.slice(1)}`;
export const CHOOSE_AN_OPTION = 'Choose an option above.';
export const DECISION_FINAL = 'A decision cannot be taken back.';
/** After it, where the workspace can be reset (the practice data the header names): what puts it all back. */
export const PRACTICE_RESET = 'This is practice: Reset this workspace puts everything back.';

/**
 * Beside the Decide button, before the press: what the press does, then that it is final. The call is named by the
 * option chosen; a hold calls nobody.
 */
export function decisionRecords(optionId: 'ask_dock' | 'chase_supplier' | 'hold_review' | null): string {
  const records = 'This records your choice in Supply Chain Orchestrator.';
  if (optionId === 'hold_review') return `${records} Contrast contacts nobody.`;
  return `${records} Contrast contacts nobody: the call to the ${optionId === 'chase_supplier' ? 'supplier' : 'dock'} is yours.`;
}

/**
 * After the decision, the one next step, by what is true then: the receipt of the shipment it points at, named, so the
 * button and the marked row of the table never name two different shipments.
 */
export function nextRecordReceipt(supplierName: string, quantity: string): string {
  return `Record ${possessive(supplierName)} ${quantity} when they arrive`;
}

/**
 * The first line after a decision: the next step, in one line. The call the option names is the reader's own; then
 * the button under the lines, which records the packs when they are in, or opens today's release. Where the button
 * records another shipment than the one decided, the line names that shipment, so "the packs" never reads as the ones
 * the call is about.
 */
export function nextLine(
  optionId: 'ask_dock' | 'chase_supplier' | 'hold_review',
  receipt: boolean,
  other?: { supplierName: string; quantity: string },
): string {
  const call =
    optionId === 'ask_dock'
      ? 'ask the dock yourself'
      : optionId === 'chase_supplier'
        ? 'call the supplier yourself'
        : null;
  if (receipt && other) {
    const when = `when ${possessive(other.supplierName)} ${other.quantity} are in, press the button below to record them.`;
    return call ? `Next: ${call}. Meanwhile, ${when}` : `Next: ${when}`;
  }
  if (receipt)
    return `Next: ${call ? `${call}; then, ` : ''}when the packs are in, press the button below to record them.`;
  return `Next: ${call ? `${call}; meanwhile, ` : ''}review today's release with the button below.`;
}

const possessive = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/**
 * Above the next step when it names another shipment than the one decided: why, from the two rows' own figures, so the
 * step never reads as passing over the decision. The second half says what the table's marked row says.
 */
export function nextNotDecided(
  partName: string,
  decided: { supplierName: string; quantity: number; ordersLost: number },
  next: {
    supplierName: string;
    quantity: number;
    ordersGained: number;
    gainedDueNow: number | null;
    dueNow: number;
  },
): string {
  const lost = `${count(decided.ordersLost)} ready ${decided.ordersLost === 1 ? 'order' : 'orders'} short`;
  return `Received alone, ${possessive(decided.supplierName)} ${quantityWithUnit(decided.quantity, partName)} would make ${lost}; ${possessive(next.supplierName)} ${count(next.quantity)} would free ${freed(next)}, with none becoming short.`;
}

/** What the marked row frees: the orders due now where the answer says it frees all of them, else its orders. */
function freed(e: { ordersGained: number; gainedDueNow: number | null; dueNow: number }): string {
  if (e.gainedDueNow !== null && e.dueNow > 0 && e.gainedDueNow === e.dueNow)
    return `the ${count(e.dueNow)} ${e.dueNow === 1 ? 'order' : 'orders'} due now`;
  return `${count(e.ordersGained)} ${e.ordersGained === 1 ? 'order' : 'orders'}`;
}

/**
 * Beside the options, where the rules pick a shipment other than the table's marked row: the two read as one answer.
 * Asking is a decision that reserves nothing, receiving is the step after it, and the marked row's shipment, named
 * with its own figures, would free orders on its own.
 */
export const ASKING_RESERVES_NOTHING =
  'Asking the dock or the supplier costs nothing and reserves nothing; receiving the packs is a separate step.';
export function markedFreesAlone(e: {
  supplierName: string;
  quantity: string;
  status: string;
  ordersGained: number;
  gainedDueNow: number | null;
  dueNow: number;
}): string {
  return `${possessive(e.supplierName)} ${e.quantity}, ${e.status}, would by themselves free ${freed(e)}, with none becoming short.`;
}
export const NEXT_REVIEW_RELEASE = "Review today's release";

/** On the chosen card once decided, with the time of the decision. */
export const yourDecision = (time: string | null) => (time ? `Your decision, ${time}` : 'Your decision');

/**
 * An option's effect, where the answer gives one for the shipment it names: "If received: 113 more orders ready, 10
 * ready orders become short of gingerbread cookies; net 103".
 */
export function optionEffectLine(e: {
  ordersGained: number;
  ordersLost: number;
  netOrders: number;
  lostByPart: LostPart[] | null;
}): string {
  const gained = `${count(e.ordersGained)} more ${e.ordersGained === 1 ? 'order' : 'orders'} ready`;
  const lost =
    e.ordersLost === 0
      ? 'none become short'
      : `${count(e.ordersLost)} ready ${e.ordersLost === 1 ? 'order becomes' : 'orders become'} short${W.shortOf(e.lostByPart)}`;
  return `If received: ${gained}, ${lost}; net ${count(e.netOrders)}`;
}

/** Above the table of undelivered shipments: when a receipt is recorded. */
export const receiptOnlyWhenIn = (partName: string) =>
  `Record a receipt only when the ${unitsName(partName)} are really in: the plan then counts them as stock.`;

/**
 * The row a first-time reader should use, marked with what it does, from its own figures: the shipment that makes the
 * most orders ready while none that are ready become short. It names the orders due now where the answer says how many
 * of them it frees and that is all of them.
 */
export function suggestedRow(e: {
  ordersGained: number;
  gainedDueNow: number | null;
  dueNow: number;
}): string {
  return `Frees ${freed(e)}; none become short`;
}

/** In place of a figure still being worked out after a receipt, and of one left out by the limit. */
export const CALCULATING = 'Calculating.';

/** In the green box after a receipt recorded here: the one way back, named by what can be done there. */
export const backToRelease = (readyDueNow: number) =>
  readyDueNow > 0
    ? `Back to the board to release ${count(readyDueNow)} ${readyDueNow === 1 ? 'order' : 'orders'} due now`
    : W.BACK_TO_BOARD;

// The result of the chosen shipment, above the picture: two figures, each before and after.
/** The tiles together, for a reader of words. */
export const RESULT_NAME = 'If this shipment is received';
export const RESULT_DUE_NOW = 'Due now, ready';
/** While the board's count of the orders due now that are ready is still read, for a reader of words. */
export const RESULT_DUE_NOW_WAITING = "Waiting for the board's count";
export const RESULT_ALL_DATES = 'All dates';
export const resultGain = (orders: number) => `+${count(orders)}`;
export const RESULT_READY = 'ready';
export const resultLost = (orders: number) => (orders === 0 ? 'none' : count(orders));
export const resultLostWords = (orders: number) => (orders === 1 ? 'becomes short' : 'become short');
/** The third figure: the orders made ready less the ready ones made short, "+103". */
export const RESULT_NET = 'net';
export const resultNet = (orders: number) => signedCount(orders);
/** For a reader of words: "94 now, 97 after the receipt". */
export const resultDueNowName = (now: number, after: number) =>
  `${count(now)} now, ${count(after)} after the receipt`;
/**
 * Under the tiles: whose shipment the figures are for, and the expiry they assume, said where the figure stands. The
 * data gives an undelivered shipment no expiry date, so every figure counts its packs as keeping long enough for every
 * order, whichever day the rules count as the last; recording the receipt asks for the real date.
 */
export const resultBasis = (what: string, supplier: string) =>
  `If the ${what} from ${supplier} are received, assuming they keep long enough for every order; recording the receipt asks their expiry date.`;
/**
 * On the stock bar: the usable stock, and the last order in the queue that gets any of it. The plan does not say that
 * the stock is used up by then: what is left may be too little for the next order that needs it.
 */
export const stockBarLine = (n: number, part: string, position: number) =>
  `${quantityWithUnit(n, part)} usable in all; the last order to get any is at queue position ${count(position)}.`;

// The shipments table's effect, as four figures under their own small headings.
export const ALONE_READY = 'Ready';
export const ALONE_SHORT = 'Become short';
export const ALONE_NET = 'Net';
export const aloneNet = (orders: number) => signedCount(orders);
/** The net in the effect's words, for a reader of words: "; net +103". */
export const aloneNetWords = (orders: number) => `; net ${signedCount(orders)}`;
export const aloneToday = (dueNow: number) => `Today's ${count(dueNow)}`;
export const aloneGain = (orders: number) => `+${count(orders)}`;
export const aloneLoss = (orders: number) => count(orders);
export const aloneFrees = (freed: number, dueNow: number) =>
  freed === dueNow ? `frees all ${count(dueNow)}` : `frees ${count(freed)} of ${count(dueNow)}`;
/** The same for a reader of words, after the effect in words: "frees the 3 orders due now". */
export const aloneFreesWords = (freed: number, dueNow: number) =>
  freed === dueNow
    ? `frees the ${count(dueNow)} ${dueNow === 1 ? 'order' : 'orders'} due now`
    : `frees ${count(freed)} of the ${count(dueNow)} orders due now`;

// How many packs are enough: the control that moves the packs received of the picked shipment from none to all of them.
/** A number of the ingredient's units: "6 packs", "1 pack"; "6 toffee" where its name gives no count. */
const unitsOf = (n: number, partName: string) => {
  const unit = unitsName(partName);
  return unit === 'packs' ? `${count(n)} ${n === 1 ? 'pack' : 'packs'}` : `${count(n)} ${unit}`;
};
const signedCount = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');
const ordersWord = (n: number) => (n === 1 ? 'order' : 'orders');
export const PACKS_HEADING = 'How many packs are enough?';
/**
 * The shipment the heading asks about, under it: "Of the late 440 packs of candy canes from Cocoa Ridge Chocolatiers",
 * "late" only where the shipment is past the date it was promised for.
 */
export const packsHeadingOf = (full: number, partName: string, supplier: string, late = false) =>
  `Of the ${late ? 'late ' : ''}${quantityWithUnit(full, partName)} from ${supplier}`;
/**
 * The sentence the control opens with, which answers its heading: the fewest units that free the orders due now that
 * any quantity frees, and the last quantity before the first ready order becomes short. "8 packs free all 3 orders due
 * now, and up to 119 packs no ready order becomes short." Where no quantity frees an order due now, only the second half.
 */
export function packsOpening(p: {
  dueNow: { quantity: number; freed: number; blocked: number } | null;
  firstLoss: number | null;
  full: number;
  partName: string;
  /** How many orders due now are short of the ingredient; with none, the sentence first says so. */
  shortDueNow?: number;
}): string {
  const u = (n: number) => unitsOf(n, p.partName);
  const loss = p.firstLoss;
  if (!p.dueNow) {
    const none =
      p.shortDueNow === 0 ? `No order due now is short of ${shortPartName(p.partName, false)}; ` : '';
    const rest =
      loss === null
        ? `No quantity of the ${quantityWithUnit(p.full, p.partName)} makes a ready order short.`
        : loss <= 1
          ? `At ${u(1)} a ready order already becomes short.`
          : `Up to ${u(loss - 1)} no ready order becomes short.`;
    return none ? none + rest.charAt(0).toLowerCase() + rest.slice(1) : rest;
  }
  const { quantity: q, freed, blocked } = p.dueNow;
  const whom =
    freed === blocked
      ? blocked === 1
        ? 'the order due now'
        : blocked === 2
          ? 'both orders due now'
          : `all ${count(blocked)} orders due now`
      : freed < blocked
        ? `${count(freed)} of the ${count(blocked)} orders due now`
        : `${count(freed)} ${freed === 1 ? 'order' : 'orders'} due now`;
  const head = `${u(q)} ${q === 1 ? 'frees' : 'free'} ${whom}`;
  if (loss === null) return `${head}, and no quantity makes a ready order short.`;
  if (loss - 1 >= q) return `${head}, and up to ${u(loss - 1)} no ready order becomes short.`;
  return `${head}, though at ${u(loss)} the first ready order already becomes short.`;
}
/**
 * Why the fewest for the order named is more than it is short by: the orders ahead of it in the queue take the first
 * units. "It is short by 4 packs; the first 2 go to Main Street Market, queue 92, which is ahead of it in the queue."
 * The orders are named only when what they are short by adds up to what goes ahead; otherwise they are counted.
 */
export function packsAhead(p: {
  short: number;
  ahead: number;
  orders: { customerName: string; position: number }[];
  partName: string;
}): string {
  const head = `It is short by ${unitsOf(p.short, p.partName)}; the first ${count(p.ahead)} go to`;
  const named = p.orders.map((o) => `${o.customerName}, queue ${count(o.position)}`);
  if (named.length === 1) return `${head} ${named[0]}, which is ahead of it in the queue.`;
  if (named.length === 2) return `${head} ${named[0]}, and ${named[1]}, which are ahead of it in the queue.`;
  if (named.length > 2)
    return `${head} ${named[0]}, ${named[1]} and ${count(named.length - 2)} more orders ahead of it in the queue.`;
  return `${head} orders ahead of it in the queue.`;
}
/** The control's name, for a reader of words: "Packs of candy canes received from Cocoa Ridge Chocolatiers". */
export const packsControlName = (partName: string, supplier: string) =>
  `${unitsName(partName) === 'packs' ? 'Packs' : 'Units'} of ${shortPartName(partName, false)} received from ${supplier}`;
/** While the answer is worked out: "Working out what each quantity of the 440 packs of candy canes would change." */
export const packsWorking = (full: number, partName: string) =>
  `Working out what each quantity of the ${quantityWithUnit(full, partName)} would change.`;
export const PACKS_NOT_READ = 'What each quantity would change could not be worked out.';
/** The answer the control opens on: "6 packs are the fewest that free Lakeview Supermarket, queue 93." */
export const packsFewest = (n: number, partName: string, store: string, position: number) =>
  `${unitsOf(n, partName)} ${n === 1 ? 'is' : 'are'} the fewest that free ${store}, queue ${count(position)}.`;
/** A shipment that frees no order at any quantity says so. */
export const packsFreeNothing = (full: number, partName: string) =>
  `No quantity of the ${quantityWithUnit(full, partName)} makes an order ready.`;
/** A list of runs of quantities: "122", "122 and 123", "122 to 130"; two or three runs joined with "and". */
const runsWords = (runs: { from: number; to: number }[]) => {
  const one = (r: { from: number; to: number }) =>
    r.from === r.to
      ? count(r.from)
      : r.to === r.from + 1
        ? `${count(r.from)} and ${count(r.to)}`
        : `${count(r.from)} to ${count(r.to)}`;
  const words = runs.map(one);
  return words.length === 1 ? words[0] : `${words.slice(0, -1).join(', ')} and ${words[words.length - 1]}`;
};
/**
 * Under "How this is counted": where the losses start, the quantities above that cost nothing again, and where they
 * never stop, as the figures of every quantity show it. "At 120 packs the first ready order becomes short; at 122 and
 * 123 packs none is short again, and from 124 packs on at least one is short at every quantity." Past three runs that
 * cost nothing again, they are only said to be there.
 */
export function packsLosses(p: {
  firstLoss: number | null;
  every: number | null;
  steps: { from: number; to: number; ordersLost: number }[];
  full: number;
  partName: string;
}): string {
  const u = (n: number) => unitsOf(n, p.partName);
  const first = p.firstLoss;
  if (first === null)
    return `No quantity of the ${quantityWithUnit(p.full, p.partName)} makes a ready order short.`;
  const end = p.every ?? p.full + 1;
  const again = p.steps.filter((s) => s.ordersLost === 0 && s.from > first && s.to < end);
  const head = `At ${u(first)} the first ready order becomes short`;
  const between =
    again.length === 0
      ? ''
      : again.length <= 3
        ? `; at ${runsWords(again)} ${unitsName(p.partName)} none is short again`
        : '; some larger quantities make none short again';
  if (p.every === null) return `${head}${between}; all ${u(p.full)} make none short.`;
  if (p.every === first) return `${head}, and from there on at least one is short at every quantity.`;
  return `${head}${between}, and from ${u(p.every)} on at least one is short at every quantity.`;
}
/** After the number box: "of 440 packs". */
export const packsOfFull = (full: number, partName: string) => `of ${unitsOf(full, partName)}`;
/** The number box beside the control, for a reader of words: "Packs received, from 0 to 440". */
export const packsBoxName = (full: number, partName: string) =>
  `${unitsName(partName) === 'packs' ? 'Packs' : 'Units'} received, from 0 to ${count(full)}`;
/** The buttons either side of the number box: "1 pack fewer" and "1 pack more". */
export const packsFewer = (partName: string) => `${unitsOf(1, partName)} fewer`;
export const packsMore = (partName: string) => `${unitsOf(1, partName)} more`;
/** The control's value for a reader of words: "6 packs: 2 orders become ready, none become short, net 2 orders." */
export const packsValueText = (
  n: number,
  partName: string,
  s: { ordersGained: number; ordersLost: number; netOrders: number },
) =>
  `${unitsOf(n, partName)}: ${count(s.ordersGained)} ${s.ordersGained === 1 ? 'order becomes' : 'orders become'} ready, ${
    s.ordersLost === 0
      ? 'none become'
      : `${count(s.ordersLost)} ready ${s.ordersLost === 1 ? 'order becomes' : 'orders become'}`
  } short, net ${signedCount(s.netOrders)} ${ordersWord(Math.abs(s.netOrders))}.`;
/** The three figures at the quantity chosen, each under its own name: gained, lost and net, never one alone. */
export const PACKS_GAINED = 'Become ready';
export const PACKS_LOST = 'Become short';
export const PACKS_NET = 'Net';
export const packsFigure = signedCount;
export const packsBaskets = (n: number) => `${signedCount(n)} ${Math.abs(n) === 1 ? 'basket' : 'baskets'}`;
/** Of the orders that become ready, those due now: "2 due now". */
export const packsDueNow = (n: number) => `${count(n)} due now`;
/** The figures' name for a reader of words: "At 6 packs". */
export const packsAt = (n: number, partName: string) => `At ${unitsOf(n, partName)}`;
/** The stops a reader can press, as a group, for a reader of words. */
export const PACKS_STOPS_NAME = 'Go to a quantity';
/*
 * The stops a reader can press, each naming the shipment it is a quantity of, as the control's link names it ("the late
 * 440", "today's 117", "Cocoa Ridge Chocolatiers' 440"), so that a stop never reads as advice about another shipment.
 */
/** The stop at the fewest packs that free the order marked on the board: "6 of the late 440: the fewest that free Lakeview Supermarket". */
export const packsStopFewest = (n: number, shipment: string, store: string) =>
  `${count(n)} of ${shipment}: the fewest that free ${store}`;
/**
 * The stop at the last quantity before the first ready order becomes short: "119 of the late 440: the last before a
 * ready order becomes short". A larger quantity may cost nothing again after that one, so it never says "the most".
 */
export const packsStopSafe = (n: number, shipment: string) =>
  `${count(n)} of ${shipment}: the last before a ready order becomes short`;
/** The stop beside it, at the first quantity that makes a ready order short: "120: the first that makes a ready order short". */
export const packsStopLoss = (n: number) => `${count(n)}: the first that makes a ready order short`;
/** The stop at the whole shipment: "All of the late 440". */
export const packsStopWhole = (shipment: string) => `All of ${shipment}`;
type Said = { ordersGained: number; gainedDueNow: number; ordersLost: number; netOrders: number };
const gainedWords = (s: Said) => {
  const g = s.ordersGained;
  if (g === 0) return 'no order becomes ready';
  const due =
    s.gainedDueNow === 0
      ? ''
      : s.gainedDueNow === g
        ? g === 1
          ? ', due now'
          : g === 2
            ? ', both due now'
            : `, all ${count(g)} due now`
        : `, ${count(s.gainedDueNow)} of them due now`;
  return `${count(g)} ${g === 1 ? 'order becomes' : 'orders become'} ready${due}`;
};
const lostWords = (n: number) =>
  n === 0
    ? 'no ready order becomes short'
    : `${count(n)} ready ${n === 1 ? 'order becomes' : 'orders become'} short`;
/**
 * The sentence at a stop, shown once the control rests there: what that quantity frees and what it costs. At the whole
 * shipment: "All 440 packs: 113 orders become ready, 3 of them due now, and 10 ready orders become short, net +103
 * orders." At the last quantity before a loss, what one more costs: "At 119 packs, 58 orders become ready, 3 of them due
 * now, and no ready order becomes short; 1 pack more makes a ready order short." Elsewhere: "At 6 packs, 2 orders become
 * ready, both due now, and no ready order becomes short."
 */
export function packsSaid(
  n: number,
  partName: string,
  s: Said,
  p: { whole: boolean; next: { ordersLost: number } | null },
): string {
  const net =
    s.ordersLost > 0 ? `, net ${signedCount(s.netOrders)} ${ordersWord(Math.abs(s.netOrders))}` : '';
  const what = `${gainedWords(s)}, and ${lostWords(s.ordersLost)}${net}`;
  if (p.whole) return `All ${unitsOf(n, partName)}: ${what}.`;
  const more =
    p.next && p.next.ordersLost > s.ordersLost && s.ordersLost === 0
      ? `; ${unitsOf(1, partName)} more makes ${p.next.ordersLost === 1 ? 'a ready order' : `${count(p.next.ordersLost)} ready orders`} short`
      : '';
  return `At ${unitsOf(n, partName)}, ${what}${more}.`;
}
export const PACKS_NOTHING_RECORDED = 'Moving it records nothing.';
/** The button that shows the small print: how the losses run, what every figure assumes, the shipments weighed alone. */
export const PACKS_COUNTED = 'How this is counted';
/** What every figure assumes, as the shipments' table does. */
export const packsBasis = (partName: string, otherLines: boolean) =>
  `Each figure is what that many ${unitsName(partName)} would change if received, assuming they keep long enough for every order${
    otherLines ? ", the shipment's other ingredients received in full" : ''
  }; recording the receipt asks their expiry date.`;
/** The orders made short at the quantity chosen, each naming the earlier orders that take what it needs. */
type Taken = { total: number; orders: { position: number; customerName: string }[]; more: number };
const earlier = (t: Taken) => {
  const named = t.orders.slice(0, 2).map((o) => `queue ${count(o.position)}`);
  const rest = t.total - named.length;
  if (t.total === 1) return `the earlier order at ${named[0]}`;
  if (rest === 0) return `the earlier orders at ${named.join(' and ')}`;
  return `the earlier orders at ${named.join(', ')} and ${count(rest)} more`;
};
/**
 * One order made short: "Evergreen Grocers, queue 255, can no longer be packed: this receipt frees the earlier orders
 * at queue 249, queue 248 and 56 more, which use the gingerbread cookies it needs." At most two orders are named;
 * "Why?" gives the rest. A place in the queue is always written "queue 381", as the control's answer writes "queue 93".
 * Another order of the store the control names is said to be another, with the day it is due, so that it is never read
 * as the order named: "Another order of Lakeview Supermarket, queue 381, due Tue 5 Jan 2027, can no longer be packed:
 * ...".
 */
export function packsLostRow(
  order: { customerName: string; position: number },
  shortOf: { partName: string; takenBy: Taken }[],
  another?: { due: string; planningDate: string },
): string {
  const head = another
    ? `Another order of ${order.customerName}, queue ${count(order.position)}, due ${sentenceDate(another.due, another.planningDate)}, can no longer be packed`
    : `${order.customerName}, queue ${count(order.position)}, can no longer be packed`;
  const parts = shortOf.filter((p) => p.takenBy.total > 0);
  if (parts.length === 0)
    return shortOf.length
      ? `${head}: it is short of ${shortOf.map((p) => shortPartName(p.partName, false)).join(' and ')}.`
      : `${head}.`;
  const clauses = parts.map((p, i) =>
    i === 0
      ? `this receipt frees ${earlier(p.takenBy)}, which ${p.takenBy.total === 1 ? 'uses' : 'use'} the ${shortPartName(p.partName, false)} it needs`
      : `the ${shortPartName(p.partName, false)} it needs goes to ${earlier(p.takenBy)}`,
  );
  return `${head}: ${clauses.join('; ')}.`;
}
export const PACKS_WHY = 'Why?';
/**
 * Under "Why?": "Orders ahead of it in the queue that this receipt makes ready now take the gingerbread cookies it
 * needed, nearest first: Main Street Market (queue 249), Corner Pantry (queue 248), ... and 53 more."
 */
export const packsWhy = (partName: string, t: Taken) => {
  const listed = t.orders.slice(0, 5).map((o) => `${o.customerName} (queue ${count(o.position)})`);
  const rest = t.total - listed.length;
  return `Orders ahead of it in the queue that this receipt makes ready now take the ${shortPartName(partName, false)} it needed, nearest first: ${listed.join(', ')}${rest > 0 ? `, and ${count(rest)} more` : ''}.`;
};
/**
 * Above the orders made short, where one of them is another order of the store named, the order named, still freed at
 * that quantity: "Lakeview Supermarket, queue 93, is still freed at 121 packs."
 */
export const packsStillFreed = (store: string, position: number, n: number, partName: string) =>
  `${store}, queue ${count(position)}, is still freed at ${unitsOf(n, partName)}.`;
/** While the orders a quantity makes short are read: the instance plans every open order again at that quantity. */
export const PACKS_ROWS_LOADING = 'Counting over all open orders…';
export const PACKS_ROWS_NOT_READ = 'The orders it makes short could not be read.';
/** The list of orders made short, for a reader of words. */
export const packsLostName = (n: number, partName: string) =>
  `Ready orders made short at ${unitsOf(n, partName)}`;
/** The orders the list holds past the first three, which "Show the other N" shows: never more than the list holds. */
export const packsMoreRows = (n: number) => `Show the other ${count(n)}`;
/** Past the list's last order, those it does not hold, as a number: "12 more are not listed here." */
export const packsUnlisted = (n: number) => `${count(n)} more ${n === 1 ? 'is' : 'are'} not listed here.`;
export const PACKS_FEWER_ROWS = 'Show fewer';
/**
 * Every shipment of the ingredient on its way, each weighed alone, with each order counted once however many of them
 * free it. Said so that nobody takes it for every shipment received together: "Weighed one at a time, never together,
 * the 10 shipments of candy canes on their way could make 120 different orders ready and 10 different ready orders
 * short."
 */
export const packsCountedOnce = (shipments: number, partName: string, gained: number, lost: number) =>
  `Weighed one at a time, never together, the ${count(shipments)} shipments of ${shortPartName(partName, false)} on their way could make ${count(gained)} different ${ordersWord(gained)} ready and ${
    lost === 0 ? 'no ready order' : `${count(lost)} different ready ${ordersWord(lost)}`
  } short.`;
