// The words of the table that compares the deliveries: each received alone, what it would change for the orders due
// now and for every date. Every figure comes from the shortage's answer; nothing here holds one.

/** The table's caption, for a reader of words. */
export const CMP_CAPTION = 'Each delivery received alone: what it would change';
/** The column of the deliveries' names. */
export const CMP_DELIVERY = 'Delivery';
/** Under "All dates": the orders the delivery makes ready, in the packs control's own word. */
export const CMP_BECOME_READY = 'Become ready';
/** Under "All dates": the ready orders it makes short. */
export const CMP_BECOME_SHORT = 'Become short';
/** Under "All dates": the orders made ready less the ready ones made short. */
export const CMP_NET = 'Net';

/**
 * A delivery's name in its row, as the packs control names it, with its unit: "Today's 117 packs", "The late 440 packs",
 * "Cocoa Ridge Chocolatiers' 440 packs".
 */
export function rowName(name: string, units: string): string {
  const named = name.charAt(0).toUpperCase() + name.slice(1);
  return units ? `${named} ${units}` : named;
}

/**
 * Under the name, smaller: the supplier and the delivery's status today, then, for the one the view leads with, why:
 * "Prairie Crunch Snacks, expected today · recommended by the rules", "Cocoa Ridge Chocolatiers, 2 days late".
 */
export function rowSub(supplier: string, status: string, tag: 'pick' | 'decided' | null): string {
  const why = tag === 'pick' ? ' · recommended by the rules' : tag === 'decided' ? ' · your decision' : '';
  return `${supplier}, ${status}${why}`;
}
