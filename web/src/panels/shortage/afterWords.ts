// The words of the shortage view once an act of the reader's has settled: after a decision, and after a receipt that
// leaves the shortage only for later orders. The identifiers behind them are named here too, as "Details" shows them.
import { actionTime, clockTime, count, shortPartName, unitsName } from '@/api/format';
import type { OptionId } from '@/api/types';
import { ACTION_TIME_TITLE } from '@/api/words';

/**
 * Under the decision's own sentence, in place of the product's issue id: that the decision is kept, and what it does
 * not change: a decision frees no order by itself. The orders due now come first, as the board counts them, then the
 * orders that wait for the part on all dates, which the shortage in figures counts as "All": "Your decision is saved.
 * The 3 orders due now stay short at least until packs are recorded (249 orders wait for candy canes on all dates)."
 * With none due now, the orders due later.
 */
export function decisionSaved(
  blocked: { overdue: number; today: number; total: number },
  partName: string,
): string {
  const saved = 'Your decision is saved.';
  if (blocked.total <= 0) return saved;
  const due = blocked.overdue + blocked.today;
  const until = 'short at least until packs are recorded';
  if (due <= 0) {
    const later =
      blocked.total === 1 ? 'The order due later stays' : `The ${count(blocked.total)} orders due later stay`;
    return `${saved} ${later} ${until}.`;
  }
  const now = due === 1 ? 'The order due now stays' : `The ${count(due)} orders due now stay`;
  const all =
    blocked.total > due
      ? ` (${count(blocked.total)} orders wait for ${shortPartName(partName, false)} on all dates)`
      : '';
  return `${saved} ${now} ${until}${all}.`;
}

/**
 * After the decision's other lines: what asks for the next one. "Still short." is not said again here: the line under the
 * decision says the orders due now stay short.
 */
export const NEXT_DECISION =
  "A new decision is asked for after a receipt, the next day's review or a change in the evidence.";

/** The Decided line's explanation: what its time is, then what asks for the next decision. */
export const decidedHint = `${ACTION_TIME_TITLE} ${NEXT_DECISION}`;

/** The next step's solid button: the receipt of a shipment, or today's release on the board. */
export type NextStepKind = 'record-receipt' | 'review-release';

/**
 * The one line after a decision starts with the act it leaves to the reader, set in bold, and names the act of the
 * solid button under it as well, so the sentence and the button agree: "Next: ask the dock yourself, then record the
 * receipt when the shipment is in." Where the button is today's release: "Next: ask the dock yourself, and review
 * today's release."
 */
export function nextAct(optionId: OptionId, step: NextStepKind): string {
  const receipt = step === 'record-receipt';
  if (optionId === 'ask_dock')
    return receipt
      ? 'Next: ask the dock yourself, then record the receipt when the shipment is in.'
      : "Next: ask the dock yourself, and review today's release.";
  if (optionId === 'chase_supplier')
    return receipt
      ? 'Next: ask the supplier yourself, then record the receipt when the shipment is in.'
      : "Next: ask the supplier yourself, and review today's release.";
  return receipt
    ? 'Next: record the receipt when the shipment is in, and look at this shortage again tomorrow.'
    : "Next: review today's release, and look at this shortage again tomorrow.";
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

/**
 * After "Ask the dock" is decided, the second way forward for the answer no: the button beside the dock's message, and
 * what it opens, three things to do now, each from the page's own answers. Opening it records nothing.
 */
export const NOT_HERE_YET = 'Not here yet';
export const NOT_HERE_HEADING = 'If the dock says the shipment is not here yet';
export const NOT_HERE_INTRO =
  'What you can do now. Opening this recorded nothing, and Contrast contacts nobody.';
export const NOT_HERE_RELEASE = 'Release the orders that are ready: they do not wait for this shipment.';
/** The supplier's line, naming the shipment as the packs control does: "Ask Cocoa Ridge Chocolatiers about the late 440 packs: when they come, and how many would help now." */
export const notHereSupplier = (supplierName: string, shipment: string) =>
  `Ask ${supplierName} about ${shipment}: when they come, and how many would help now.`;
/**
 * The shipment as the supplier's line names it: the packs control's words ("the late 440", "today's 117"), but "the 280"
 * where those words begin with the supplier's own name, which the line already says.
 */
export function askedShipment(shown: string, supplierName: string): string {
  const own = [`${supplierName}' `, `${supplierName}'s `].find((prefix) => shown.startsWith(prefix));
  return own ? `the ${shown.slice(own.length)}` : shown;
}
export const NOT_HERE_SERVICE = 'Tell customer service which orders due now stay short.';
export const COPY_FOR_SERVICE = 'Copy a note for customer service';
/** The name of the field that shows the note after the press. */
export const NOTE_LABEL = 'The note';

/** A list in words: "A", "A and B", "A, B and C". */
const listed = (items: string[]) =>
  items.length <= 1 ? (items[0] ?? '') : `${items.slice(0, -1).join(', ')} and ${items[items.length - 1]}`;

/**
 * The supplier message's sentence from the packs answer of that shipment: the fewest packs that free the most orders due
 * now any quantity frees, and the last quantity before a ready order becomes short (all of them where none ever does).
 * "If part of it can come sooner: 8 packs would clear our 3 orders due now, and up to 119 packs no order that is ready
 * now becomes short." Empty where the answer frees no order due now.
 */
export function supplierPacksLine(p: {
  dueQuantity: number | null;
  freed: number;
  dueNow: number;
  lastSafe: number;
  full: number;
}): string {
  if (p.dueQuantity === null || p.freed <= 0 || p.dueNow <= 0) return '';
  const packs = (n: number) => `${count(n)} ${n === 1 ? 'pack' : 'packs'}`;
  const orders =
    p.freed >= p.dueNow
      ? p.dueNow === 1
        ? 'clear our order due now'
        : `clear our ${count(p.dueNow)} orders due now`
      : `free ${count(p.freed)} of our ${count(p.dueNow)} orders due now`;
  // Where the first pack already makes a ready order short, the sentence ends at the orders.
  const safe =
    p.lastSafe >= p.full
      ? `, and all ${count(p.full)} leave every order that is ready now ready`
      : p.lastSafe >= 1
        ? `, and up to ${packs(p.lastSafe)} no order that is ready now becomes short`
        : '';
  return `If part of it can come sooner: ${packs(p.dueQuantity)} would ${orders}${safe}.`;
}

/**
 * The note for customer service: the orders due now that stay short, each by store and queue place, in queue order,
 * with how many more there are where the answer lists some of them. "3 orders due now are short of candy canes and
 * cannot be packed until more arrive: Main Street Market (queue 92), Lakeview Supermarket (queue 93) and Riverbend
 * Pharmacy (queue 95). The packs we expected have not arrived yet." Empty where no order due now is short.
 */
export function serviceNote(
  partName: string,
  dueNow: number,
  orders: { customerName: string; position: number }[],
): string {
  if (dueNow <= 0 || orders.length === 0) return '';
  const names = [...orders]
    .sort((a, b) => a.position - b.position)
    .map((o) => `${o.customerName} (queue ${count(o.position)})`);
  const more = dueNow - orders.length;
  const list = more > 0 ? `${names.join(', ')} and ${count(more)} more` : listed(names);
  const head = dueNow === 1 ? '1 order due now is short' : `${count(dueNow)} orders due now are short`;
  return `${head} of ${shortPartName(partName, false)} and cannot be packed until more arrive: ${list}. The ${unitsName(partName) || 'units'} we expected have not arrived yet.`;
}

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
