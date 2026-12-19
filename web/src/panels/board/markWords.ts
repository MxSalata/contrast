// What each state's mark means, and the note an order's mark opens: the state's meaning, then the figures of the
// ingredient that stops the order, all from the board's own row. A sentence whose figure the row lacks is left out.
import { cellDate, count, quantityWithUnit } from '@/api/format';
import type { BoardRow, OrderState } from '@/api/types';
import * as W from '@/api/words';

/** One sentence per state, as its mark explains it; the warning states' sentences also describe the due boxes. */
export const STATE_MEANING: Record<OrderState, string> = {
  ready: `${W.STATE_WORDS.ready}: ${W.READY_DEFINITION}`,
  short: `${W.STATE_WORDS.short}: an ingredient ran out before the order's turn.`,
  no_lasting_stock: `${W.STATE_WORDS.no_lasting_stock}: an ingredient has stock, but none of it lasts long enough for the order's ship date.`,
  released: `${W.STATE_WORDS.released}: sent for packing, so out of the queue.`,
};

export const PRESS_WHY_NOT = 'Press Why not? to see what could clear it.';

/** "1 more ingredient stops it too.", "3 more ingredients stop it too." */
export const moreIngredients = (n: number) =>
  n === 1 ? '1 more ingredient stops it too.' : `${count(n)} more ingredients stop it too.`;

/**
 * The note on an order's mark. A ready or released order: its state's meaning. An order that is not ready: the
 * meaning, what its first ingredient needs and what is left of it at its turn, why, how many other ingredients stop it,
 * and where to see what could clear it. The date a lasting lot must reach is said only once the workspace's reading of
 * the shelf life's last day is known: "to" where the last day counts, "past" where it does not.
 */
export function rowMarkText(row: BoardRow, lastDay: W.LastDay | undefined): string {
  const meaning = STATE_MEANING[row.state];
  if (row.state === 'ready' || row.state === 'released') return meaning;
  const b = row.primaryBlocker;
  const said = [meaning];
  if (b) {
    const needs = quantityWithUnit(b.needed, b.partName);
    const left = b.availableAtTurn;
    if (b.cause === 'shelf_life') {
      const lasting = lastDay
        ? ` lasting ${lastDay === 'too_soon' ? 'past' : 'to'} ${cellDate(row.expiryBoundary)}`
        : '';
      const atTurn =
        left === 0
          ? `none at its turn lasts ${lastDay ? 'that long' : 'long enough'}`
          : `only ${count(left)} at its turn ${left === 1 ? 'lasts' : 'last'} ${lastDay ? 'that long' : 'long enough'}`;
      said.push(`It needs ${needs}${lasting}; ${atTurn}.`);
    } else {
      const atTurn =
        left === 0
          ? 'none are left at its turn'
          : `only ${count(left)} ${left === 1 ? 'is' : 'are'} left at its turn`;
      said.push(`It needs ${needs}; ${atTurn}.`);
      if (b.cause === 'taken_by_earlier_orders')
        said.push(left === 0 ? 'Earlier orders took them.' : 'Earlier orders took the rest.');
      else
        said.push(
          left === 0
            ? 'Its stock is reserved for released orders.'
            : 'The rest of its stock is reserved for released orders.',
        );
    }
  }
  if (b && row.blockerCount > 1) said.push(moreIngredients(row.blockerCount - 1));
  said.push(PRESS_WHY_NOT);
  return said.join(' ');
}
