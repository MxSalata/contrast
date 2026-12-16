// A shipment's status on the planning date, in the table's badge and inside a sentence.
import { dateOf, daysBetween } from '@/api/format';
import type { InboundView } from '@/api/types';
import * as W from '@/api/words';

/**
 * The status of an undelivered shipment on the planning date, by its promised date and its expected date: one promised
 * for the planning date is due today, and one expected after its promised date says so.
 */
export function inboundStatus(s: InboundView, planningDate: string): { text: string; color: string } {
  if (s.pastCommitted) return { text: W.INBOUND_STATUS.pastCommitted, color: 'red' };
  // Promised for the planning date: due today, whatever date it was expected.
  const later = dateOf(s.eta) > dateOf(s.committed);
  if (dateOf(s.committed) === planningDate)
    return later
      ? { text: W.withExpectedLater(W.INBOUND_STATUS.dueToday), color: 'yellow' }
      : { text: W.INBOUND_STATUS.dueToday, color: 'blue' };
  if (s.pastEta) return { text: W.INBOUND_STATUS.pastEta, color: 'yellow' };
  if (dateOf(s.eta) === planningDate) return { text: W.INBOUND_STATUS.expectedToday, color: 'blue' };
  return later
    ? { text: W.withExpectedLater(W.INBOUND_STATUS.notYetDue), color: 'gray' }
    : { text: W.INBOUND_STATUS.notYetDue, color: 'gray' };
}

/**
 * The other shipments the block counts beside the one the rules ask about: those promised or expected on or before the
 * planning date (due by today, past their promised date, or past their expected date), read from each shipment's
 * promised date (`committed`) and expected date (`eta`).
 */
export function dueOrExpectedToday(
  list: InboundView[],
  asked: InboundView | null,
  planningDate: string,
): InboundView[] {
  return list.filter(
    (s) =>
      s.shipmentId !== asked?.shipmentId &&
      (dateOf(s.committed) <= planningDate || dateOf(s.eta) <= planningDate),
  );
}

/**
 * A shipment's own effect in the table's last column, from the answer's effect of that shipment alone; empty where
 * the answer does not carry it.
 */
export function receivedAlone(s: InboundView): string {
  const e = s.whatItFrees;
  return e.computed && e.ordersGained !== null && e.ordersLost !== null
    ? W.receivedAloneCell(e.ordersGained, e.ordersLost)
    : '';
}

/** The lowest and highest of a figure over the shipments, or null when one of them does not give it. */
export function rangeOf(
  list: InboundView[],
  figure: (s: InboundView) => number | null,
): [number, number] | null {
  const values = list.map((s) => (s.whatItFrees.computed ? figure(s) : null));
  if (values.length === 0 || values.some((v) => v === null)) return null;
  const n = values as number[];
  return [Math.min(...n), Math.max(...n)];
}

/**
 * The status inside a sentence: how many days late a shipment past its promised date is, from the planning date and
 * its promised date, else its status on the planning date.
 */
export function inboundStatusInSentence(s: InboundView, planningDate: string): string {
  const late = daysBetween(s.committed, planningDate);
  if (s.pastCommitted && late > 0) return W.daysLate(late);
  const text = inboundStatus(s, planningDate).text;
  return text.charAt(0).toLowerCase() + text.slice(1);
}

/** How many of the orders due now a shipment frees, where the answer gives it; null where it does not. */
export const gainedDueNowOf = (s: InboundView): number | null =>
  (s.whatItFrees as { gainedDueNow?: number | null }).gainedDueNow ?? null;

/**
 * How many of the orders due now a shipment would make short: none where it makes no order short, else those due now in
 * the list of the orders it costs while that list is whole; null where the answer does not say.
 */
export function lostDueNowOf(s: InboundView): number | null {
  const e = s.whatItFrees;
  if (e.ordersLost === 0) return 0;
  if (!e.lostOrders || e.lostOrders.more > 0) return null;
  return e.lostOrders.orders.filter((o) => o.dueGroup === 'overdue' || o.dueGroup === 'today').length;
}

/**
 * The shipment a first-time reader should record when its packs come in: of those whose effect is worked out, the one
 * that makes the most orders ready while no ready order becomes short (the earliest expected among equals); none when
 * every shipment makes some ready order short.
 */
export function suggestedShipment(list: InboundView[]): InboundView | null {
  const free = list.filter(
    (s) => s.whatItFrees.computed && s.whatItFrees.ordersLost === 0 && (s.whatItFrees.ordersGained ?? 0) > 0,
  );
  free.sort(
    (a, b) =>
      (b.whatItFrees.ordersGained ?? 0) - (a.whatItFrees.ordersGained ?? 0) || a.eta.localeCompare(b.eta),
  );
  return free[0] ?? null;
}
