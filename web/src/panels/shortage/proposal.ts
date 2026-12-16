// The proposal as the shortage view reads it, and the tags each of its reasons carries. The answer's own type is
// widened here so that a proposal with or without `lines`, `provider` and `model`, and with the reason for an
// unpriced model, all read the same way; a Proposal of the API is assignable to it.
import { quantityWithUnit } from '@/api/format';
import type {
  DecisionIssue,
  FallbackReason,
  InboundView,
  Option,
  Proposal,
  ShortageDetail,
} from '@/api/types';
import { recommendedAction, type ActionShipment } from './actionWords';
import { openFoldsOf } from './Fold';
import { gainedDueNowOf, inboundStatusInSentence } from './inbound';
import { factTagLabel, factTagWords } from './words';

/** Why a proposal came from the rules: the API's reasons, and an unpriced model, which is refused before any request. */
export type ProposalReason = FallbackReason | 'model_not_priced';

/** One reason of a proposal: its sentence, and the ids of the facts it rests on, in order. */
export type ProposalLine = { text: string; factIds: string[] };

/** The proposal of GET /shortages/{episodeId}, with the fields a newer answer carries made optional. */
export type ProposalNow = Omit<Proposal, 'fallbackReason' | 'lines' | 'provider' | 'model'> & {
  fallbackReason: ProposalReason | null;
  lines?: ProposalLine[];
  provider?: string | null;
  model?: string | null;
};

/**
 * The proposal the view shows ranked: the answer's, once the decision issue has been analysed. An installation answers
 * the rules' ranking from the moment the issue is raised, while the product still analyses it and after an analysis
 * that failed; the view says "Analysing" and "Not analysed" then, and shows the ranking only after the analysis.
 */
export function shownProposal(detail: ShortageDetail): ProposalNow | null {
  const proposal: ProposalNow | null = detail.evidence.proposal;
  const issue = detail.shortage.decisionIssue;
  if (!proposal || !issue) return proposal;
  return analysed(issue) ? proposal : null;
}

/**
 * Whether the product has analysed the decision issue, so its ranking may be shown: not while it is raised or analysed,
 * nor after an analysis that did not finish.
 */
export function analysed(issue: DecisionIssue): boolean {
  if (issue.state === 'raising' || issue.state === 'analysing') return false;
  return !(issue.state === 'failed' && issue.productSteps.analyse.state !== 'done');
}

/**
 * The option the proposal's pick line names, or undefined while it names none and says "Waiting", "Analysing" or "Not
 * analysed" instead. The tour's third card reads the same, so it names the options and their pick only while this does.
 */
export function shownPick(detail: ShortageDetail): Option | undefined {
  const proposal = shownProposal(detail);
  const options = detail.shortage.decisionIssue?.options ?? [];
  return proposal ? options.find((o) => o.optionId === proposal.ranking[0]) : undefined;
}

/** A tag beside a reason: one per fact type the reason cites, in order of first appearance. */
export interface FactTag {
  /** The fact type, the part of the id before the first colon (`fact` for an id without one). */
  type: string;
  /** Every id of that type on the line, in the line's order. */
  factIds: string[];
  /** The tag's words: the type in plain words, or "<n> ..." when the line rests on several of one type. */
  words: string;
  /** What the tag says on the view: that it leads to the fact ("See the shipment"), or the fact it names. */
  label: string;
  /** The test id of the element on the page that shows the fact, which the tag scrolls to; null when there is none. */
  target: string | null;
}

/** Where a fact id's type ends; an id the page cannot type has the type `fact`. */
export const typeOf = (factId: string): string => {
  const i = factId.indexOf(':');
  return i > 0 ? factId.slice(0, i) : 'fact';
};

/** The part of a fact id after its type, up to any further qualifier (`supplier:SUP001/committed` gives `SUP001`). */
export const subjectOf = (factId: string): string => {
  const i = factId.indexOf(':');
  return (i > 0 ? factId.slice(i + 1) : factId).split('/')[0];
};

/**
 * The tags of one reason. Shipments scroll to their row in the undelivered shipments, options to their card, and an
 * effect to the effect line when that line shows the same shipment's effect (`effectShipmentId`), else to that
 * shipment's row, whose "If received alone" says it; other facts are named but have no place of their own on the view.
 */
export function factTags(
  line: ProposalLine,
  options: Option[],
  effectShipmentId: string | null = null,
): FactTag[] {
  const byType = new Map<string, string[]>();
  for (const id of line.factIds) {
    const type = typeOf(id);
    const ids = byType.get(type) ?? [];
    if (!ids.includes(id)) ids.push(id);
    byType.set(type, ids);
  }
  const tags = [...byType].map(([type, factIds]) => {
    const first = subjectOf(factIds[0]);
    const option = type === 'option' ? options.find((o) => o.optionId === first) : undefined;
    let target: string | null = null;
    if (type === 'shipment') target = `inbound-${first}`;
    else if (option) target = `option-${option.optionId}`;
    else if (type === 'effect' && factIds.length === 1)
      target = effectShipmentId !== null && first === effectShipmentId ? 'effect-line' : `inbound-${first}`;
    return {
      type,
      factIds,
      words: factTagWords(type, factIds.length, option?.letter),
      label: factTagLabel(type, factIds.length, option?.letter, target !== null),
      target,
    };
  });
  // An effect that leads to the same row as the reason's shipment would be a second tag to one place: the shipment's
  // tag is kept.
  const shipmentRows = new Set(tags.filter((t) => t.type === 'shipment').map((t) => t.target));
  return tags.filter((t) => !(t.type === 'effect' && t.target !== null && shipmentRows.has(t.target)));
}

/**
 * A reason as the view shows it. Where the sentence names a shipment the reason rests on by the start of its id
 * ("Shipment d9882c88 from ..."), the id is left out: the view names a shipment by its supplier, as its table of
 * undelivered shipments does, and the tag beside the reason leads to that row.
 */
export function reasonText(line: ProposalLine): string {
  let text = line.text;
  for (const id of line.factIds) {
    if (typeOf(id) !== 'shipment') continue;
    const short = subjectOf(id).slice(0, 8);
    if (!/^[0-9a-f]{8}$/.test(short)) continue;
    text = text
      .replace(`Shipment ${short} from `, 'The shipment from ')
      .replace(`shipment ${short} from `, 'the shipment from ');
  }
  return text;
}

/** Brings the element with this test id into view, its closed headings opened, and marks it for a moment so the eye
 * finds it. */
export function showFact(target: string): void {
  const el = [...document.querySelectorAll<HTMLElement>('[data-testid]')].find(
    (e) => e.dataset.testid === target,
  );
  if (!el) return;
  // A fact under one of the view's closed headings is shown with its heading opened.
  openFoldsOf(el);
  const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
  el.scrollIntoView({ block: 'center', behavior: still ? 'auto' : 'smooth' });
  if (typeof el.animate !== 'function') return;
  const mark = getComputedStyle(document.documentElement)
    .getPropertyValue('--mantine-color-yellow-light')
    .trim();
  if (!mark) return;
  // No closing frame: the colour eases back to the element's own.
  el.animate(
    [
      { backgroundColor: mark, offset: 0 },
      { backgroundColor: mark, offset: 0.6 },
    ],
    {
      duration: 1800,
      easing: 'ease-out',
    },
  );
}

/** The option the view leads with, and its shipment: the decision in force while its action is outstanding, else the
 * option the rules put first; null until the decision issue gives its options. */
export interface Lead {
  option: Option;
  decided: boolean;
  ship: InboundView | null;
}

export function leadOf(detail: ShortageDetail): Lead | null {
  const options = detail.shortage.decisionIssue?.options ?? [];
  const decidedId = detail.shortage.actionOutstanding?.optionId ?? null;
  const decided = decidedId ? options.find((o) => o.optionId === decidedId) : undefined;
  const option = decided ?? options.find((o) => o.optionId === detail.evidence.rulesPick);
  if (!option) return null;
  const ship = option.shipmentId
    ? (detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId) ?? null)
    : null;
  return { option, decided: !!decided, ship };
}

/** A shipment as the action's words name it: its supplier, its quantity of the short ingredient, its status today. */
export function actionShipment(detail: ShortageDetail, ship: InboundView): ActionShipment {
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  return {
    supplierName: ship.supplierName,
    what: quantityWithUnit(qty, detail.shortage.partName),
    single: qty === 1,
    status: inboundStatusInSentence(ship, detail.context.planningDate),
  };
}

/**
 * What to do first, in one sentence, while the shortage waits for a decision: the option the rules put first, its
 * shipment and what receiving it would change. Null once a decision is made or being saved (the state line then says
 * it), and while the rules have no pick that can be chosen. `thisOrder`: said in "Why not?" for an order due now that
 * this ingredient alone stops.
 */
export function actionSentence(detail: ShortageDetail, thisOrder = false): string | null {
  if (detail.shortage.state !== 'decision_required') return null;
  const state = detail.shortage.decisionIssue?.state;
  if (state === 'decided' || state === 'deciding') return null;
  const lead = leadOf(detail);
  if (!lead || lead.decided || !lead.option.legal) return null;
  const e = lead.ship?.whatItFrees;
  const effect =
    lead.ship && e && e.computed && e.ordersGained !== null && e.ordersLost !== null
      ? { ordersGained: e.ordersGained, ordersLost: e.ordersLost, gainedDueNow: gainedDueNowOf(lead.ship) }
      : null;
  const b = detail.shortage.figures.blockedOrders;
  return recommendedAction({
    optionId: lead.option.optionId,
    sentence: lead.option.sentence,
    shipment: lead.ship ? actionShipment(detail, lead.ship) : null,
    effect,
    dueNow: b.overdue + b.today,
    thisOrder,
  });
}
