// The words that say what to do first about a shortage, at the top of "Why not?", the caption of the second shipment's
// tiles in the shortage view, and the line under the shipments' table with its net.
// Every figure comes from the answer; nothing here is a figure of its own.
import { count, shortPartName } from '@/api/format';
import type { OptionId } from '@/api/types';

/** "Prairie Crunch Snacks'", "Cocoa Ridge Chocolatiers'", "Main Street Market's". */
const possessive = (name: string) => (name.endsWith('s') ? `${name}'` : `${name}'s`);

/** A signed figure: "+56", "-3", "0". */
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

/** The lead of the sentence, said once wherever it stands. */
export const WHAT_TO_DO_FIRST = 'What to do first:';

/** The first letter of a sentence made lower case, so it can follow the lead. */
const lowerFirst = (s: string) => s.charAt(0).toLowerCase() + s.slice(1);

/** The shipment an action names, as the answer gives it. */
export interface ActionShipment {
  supplierName: string;
  /** Its quantity of the short ingredient with the unit: "117 packs of candy canes". */
  what: string;
  /** Whether that quantity is a single unit, so the sentence says "it" and "has". */
  single: boolean;
  /** Its status on the planning date, inside a sentence: "expected today", "2 days late". */
  status: string;
}

/** What receiving the shipment would change, as the answer gives it on its own: gained, lost and net together. */
export interface ActionEffect {
  ordersGained: number;
  ordersLost: number;
  /** Of the orders gained, those due now; null where the answer does not say. */
  gainedDueNow: number | null;
}

/**
 * The orders due now the effect would free, said inside the sentence: "the 3 due now among them", "2 of the 3 due now
 * among them"; with `thisOrder` (the order "Why not?" is about, which is due now and short of this ingredient alone)
 * "this order and the 2 others due now among them". Nothing where it frees none of them or none is due now.
 */
function dueNowWords(gainedDueNow: number | null, dueNow: number, thisOrder: boolean): string {
  if (gainedDueNow === null || gainedDueNow <= 0 || dueNow <= 0) return '';
  if (gainedDueNow >= dueNow) {
    if (thisOrder)
      return dueNow === 1
        ? 'this order among them'
        : `this order and the ${count(dueNow - 1)} ${dueNow - 1 === 1 ? 'other' : 'others'} due now among them`;
    return dueNow === 1 ? 'the order due now among them' : `the ${count(dueNow)} due now among them`;
  }
  return `${count(gainedDueNow)} of the ${count(dueNow)} due now among them`;
}

/**
 * After the action, what receiving its shipment would change, gained, lost and net together: "received, they would make
 * 56 more orders ready, the 3 due now among them, and none short, net +56".
 */
function effectWords(e: ActionEffect, single: boolean, dueNow: number, thisOrder: boolean): string {
  const ready =
    e.ordersGained === 0
      ? 'no more orders ready'
      : `${count(e.ordersGained)} more ${e.ordersGained === 1 ? 'order' : 'orders'} ready`;
  const due = dueNowWords(e.gainedDueNow, dueNow, thisOrder);
  const short =
    e.ordersLost === 0
      ? 'none short'
      : `${count(e.ordersLost)} that ${e.ordersLost === 1 ? 'is' : 'are'} ready now short`;
  return (
    `received, ${single ? 'it' : 'they'} would make ${ready}${due ? `, ${due},` : ''} and ${short}, ` +
    `net ${signed(e.ordersGained - e.ordersLost)}`
  );
}

/**
 * The recommended action as one plain sentence, from the option the rules put first (or the one decided): "What to do
 * first: ask the dock whether Prairie Crunch Snacks' 117 packs of candy canes, expected today, have arrived: received,
 * they would make 56 more orders ready, the 3 due now among them, and none short, net +56." An option that names no
 * shipment is said in its own sentence: "What to do first: hold the blocked orders until the next day's review."
 */
export function recommendedAction(a: {
  optionId: OptionId;
  /** The option's own sentence, for an option that names no shipment. */
  sentence: string;
  shipment: ActionShipment | null;
  effect: ActionEffect | null;
  /** The orders due now that the shortage blocks. */
  dueNow: number;
  /** In "Why not?": the order is due now and short of this ingredient alone, so the effect's due-now orders hold it. */
  thisOrder?: boolean;
}): string {
  const s = a.shipment;
  if (!s || a.optionId === 'hold_review') return `${WHAT_TO_DO_FIRST} ${lowerFirst(a.sentence)}`;
  const named = `${possessive(s.supplierName)} ${s.what}, ${s.status},`;
  const act =
    a.optionId === 'chase_supplier'
      ? `ask ${s.supplierName} for a firm date for their ${s.what}, ${s.status}`
      : `ask the dock whether ${named} ${s.single ? 'has' : 'have'} arrived`;
  const effect = a.effect ? `: ${effectWords(a.effect, s.single, a.dueNow, !!a.thisOrder)}` : '';
  return `${WHAT_TO_DO_FIRST} ${act}${effect}.`;
}

/** Above the tiles of the shipment picked in the picture, when it is not the one the view leads with. */
export const shownCaption = (s: ActionShipment) =>
  `If ${possessive(s.supplierName)} ${s.what}, ${s.status}, ${s.single ? 'is' : 'are'} received`;

/** Under two shipments' tiles: what both sets of figures assume. */
export const BOTH_BASIS =
  'Each as if received alone, assuming the packs keep long enough for every order; recording a receipt asks their expiry date.';

/** A range of figures in a sentence: "56 to 120", "none to 10", one figure where both ends are the same. */
const span = (low: number, high: number) => {
  const word = (n: number) => (n === 0 ? 'none' : count(n));
  return low === high ? word(low) : `${word(low)} to ${word(high)}`;
};

/** A range of signed figures: "+56 to +110", one figure where both ends are the same. */
const signedSpan = (low: number, high: number) =>
  low === high ? signed(low) : `${signed(low)} to ${signed(high)}`;

/**
 * The line under the shipments' table about the other shipments of the short ingredient promised or expected on or
 * before the planning date, beside the one the block opens with, with the net of each beside what it gains and costs:
 * "5 more shipments of candy canes were due or expected by today. Received alone, each would make 56 to 120 more orders
 * ready, and none to 10 that are ready now would become short, net +56 to +110: the table shows each." With one, the
 * singular and no pointer to the table; with none, nothing. Where an effect of one of them was not worked out, only the
 * count.
 */
export function othersDueTodayLine(s: {
  partName: string;
  shipments: number;
  /** The lowest and highest over them, or null when an effect of one is not given. */
  gained: [number, number] | null;
  lost: [number, number] | null;
  /** The lowest and highest of each shipment's own gain less its own loss. */
  net: [number, number] | null;
}): string {
  if (s.shipments === 0) return '';
  const name = shortPartName(s.partName, false);
  const one = s.shipments === 1;
  const first = one
    ? `1 more shipment of ${name} was due or expected by today.`
    : `${count(s.shipments)} more shipments of ${name} were due or expected by today.`;
  if (!s.gained || !s.lost || !s.net) return first;
  const [gLow, gHigh] = s.gained;
  const ready =
    gHigh === 0
      ? 'no more orders ready'
      : `${span(gLow, gHigh)} more ${gLow === gHigh && gHigh === 1 ? 'order' : 'orders'} ready`;
  const [lLow, lHigh] = s.lost;
  const cost =
    lHigh === 0
      ? 'no order that is ready now would become short'
      : lLow === lHigh && lHigh === 1
        ? '1 that is ready now would become short'
        : `${span(lLow, lHigh)} that are ready now would become short`;
  const effect = `make ${ready}, and ${cost}, net ${signedSpan(s.net[0], s.net[1])}`;
  return one
    ? `${first} Received alone, it would ${effect}.`
    : `${first} Received alone, each would ${effect}: the table shows each.`;
}
