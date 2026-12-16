// The words of the shortage view's frame: the line of jumps at its top, the title in the state that asks for a decision,
// the advice under it, the option cards' dates and record, and the four headings that keep the rest one press away.
// Every figure, name and date comes from the answer; nothing here is a figure of its own.
import { count, shortPartName } from '@/api/format';
import type { OptionId } from '@/api/types';
import * as W from '@/api/words';

/** "Prairie Crunch Snacks'", "Main Street Market's". */
const possessive = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/** A signed figure: "+56", "-3", "0". */
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

/** The first letter made upper case, for a phrase that starts a sentence: "the late 440" becomes "The late 440". */
const upperFirst = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

/** The jump to the packs control, in the line at the view's top. */
export const JUMP_PACKS = 'How many packs';

/** The jump to the table of undelivered shipments, with their count: "Shipments (11)". */
export const jumpShipments = (n: number) => `Shipments (${count(n)})`;

/** The name of the line of jumps, for a reader of words. */
export const JUMPS_NAME = 'On this view';

/** The four headings under the choice, each closed until pressed. */
export const FOLD_STOCK = 'Stock on hand and incoming deliveries';
export const foldShipments = (partName: string, n: number) =>
  `Every undelivered shipment of ${shortPartName(partName, false)} (${count(n)})`;
export const FOLD_FIGURES = 'The shortage in figures';
export const FOLD_RANKED = 'How the options were ranked';

/**
 * The view's title while the shortage waits for a decision, with the state line joined to it: "Candy canes: short. 3
 * orders due now blocked." The options and the Decide button under it ask for the decision.
 */
export const titleShort = (partName: string) => `${W.shortHeading(partName)}.`;
export const dueNowBlocked = (dueNow: number) =>
  `${count(dueNow)} ${dueNow === 1 ? 'order' : 'orders'} due now blocked.`;
export const titleWithState = (partName: string, dueNow: number) =>
  `${titleShort(partName)} ${dueNowBlocked(dueNow)}`;

/** The shipment the advice names, as the answer gives it. */
export interface AdviceShipment {
  supplierName: string;
  /** Its quantity of the short ingredient with the unit: "117 packs of candy canes". */
  what: string;
  /** Whether that quantity is a single unit, so the question says "has". */
  single: boolean;
  /** Its status on the planning date, inside a sentence: "expected today", "2 days late". */
  status: string;
}

/**
 * The advice's first line, a question: "Ask the dock first: have Prairie Crunch Snacks' 117 packs of candy canes,
 * expected today, arrived?" For chasing a supplier: "Ask Cocoa Ridge Chocolatiers first: when will their 440 packs of
 * candy canes, 2 days late, arrive?" An option that names no shipment is said in its own sentence.
 */
export function adviceQuestion(a: {
  optionId: OptionId;
  sentence: string;
  shipment: AdviceShipment | null;
}): string {
  const s = a.shipment;
  if (!s || a.optionId === 'hold_review') return a.sentence;
  if (a.optionId === 'chase_supplier')
    return `Ask ${s.supplierName} first: when will their ${s.what}, ${s.status}, arrive?`;
  return `Ask the dock first: ${s.single ? 'has' : 'have'} ${possessive(s.supplierName)} ${s.what}, ${s.status}, arrived?`;
}

/** The orders due now a shipment frees, as the advice says them: "all 3 orders due now", "2 of the 3 orders due now". */
function dueNowFreed(freed: number, dueNow: number): string {
  if (freed >= dueNow) return dueNow === 1 ? 'the order due now' : `all ${count(dueNow)} orders due now`;
  return `${count(freed)} of the ${count(dueNow)} ${dueNow === 1 ? 'order' : 'orders'} due now`;
}

/**
 * The advice's second line, where another shipment would make more orders ready in all: "They free all 3 orders due now
 * with none lost. The late 440 free more overall (net +95) but lose 9 ready orders."
 */
export function adviceAim(a: {
  /** Whether the advised shipment is a single unit, so the sentence says "It frees". */
  single: boolean;
  freed: number;
  dueNow: number;
  /** The other shipment as the packs control's link names it: "the late 440", "today's 440". */
  other: string;
  otherNet: number;
  otherLost: number;
}): string {
  const lost = `${count(a.otherLost)} ready ${a.otherLost === 1 ? 'order' : 'orders'}`;
  return (
    `${a.single ? 'It frees' : 'They free'} ${dueNowFreed(a.freed, a.dueNow)} with none lost. ` +
    `${upperFirst(a.other)} free more overall (net ${signed(a.otherNet)}) but lose ${lost}.`
  );
}

/**
 * The advice's second line where no other shipment frees more and the advised one loses no ready order: "They free all
 * 3 orders due now and 53 later ones, with none lost." Without later ones: "They free all 3 orders due now, with none
 * lost."
 */
export function adviceAlone(a: { single: boolean; freed: number; dueNow: number; later: number }): string {
  const later = a.later > 0 ? ` and ${count(a.later)} later ${a.later === 1 ? 'one' : 'ones'}` : '';
  return `${a.single ? 'It frees' : 'They free'} ${dueNowFreed(a.freed, a.dueNow)}${later}, with none lost.`;
}

/**
 * Above the tiles of the shipment the view leads with: "If today's 117 packs are received (recommended by the rules)";
 * once decided, "(your decision)". `name` is the shipment as the packs control names it ("today's 117", "the late 440").
 */
export const leadCaption = (a: { name: string; units: string; single: boolean; decided: boolean }) =>
  `If ${a.name} ${a.units} ${a.single ? 'is' : 'are'} received (${a.decided ? 'your decision' : 'recommended by the rules'})`;

/** An option card's eyebrow, in the row of its letter: why it stands where it does. */
export const EYEBROW_HOLD = 'Changes nothing today';

/**
 * An option card's quiet line under its title, the shipment's dates: "Expected today · promised Sun 13 Dec" where the
 * expected day differs from the promised one, "Promised Sun 13 Dec" where they agree or nothing is expected; for a
 * shipment past its promised date, how late it is, with the supplier's on-time share where the answer gives it: "2 days
 * late · 67% on time".
 */
export function optionDates(a: {
  /** "today", "Sat 12 Dec", or null where nothing is expected. */
  expected: string | null;
  promised: string;
  /** Days past the promised date, or 0. */
  late: number;
  /** The supplier's share of shipments on time by the date promised, rounded, or null. */
  onTime: number | null;
}): string {
  if (a.late > 0) {
    const share = a.onTime === null ? '' : ` · ${count(a.onTime)}% on time`;
    return `${W.daysLate(a.late)}${share}`.replace(/^./, (c) => c.toUpperCase());
  }
  if (a.expected === null || a.expected === a.promised) return `Promised ${a.promised}`;
  return `Expected ${a.expected} · promised ${a.promised}`;
}

/**
 * Under the shipments' table, beside the supplier's rows: the record the chase card once carried. "Cocoa Ridge
 * Chocolatiers' record: 185 of 276 on time by the date promised (67.0%), 247 of 276 by the date we asked (89.5%)."
 */
export const supplierRecord = (
  supplierName: string,
  r: {
    committed: { numerator: number; denominator: number; text: string };
    requested: { numerator: number; denominator: number; text: string };
  },
) => W.supplierRecordLine(r).replace(/^Their record:/, `${possessive(supplierName)} record:`);
