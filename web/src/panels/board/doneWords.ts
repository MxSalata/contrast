// The words of the Due now tab once every order due now is released: what was done, where the packing lists are, and
// the way to the released orders. Every figure comes from the board's and the releases' answers. Released is not
// packed: no sentence here says the orders are packed or that nothing is left to pack.
import { count } from '@/api/format';

/** The first line: every order due now is released. "97 of 97 orders due now are released." */
export const allReleased = (orders: number): string =>
  orders === 1
    ? '1 of 1 order due now is released.'
    : `${count(orders)} of ${count(orders)} orders due now are released.`;

/** The second line, before the packing lists' links: "it" for one order, "each release's" for more than one release. */
export function packFrom(orders: number, releases: number): string {
  if (releases > 1) return "Next, pack them from each release's packing list:";
  return orders === 1 ? 'Next, pack it from the packing list:' : 'Next, pack them from the packing list:';
}

/**
 * One release's packing list: the release's own count of orders (true of the list it opens, which may hold orders due
 * later), and the time it was released when the warehouse's zone is known. "Packing list: 94 orders, released 06:25 EST"
 */
export function packingListLink(orders: number, releasedAt: string | null): string {
  const counted = `${count(orders)} ${orders === 1 ? 'order' : 'orders'}`;
  return releasedAt ? `Packing list: ${counted}, released ${releasedAt}` : `Packing list: ${counted}`;
}

/** The button to the Released tab, with that tab's count. */
export const seeReleased = (released: number): string =>
  released === 1 ? 'See the 1 released order' : `See all ${count(released)} released orders`;
