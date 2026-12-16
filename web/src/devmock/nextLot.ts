// The lot function as the mock works it out for a request the reference has not worked: the ingredient's lots, the
// units released orders hold in each, and the ship date the request plans for. Each lot is expired, without an expiry
// date, too close to expiry, empty or fully reserved, tested in that order, or else it may still ship; those that may
// are taken first to expire first.
import type { LotView, NextLotResponse, Pick as LotPick } from '@/api/types';
import type { RefLotView } from './reference';

/** The calendar date a number of days after a date (YYYY-MM-DD). */
export function dayAfter(d: string, days: number): string {
  const t = Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10)) + days * 86_400_000;
  return new Date(t).toISOString().slice(0, 10);
}

/** The answer's own part of GET /lots/next for one request, from the lots of its ingredient, first to expire first. */
export function workNextLot(
  lots: readonly RefLotView[],
  planningDate: string,
  shelfLifeDays: number,
  held: ReadonlyMap<string, number>,
  partId: string,
  quantity: number,
  shipDateForPlanning: string,
  /** The reading too_soon of the shelf life's last day: a lot that expires on the boundary day itself is too soon. */
  lastDayTooSoon = false,
): Pick<
  NextLotResponse,
  'boundary' | 'result' | 'lot' | 'picks' | 'freeEligibleUnits' | 'shortfall' | 'candidates' | 'skipped'
> {
  const boundary = dayAfter(shipDateForPlanning, shelfLifeDays);
  const candidates: { lot: RefLotView; free: number }[] = [];
  const skipped: LotView[] = [];
  for (const l of lots) {
    const free = Math.max(0, l.quantity - (held.get(l.lotId) ?? 0));
    const day = l.expiry === null ? null : l.expiry.slice(0, 10);
    const skip: LotView['status'] | null =
      day !== null && day < planningDate
        ? 'expired'
        : day === null
          ? 'no_expiry'
          : day < boundary || (lastDayTooSoon && day === boundary)
            ? 'shelf_life_too_short'
            : l.quantity === 0
              ? 'empty'
              : free === 0
                ? 'fully_reserved'
                : null;
    if (skip) skipped.push({ ...l, freeQuantity: free, status: skip, pickedQuantity: null } as LotView);
    else candidates.push({ lot: l, free });
  }
  const freeEligibleUnits = candidates.reduce((n, c) => n + c.free, 0);
  const result =
    freeEligibleUnits >= quantity ? 'covered' : freeEligibleUnits > 0 ? 'not_enough' : 'none_free';
  const picked = new Map<string, number>();
  const picks: LotPick[] = [];
  let left = result === 'covered' ? quantity : 0;
  for (const { lot, free } of candidates) {
    if (left === 0) break;
    const take = Math.min(left, free);
    picked.set(lot.lotId, take);
    picks.push({
      partId,
      lotId: lot.lotId,
      quantity: take,
      expiry: lot.expiry as string,
      lotKind: lot.lotKind,
    });
    left -= take;
  }
  const views = candidates.map(
    ({ lot, free }) =>
      ({
        ...lot,
        freeQuantity: free,
        status: picked.has(lot.lotId) ? 'picked' : 'candidate',
        pickedQuantity: picked.get(lot.lotId) ?? null,
      }) as LotView,
  );
  return {
    boundary,
    result,
    lot: views[0] ?? null,
    picks,
    freeEligibleUnits,
    shortfall: Math.max(0, quantity - freeEligibleUnits),
    candidates: views,
    skipped,
  };
}
