// The words of the small table under the packs control's figures, which sets the last quantity before the first ready
// order becomes short beside the first that makes one short. Every figure comes from the answer; nothing here holds one.
import { count, unitsName } from '@/api/format';
import { ordinal, rowDue, rowQueue, rowStore } from './packsWords';

/** "119 packs", "1 pack", "2 units", "1 unit": a quantity with the ingredient's unit, as "Go to 6 packs" writes it. */
export function pairRow(quantity: number, partName: string): string {
  const unit = unitsName(partName) || 'units';
  const one = unit === 'packs' ? 'pack' : unit === 'units' ? 'unit' : unit;
  return `${count(quantity)} ${quantity === 1 ? one : unit}`;
}

/**
 * The table's caption: what the quantities up to the last safe one cost, and what the first that makes a ready order
 * short costs. "The first 119 of the late 440 cost no ready order; the 120th costs one."; where the first pack is the
 * last safe one, "The first pack of the late 440 costs no ready order; the 2nd costs one."
 */
export function pairCaption(p: {
  safe: number;
  first: number;
  shipment: string;
  lost: number;
  partName: string;
}): string {
  const cost = p.lost === 1 ? 'one' : count(p.lost);
  if (p.safe === 1) {
    const unit = unitsName(p.partName) === 'packs' ? 'pack' : 'unit';
    return `The first ${unit} of ${p.shipment} costs no ready order; the ${ordinal(p.first)} costs ${cost}.`;
  }
  return `The first ${count(p.safe)} of ${p.shipment} cost no ready order; the ${ordinal(p.first)} costs ${cost}.`;
}

/**
 * The line under the table: the order the first quantity makes short, named as the rows of orders made short name an
 * order (the store, or another order of the store the control names; its place in the queue; the day it is due; what it
 * lacks), and how many more it makes short. "Order made short at 120 packs: Evergreen Grocers, queue 287, due Sun 27
 * Dec, lacks gingerbread cookies."
 */
export function pairMadeShort(p: {
  first: number;
  partName: string;
  store: string;
  another: boolean;
  position: number;
  committed: string;
  lacks: string;
  more: number;
}): string {
  const lead = p.more > 0 ? 'Orders made short at' : 'Order made short at';
  const store = p.another ? lowerFirst(rowStore(p.store, true)) : p.store;
  const cells = [store, rowQueue(p.position), rowDue(p.committed), p.lacks].filter((c) => c !== '');
  const more = p.more > 0 ? `, and ${count(p.more)} more` : '';
  return `${lead} ${pairRow(p.first, p.partName)}: ${cells.join(', ')}${more}.`;
}

const lowerFirst = (s: string) => s.charAt(0).toLowerCase() + s.slice(1);
