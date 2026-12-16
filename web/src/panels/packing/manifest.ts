// What the packing list reads from one release: its orders with their baskets, and its totals by ingredient laid out
// in two columns as the printed sheet has them.
import type { ManifestLine, ManifestOrder, PartTotal, Release } from '@/api/types';
import * as P from './words';

/** One kind of basket in an order: its id, its name and how many of it the order holds. */
export type BasketLine = ManifestLine;

/**
 * The order's basket lines when the release names them, else null: the list then prints the count of baskets alone,
 * as for an order shipped in full, which has no line. Lines with no name are left out, so a partial answer never
 * prints an empty name.
 */
export function basketLines(order: ManifestOrder): BasketLine[] | null {
  const lines: BasketLine[] | null | undefined = order.lines;
  if (!Array.isArray(lines)) return null;
  const named = lines.filter((l) => l && typeof l.basketName === 'string' && l.basketName !== '');
  return named.length > 0 ? named : null;
}

/**
 * The order's heading: the customer and the count of baskets, then the baskets by name. An order of one kind reads
 * "<customer> · 1 basket: <name>"; an order of several kinds puts one line "<quantity> × <name>" under it per kind.
 */
export function orderHeading(order: ManifestOrder): { title: string; kinds: string[] } {
  const head = `${order.customerName} · ${P.baskets(order.baskets)}`;
  const lines = basketLines(order);
  if (!lines) return { title: head, kinds: [] };
  if (lines.length === 1) return { title: `${head}: ${lines[0].basketName}`, kinds: [] };
  return { title: head, kinds: lines.map((l) => P.basketLine(l.quantity, l.basketName)) };
}

/** An id as the sheet prints it: its first eight characters. */
export const shortId = (id: string) => id.slice(0, 8);

/** The ingredient's name for each part id of the release. */
export const partNames = (release: Release): Map<string, string> =>
  new Map(release.perPart.map((p) => [p.partId, p.partName]));

/** A cell of the totals table: an ingredient's figures, or the release's total. */
export type PartCell = { kind: 'part'; part: PartTotal } | { kind: 'total'; units: number; lots: number };

/**
 * The totals by ingredient in two columns side by side, as the sheet draws them: the first half of the ingredients on
 * the left, the rest on the right with the release's total under them. Each row holds a left and a right cell.
 */
export function partRows(release: Release): [PartCell | null, PartCell | null][] {
  const parts: PartCell[] = release.perPart.map((part) => ({ kind: 'part', part }));
  const left = parts.slice(0, Math.floor(parts.length / 2));
  const right: PartCell[] = [
    ...parts.slice(left.length),
    { kind: 'total', units: release.totals.units, lots: release.totals.lots },
  ];
  return right.map((cell, i) => [left[i] ?? null, cell]);
}
