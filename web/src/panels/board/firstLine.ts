// The board's two lines under a shortage on the first screen, worked out from the shortage's own answer (the one the
// shortage view reads): the action the rules put first, in place of "Decision needed.", and what each of two
// deliveries would gain, cost and net. Every figure, name and day comes from that answer; nothing here is a figure.
import { count, dateOf, packSize, sentenceDate, shortPartName, unitsName } from '@/api/format';
import type { InboundView, Shortage, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { firstLateShipment } from '@/panels/shortage/FixBlock';
import { gainedDueNowOf, lostDueNowOf } from '@/panels/shortage/inbound';
import { actionSentence, leadOf } from '@/panels/shortage/proposal';
import { receivedForms } from './receivedLine';
import * as B from './words';

/** A shipment's quantity of the short ingredient with its unit, without the ingredient's name: "117 packs". */
function quantityOf(detail: ShortageDetail, ship: InboundView): string {
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  const name = detail.shortage.partName;
  const units = qty === 1 && packSize(name) !== null ? 'pack' : unitsName(name);
  return `${count(qty)} ${units}`;
}

/**
 * A shipment as the board names it: "today's 117 packs" where it is expected on the planning date, "the late 440 packs"
 * once past its promised date, else "the 60 packs expected Mon 14 Dec".
 */
export function shipmentName(detail: ShortageDetail, ship: InboundView): string {
  const what = quantityOf(detail, ship);
  const planningDate = detail.context.planningDate;
  if (ship.pastCommitted) return B.lateShipment(what);
  if (dateOf(ship.eta) === planningDate) return B.todaysShipment(what);
  return B.shipmentExpected(what, sentenceDate(ship.eta, planningDate));
}

/**
 * The action the rules put first, short enough for the board's line: "Ask the dock about today's 117 packs.", "Chase
 * the supplier about the late 440 packs.", or the option's own sentence where it names no shipment ("Hold the blocked
 * orders until the next day's review."). Given exactly where the shortage view says what to do first (the same option,
 * from `leadOf`), else null.
 */
export function boardAction(detail: ShortageDetail, withPart = false): string | null {
  if (actionSentence(detail) === null) return null;
  const lead = leadOf(detail);
  if (!lead) return null;
  if (lead.option.optionId === 'hold_review' || !lead.ship) return lead.option.sentence;
  const shipment = shipmentName(detail, lead.ship);
  // With its ingredient where the line opens on the act and no sentence after it names the ingredient.
  const name = withPart ? B.shipmentOf(shipment, shortPartName(detail.shortage.partName, false)) : shipment;
  return lead.option.optionId === 'chase_supplier' ? B.chaseSupplierAbout(name) : B.askDockAbout(name);
}

/**
 * The short sentence after the act, where the shipment the act names makes every order due now that the shortage
 * blocks ready and makes none of the orders due now short: "They clear all 3 orders due now.". Null elsewhere (the
 * option names no shipment, nothing is due now, the shipment frees fewer of them, or the answer does not say), so the
 * line then says which orders are blocked instead.
 */
export function clearsDueNowOf(detail: ShortageDetail): string | null {
  if (boardAction(detail) === null) return null;
  const lead = leadOf(detail);
  const ship = lead?.ship;
  if (!lead || !ship || lead.option.optionId === 'hold_review') return null;
  const b = detail.shortage.figures.blockedOrders;
  const due = b.overdue + b.today;
  const freed = gainedDueNowOf(ship);
  if (!ship.whatItFrees.computed || due <= 0 || freed === null || freed < due) return null;
  if (lostDueNowOf(ship) !== 0) return null;
  return B.clearsDueNow(quantityNumber(detail, ship) === 1, due);
}

/**
 * Whether the shortage's answer is older than the line it would complete: the line's issue awaits a decision (or is
 * another issue) while the answer still holds it in another state, as one read while the issue was raised, analysed or
 * failed, before the list, read again on its own, moved on.
 */
export function answerBehind(listed: Shortage, detail: ShortageDetail): boolean {
  const was = detail.shortage.decisionIssue;
  const now = listed.decisionIssue;
  if (!was || !now) return false;
  if (was.decisionIssueId !== now.decisionIssueId) return true;
  return now.state === 'awaiting_decision' && was.state !== 'awaiting_decision';
}

/**
 * The tail the board's line takes in place of "Decision needed.": the action, from the shortage's answer; undefined
 * while that answer is on its way (or is being read again because it is older than the line); null where it gives no
 * action or could not be read, so the line keeps its own words.
 */
export function actionFor(
  listed: Shortage,
  answer: { data?: ShortageDetail; failed: boolean },
): string | null | undefined {
  const detail = answer.data;
  if (!detail) return answer.failed ? null : undefined;
  if (detail.shortage.episodeId !== listed.episodeId) return null;
  if (answerBehind(listed, detail)) return answer.failed ? null : undefined;
  return boardAction(detail);
}

/**
 * The board's line with the action in place of "Decision needed." (or, for a shortage that blocks no order due now, of
 * "Decide when you are ready."): only where the line ends with it. While the action is on its way the line ends
 * "Reading the recommended action...", so the tail never shows to be written over and the line keeps about the length
 * it will have (on a phone, the lines it takes) until the action comes; with no action the line is as it was.
 */
export function lineWithAction(line: string, action: string | null | undefined): string {
  const tail = [` ${W.DECISION_NEEDED}`, ` ${W.BOARD_DECIDE_LATER}`].find((t) => line.endsWith(t));
  if (action === null || !tail) return line;
  const first = line.slice(0, -tail.length);
  return `${first} ${action === undefined ? B.READING_ACTION : action}`;
}

/**
 * The board's line in its two pieces: the first sentence, which counts the orders the shortage blocks, and the rest
 * (the action, the decision, or the state's own short words), drawn apart. Where the line has no such first sentence
 * (a resolved shortage, "Planning again."), all of it is the first piece.
 */
export function lineParts(line: string): { first: string; rest: string } {
  const end = line.indexOf(' blocked. ');
  if (end < 0) return { first: line, rest: '' };
  const cut = end + ' blocked.'.length;
  return { first: line.slice(0, cut), rest: line.slice(cut + 1) };
}

/**
 * The first sentence with the orders it counts named: "Candy canes short: 3 orders due now blocked." for the shorter
 * "Candy canes short: 3 due now blocked.". Any other first sentence is kept as it is.
 */
export function withOrdersNamed(
  first: string,
  listed: Pick<Shortage, 'partName'> & { figures: { blockedOrders: { overdue: number; today: number } } },
): string {
  const name = shortPartName(listed.partName, true);
  const due = listed.figures.blockedOrders.overdue + listed.figures.blockedOrders.today;
  return due > 0 && first === `${name} short: ${count(due)} due now blocked.`
    ? B.dueNowBlocked(name, due)
    : first;
}

/** A signed figure: "+56", "-3", "0". */
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

/** A shipment's effect worked out, or null. */
function effectOf(ship: InboundView | null | undefined): { gained: number; lost: number } | null {
  const e = ship?.whatItFrees;
  if (!e || !e.computed || e.ordersGained === null || e.ordersLost === null) return null;
  return { gained: e.ordersGained, lost: e.ordersLost };
}

/** A delivery as the grey line names it, by its quantity alone: "today's 117", "late 440", "60 expected Mon 14 Dec". */
function deliveryName(detail: ShortageDetail, ship: InboundView): string {
  const n = count(
    ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((t, l) => t + l.quantity, 0),
  );
  const planningDate = detail.context.planningDate;
  if (ship.pastCommitted) return B.lateCount(n);
  if (dateOf(ship.eta) === planningDate) return B.todaysCount(n);
  return B.expectedCount(n, sentenceDate(ship.eta, planningDate));
}

/** One delivery in the grey line: its name, then gained, lost and net together: "today's 117: +56 ready, none lost, net +56". */
function deliveryWords(name: string, e: { gained: number; lost: number }): string {
  return `${name}: ${B.deliveryEffect(signed(e.gained), e.lost, signed(e.gained - e.lost))}`;
}

/** The first letter of a sentence in capitals. */
const upperFirst = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

/**
 * The first delivery of the grey line, as one sentence: said to be the rules' recommendation (or the decision in force)
 * where it is the delivery the board leads with and the line above already names that action ("Recommended, today's
 * 117: ..."); otherwise by its own name ("Today's 117: ...", "Late 440: ...").
 */
function firstDelivery(
  detail: ShortageDetail,
  ship: InboundView,
  e: { gained: number; lost: number },
  actionNamed: boolean,
): string {
  const words = deliveryWords(deliveryName(detail, ship), e);
  const lead = leadOf(detail);
  const isLead = !!lead?.ship && lead.ship.shipmentId === ship.shipmentId;
  if (isLead && (lead.decided || actionNamed))
    return `${lead.decided ? B.YOUR_DECISION : B.RECOMMENDED}, ${words}.`;
  return `${upperFirst(words)}.`;
}

/**
 * The grey line under the shortage on the board where two of its deliveries have their effect worked out: the one the
 * board leads with (the rules' pick, or the decision in force), then the late shipment, each with gained, lost and net.
 * `actionNamed`: whether the board's line above names the action, so the first may be called the recommendation. Null
 * where there are not two such deliveries; the line then gives one (`oneDelivery`).
 */
export function twoDeliveries(detail: ShortageDetail, actionNamed = false): string | null {
  const lead = leadOf(detail);
  const pick = lead?.ship ?? null;
  const late = firstLateShipment(detail);
  if (!lead || !pick || !late || pick.shipmentId === late.shipmentId) return null;
  const a = effectOf(pick);
  const b = effectOf(late);
  if (!a || !b) return null;
  return `${firstDelivery(detail, pick, a, actionNamed)} ${upperFirst(deliveryWords(deliveryName(detail, late), b))}.`;
}

/**
 * The grey line's words for the delivery the board leads with alone, in the same form, where both would not fit on one
 * line. Null where its effect was not worked out.
 */
export function leadAlone(detail: ShortageDetail, actionNamed = false): string | null {
  const ship = leadOf(detail)?.ship;
  const e = effectOf(ship);
  if (!ship || !e) return null;
  return firstDelivery(detail, ship, e, actionNamed);
}

/**
 * The grey line where one delivery is weighed: the shipment the shortage view weighs first (the first past its
 * promised date, else the first expected), in the same form as two: "Late 440: +104 ready, 9 lost, net +95." Null
 * where no shipment of the ingredient is expected or its effect was not worked out.
 */
export function oneDelivery(detail: ShortageDetail, actionNamed = false): string | null {
  const ship = firstLateShipment(detail);
  const e = effectOf(ship);
  if (!ship || !e) return null;
  return firstDelivery(detail, ship, e, actionNamed);
}

/** A piece of the grey line: its words, and whether they are its cost (drawn heavier, in the short state's colour). */
export type LinePiece = { text: string; lost?: boolean };
/** The grey line's words as one string. */
export const lineText = (pieces: LinePiece[]) => pieces.map((p) => p.text).join('');

/** A shipment's quantity of the short ingredient. */
const quantityNumber = (detail: ShortageDetail, ship: InboundView) =>
  ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((t, l) => t + l.quantity, 0);

/**
 * A delivery as a sentence of the plain grey line opens: "Today's 117 packs", "The late 440", "The 260 expected Sat 12
 * Dec"; with the short ingredient's unit where `units` is set.
 */
function plainName(detail: ShortageDetail, ship: InboundView, units: boolean): string {
  const what = units ? quantityOf(detail, ship) : count(quantityNumber(detail, ship));
  const planningDate = detail.context.planningDate;
  if (ship.pastCommitted) return B.lateDelivery(what);
  if (dateOf(ship.eta) === planningDate) return B.todaysDelivery(what);
  return B.expectedDelivery(what, sentenceDate(ship.eta, planningDate));
}

/**
 * One delivery as a sentence: "Today's 117 packs free 56 orders, none lost." or "The late 440 free 104, but lose 9 ready
 * orders.". `short`: the shorter words, "lose 9 ready", for where the longer would wrap. `units`: the unit after the
 * quantity; `noun`: "orders" after what it frees.
 */
function plainSentence(
  detail: ShortageDetail,
  ship: InboundView,
  e: { gained: number; lost: number },
  o: { units: boolean; noun: boolean; short: boolean },
): LinePiece[] {
  const head = `${plainName(detail, ship, o.units)} ${B.frees(quantityNumber(detail, ship), e.gained, o.noun)}, `;
  if (e.lost === 0) return [{ text: `${head}${B.NONE_LOST}.` }];
  // The cost from its verb on, drawn apart: "but " stays with the sentence, "lose 9 ready orders" is the cost.
  const verb = o.short ? B.LOSE : B.BUT_LOSE;
  const cut = verb.lastIndexOf(B.LOSE);
  return [
    { text: `${head}${verb.slice(0, cut)}` },
    { text: `${B.LOSE}${o.short ? B.readyLostShort(e.lost) : B.readyOrdersLost(e.lost)}`, lost: true },
    { text: '.' },
  ];
}

/**
 * The grey line in words, every form of it, longest first: where two deliveries have their effect worked out, the one
 * the board leads with (the rules' pick, or the decision in force) and then the late shipment, "Today's 117 packs free
 * 56 orders, none lost. The late 440 free 104, but lose 9 ready orders.", then the same in fewer words; where one, the
 * shipment the view weighs first in the same two forms (`both` false). The board shows the first form that keeps to one
 * line. No forms where no delivery's effect was worked out.
 */
export function plainForms(detail: ShortageDetail): { both: boolean; forms: LinePiece[][] } {
  const lead = leadOf(detail);
  const pick = lead?.ship ?? null;
  const late = firstLateShipment(detail);
  const a = effectOf(pick);
  const b = effectOf(late);
  if (pick && late && a && b && pick.shipmentId !== late.shipmentId) {
    const two = (short: boolean) => [
      ...plainSentence(detail, pick, a, { units: !short, noun: true, short }),
      { text: ' ' },
      ...plainSentence(detail, late, b, { units: false, noun: false, short }),
    ];
    return { both: true, forms: [two(false), two(true)] };
  }
  if (!late || !b) return { both: false, forms: [] };
  // After a receipt of the ingredient the line names it first, so the late shipment's figures read as on top of it.
  const received = receivedForms(
    detail,
    (units) => plainName(detail, late, units),
    quantityNumber(detail, late),
    b,
  );
  if (received) return { both: false, forms: received };
  return {
    both: false,
    forms: [
      plainSentence(detail, late, b, { units: true, noun: true, short: false }),
      plainSentence(detail, late, b, { units: false, noun: true, short: true }),
    ],
  };
}

const DAY_NAMES = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/** A date's day of the week in full: "Friday" for 2026-12-11. */
export function dayName(date: string): string {
  const [y, m, d] = dateOf(date).split('-').map(Number);
  return DAY_NAMES[new Date(Date.UTC(y, m - 1, d)).getUTCDay()];
}
