// The words of the shortage view once an act of the reader's has settled: after a decision, and after a receipt that
// leaves the shortage only for later orders. The identifiers behind them are named here too, as "Details" shows them.
import { actionTime, clockTime, count, shortPartName } from '@/api/format';
import type { OptionId } from '@/api/types';
import { ACTION_TIME_TITLE } from '@/api/words';

/**
 * Under the decision's own sentence, in place of the product's issue id: that the decision is kept, and what it does
 * not change: a decision frees no order by itself. "Your decision is saved. The 120 blocked orders stay short at
 * least until packs are recorded."
 */
export function decisionSaved(blocked: number): string {
  if (blocked <= 0) return 'Your decision is saved.';
  const these = blocked === 1 ? 'The blocked order stays' : `The ${count(blocked)} blocked orders stay`;
  return `Your decision is saved. ${these} short at least until packs are recorded.`;
}

/**
 * After the decision's other lines: what asks for the next one. "Still short." is not said again here: the line under the
 * decision says the blocked orders stay short.
 */
export const NEXT_DECISION =
  "A new decision is asked for after a receipt, the next day's review or a change in the evidence.";

/** The Decided line's explanation: what its time is, then what asks for the next decision. */
export const decidedHint = `${ACTION_TIME_TITLE} ${NEXT_DECISION}`;

/** The one line after a decision starts with the act it leaves to the reader, set in bold: "Next: ask the dock yourself." */
export function nextAct(optionId: OptionId): string {
  if (optionId === 'ask_dock') return 'Next: ask the dock yourself.';
  if (optionId === 'chase_supplier') return 'Next: ask the supplier yourself.';
  return 'Next: review again tomorrow.';
}

/** The same line's second sentence, in regular weight: what the decision did not do. */
export const NOTHING_SENT_OR_RELEASED = 'The decision sent no message and released no order.';

/**
 * The solid button after a decision about a shipment, which brings that shipment's row into view to record it: the
 * shipment as the packs control names it ("today's 117", "the late 440", "Northpole Candy's 117") and its unit, "Record
 * receipt of today's 117 packs"; one pack is "1 pack".
 */
export function recordReceiptOf(name: string, units: string, quantity: number): string {
  const unit = quantity === 1 && units === 'packs' ? 'pack' : units;
  return `Record receipt of ${name} ${unit}`.trimEnd();
}

/**
 * Where the dock and the chase cards name the same shipment (after a receipt the late one is the only one left), each
 * card's quiet line says what its act is instead of repeating the dates. The dock card: the shipment's dates, then why
 * the dock comes first, "2 days late: may already be at the dock".
 */
export const sameShipmentDock = (dates: string) => `${dates}: may already be at the dock`;

/** The chase card, with the supplier's on-time share where the answer gives it: "If not at the dock: ask for a date · 67% on time". */
export const sameShipmentSupplier = (onTime: number | null) =>
  `If not at the dock: ask for a date${onTime === null ? '' : ` · ${count(onTime)}% on time`}`;

/**
 * The state line of a shortage that a receipt recorded here has resolved for the orders due now, while later orders
 * still wait: "Candy canes: still short for 193 later orders."
 */
export const stillShortLater = (partName: string, later: number) =>
  `${shortPartName(partName, true)}: still short for ${count(later)} later ${later === 1 ? 'order' : 'orders'}.`;

/** The lines "Details" holds: each identifier with what it names. */
export const issueDetail = (uid: string) => `Issue ${uid}, closed in Supply Chain Orchestrator`;
export const receiptDetail = (receiptId: string) => `Receipt: ${receiptId}`;
export const planDetail = (planId: string) => `Plan: ${planId}`;
export const releaseDetail = (releaseId: string) => `Release: ${releaseId}`;

/**
 * The answer's own sentence for a decision ("Decided 20:25: ask the dock about ..."), with the zone's short name after
 * its time, as every other time on the page: "Decided 20:25 EST: ask the dock about ...". The time is put in only where
 * the sentence starts with the decision's own time in the warehouse's clock; any other sentence is left as it is.
 */
export function zonedDecided(sentence: string, decidedAt: string, timeZone: string): string {
  const bare = `Decided ${clockTime(decidedAt, timeZone)}`;
  return sentence.startsWith(`${bare}:`) || sentence.startsWith(`${bare},`)
    ? `Decided ${actionTime(decidedAt, timeZone)}${sentence.slice(bare.length)}`
    : sentence;
}
