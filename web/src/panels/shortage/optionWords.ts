// The words of the option cards' two fixed lines, "Gains:" and "Costs:", so that the options compare at a glance: each
// card says in the same two places what choosing it would gain and what it would cost. Every figure comes from the
// answer (the option's own effect, the shortage's blocked orders); nothing here is a figure of its own.
import { count } from '@/api/format';
import type { LostPart } from '@/api/types';
import * as W from '@/api/words';

export const GAINS = 'Gains:';
export const COSTS = 'Costs:';

/** A signed figure: "+56", "-3", "0". "net" and its figure stay on one line (a space that does not break). */
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

const orders = (n: number) => `${count(n)} ${n === 1 ? 'order' : 'orders'}`;

/** What receiving the shipment an option names would change, as the answer gives it on the option. */
export interface CardEffect {
  ordersGained: number;
  ordersLost: number;
  netOrders: number;
  /** Of the orders gained, those due now; null where the answer does not say. */
  gainedDueNow: number | null;
  lostByPart: LostPart[] | null;
}

/** The two lines of one card, each the words after its label. */
export interface CardLines {
  gains: string;
  costs: string;
}

/**
 * The orders due now among the gains: "the 3 due now among them", "1 of the 3 due now among them"; nothing where the
 * answer does not say, none is due now or it frees none of them. The answer counts the orders due now it frees across
 * the whole board, and the card sets them against this shortage's own; the two agree when the orders due now that the
 * shipment frees are this shortage's, as they are on the contest's data.
 */
function dueNowAmong(gainedDueNow: number | null, dueNow: number): string {
  if (gainedDueNow === null || gainedDueNow <= 0 || dueNow <= 0) return '';
  if (gainedDueNow >= dueNow)
    return dueNow === 1 ? ', the order due now among them' : `, the ${count(dueNow)} due now among them`;
  return `, ${count(gainedDueNow)} of the ${count(dueNow)} due now among them`;
}

/** The orders due now that stay blocked: "3 orders due now stay blocked", "1 order due now stays blocked". */
const dueNowBlocked = (n: number) => `${orders(n)} due now ${n === 1 ? 'stays' : 'stay'} blocked`;

/**
 * An option that names a shipment whose effect the answer gives: what receiving it would gain, with the orders due now
 * among them and the net beside it, and what it would cost, the ready orders it makes short and of what. "Gains: if
 * received, 104 more orders ready, the 3 due now among them (net +95)." and "Costs: 9 ready orders short of
 * gingerbread cookies." A shipment that leaves some of the orders due now blocked says so in its costs.
 */
export function effectLines(e: CardEffect, dueNow: number): CardLines {
  const ready =
    e.ordersGained === 0
      ? 'no more orders ready'
      : `${count(e.ordersGained)} more ${e.ordersGained === 1 ? 'order' : 'orders'} ready`;
  const gains = `if received, ${ready}${dueNowAmong(e.gainedDueNow, dueNow)} (net\u00a0${signed(e.netOrders)}).`;
  const lost =
    e.ordersLost === 0
      ? 'none'
      : `${count(e.ordersLost)} ready ${e.ordersLost === 1 ? 'order' : 'orders'} short${W.shortOf(e.lostByPart)}`;
  const left =
    e.gainedDueNow !== null && dueNow > e.gainedDueNow ? dueNowBlocked(dueNow - e.gainedDueNow) : '';
  return { gains, costs: `${lost}${left ? `; ${left}` : ''}.` };
}

/**
 * An option that changes nothing in the plan (holding the orders for the next day's review): it gains nothing and keeps
 * every blocked order blocked, while no ready order is lost. "Gains: none (the plan stays as it is)." and "Costs: 3 orders
 * due now stay blocked; no ready order lost." With none due now the blocked orders are counted, and with none at all the
 * cost says only that no ready order is lost.
 */
export function holdLines(blocked: { dueNow: number; total: number }): CardLines {
  const kept =
    blocked.dueNow > 0
      ? `${dueNowBlocked(blocked.dueNow)}; `
      : blocked.total > 0
        ? `${orders(blocked.total)} ${blocked.total === 1 ? 'stays' : 'stay'} blocked; `
        : '';
  return { gains: 'none (the plan stays as it is).', costs: `${kept}no ready order lost.` };
}

/**
 * An option that names a shipment whose effect is not in the answer: no figure is said. While the effect is being
 * worked out after a receipt it says so; otherwise it was not calculated for this shipment.
 */
export function unknownLines(calculating: boolean): CardLines {
  return calculating
    ? { gains: 'being worked out.', costs: 'being worked out.' }
    : { gains: 'not calculated for this shipment.', costs: 'not calculated for this shipment.' };
}
