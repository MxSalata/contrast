import { useQuery, useQueryClient, type QueryClient } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { ApiError, getShortagePacks, isBusy } from '@/api/client';
import type { BoardRow, PacksAt, PacksStep, ShortagePacks } from '@/api/types';

/**
 * Where an answer about the packs of one shipment is kept: under the plan it was worked out for, so a new plan (after a
 * receipt, a release or a reset) asks again, and the same plan never does.
 */
export const packsKey = (
  episodeId: string,
  planId: string,
  shipmentId: string,
  orderId: string | null,
  quantity: number | null,
) => ['packs', episodeId, planId, shipmentId, orderId, quantity] as const;

/** How many times a read of the packs answered "busy" is asked again before the reader is told it could not be read. */
export const PACKS_BUSY_TRIES = 6;

/**
 * When a read of the packs is asked again, beside the page's own rule for every read. The plan moved while it was
 * worked out: the instance reads again for the plan that holds by itself, so an answer that still says the plan changed
 * is asked again at once, never shown as a failure. Busy: the instance works out one shipment's quantities at a time
 * for a workspace, and a second read waits for the first, but answers busy when that wait runs out on a busy machine,
 * so that answer is asked again more often than another read's (1, 2, 4, 8, 16 and 30 seconds apart).
 */
function packsRetry(client: QueryClient) {
  const base = client.getDefaultOptions().queries ?? {};
  const changed = (e: unknown) => e instanceof ApiError && e.code === 'plan_changed';
  return {
    retry: (n: number, e: Error): boolean => {
      if (changed(e)) return n < 2;
      if (isBusy(e)) return n < PACKS_BUSY_TRIES;
      const r = base.retry;
      return typeof r === 'function' ? r(n, e) : typeof r === 'number' ? n < r : r === true;
    },
    retryDelay: (n: number, e: Error): number => {
      if (changed(e)) return 0;
      const d = base.retryDelay;
      return typeof d === 'function' ? d(n, e) : typeof d === 'number' ? d : 1_000;
    },
  };
}

/**
 * GET /shortages/{episodeId}/packs for one shipment, asked once per plan as soon as the control is drawn: the figures of
 * every quantity, the fewest packs that free the order named, and the orders at that quantity. The instance works every
 * quantity out by itself as soon as a new plan is made, one shipment after another (8 to 19 seconds for the 440 packs
 * where it was measured). A read of the shipment it is working on at that moment waits for it; a read of a shipment it
 * has not reached yet works the quantities out itself. Either can take longer than other reads, so this read waits
 * longer (`PACKS_ANSWER_MS`); once worked out, the same plan's answers took under a second.
 */
export function usePacks(
  episodeId: string,
  planId: string,
  shipmentId: string,
  orderId: string | null,
  enabled = true,
) {
  const client = useQueryClient();
  return useQuery({
    ...packsRetry(client),
    queryKey: packsKey(episodeId, planId, shipmentId, orderId, null),
    queryFn: () => getShortagePacks(episodeId, { shipmentId, orderId }),
    enabled,
    staleTime: Infinity,
    refetchOnWindowFocus: false,
  });
}

/** The orders at one quantity, asked only when that quantity makes a ready order short (the rows that name why). */
export function usePacksAt(episodeId: string, planId: string, shipmentId: string, quantity: number | null) {
  const client = useQueryClient();
  return useQuery({
    ...packsRetry(client),
    queryKey: packsKey(episodeId, planId, shipmentId, null, quantity),
    queryFn: () => getShortagePacks(episodeId, { shipmentId, quantity }),
    select: (answer: ShortagePacks): PacksAt => answer.at,
    enabled: quantity !== null,
    staleTime: Infinity,
    refetchOnWindowFocus: false,
  });
}

/** The figures of one quantity: the run of quantities that holds it. */
export function stepAt(steps: PacksStep[], quantity: number): PacksStep | null {
  return steps.find((s) => s.from <= quantity && quantity <= s.to) ?? null;
}

/** Whether any quantity of the shipment makes an order ready. */
export const freesAny = (steps: PacksStep[]): boolean => steps.some((s) => s.ordersGained > 0);

/**
 * The fewest units that free the most orders due now any quantity frees, and how many that is; null when no quantity
 * frees an order due now.
 */
export function dueNowFreed(steps: PacksStep[]): { quantity: number; freed: number } | null {
  const most = steps.reduce((n, s) => Math.max(n, s.gainedDueNow), 0);
  if (most === 0) return null;
  return { quantity: steps.find((s) => s.gainedDueNow === most)!.from, freed: most };
}

/** What an order of the shortage's rows is short of the ingredient, when that is what stops it first; else null. */
const shortBy = (rows: BoardRow[], orderId: string, partId: string): number | null => {
  const row = rows.find((r) => r.orderId === orderId);
  return row?.primaryBlocker && row.primaryBlocker.partId === partId ? row.primaryBlocker.shortfall : null;
};

/**
 * Why the fewest for the order named is more than it is short by: what it is short by (from the shortage's rows), how
 * many units go first to orders ahead of it in the queue, and those orders, named only when what they are short by adds
 * up to that number (from the orders the answer makes ready at the fewest). Null when the order is not short of the
 * ingredient in the rows, or when the fewest is what it is short by.
 */
export function aheadOfNamed(
  answer: ShortagePacks,
  rows: BoardRow[],
  partId: string,
): { short: number; ahead: number; orders: { customerName: string; position: number }[] } | null {
  const o = answer.order;
  if (!o || o.fewest === null || o.position === null) return null;
  const short = shortBy(rows, o.orderId, partId);
  if (short === null || short >= o.fewest) return null;
  const ahead = o.fewest - short;
  const before =
    answer.at.quantity === o.fewest ? answer.at.gained.orders.filter((g) => g.position < o.position!) : [];
  const sum = before.reduce((n, g) => n + (shortBy(rows, g.orderId, partId) ?? Number.NaN), 0);
  return {
    short,
    ahead,
    orders: sum === ahead ? before.map((g) => ({ customerName: g.customerName, position: g.position })) : [],
  };
}

/** A quantity a reader can go to with one press, and what it is. */
export type PacksStop = { kind: 'fewest' | 'safe' | 'loss' | 'whole'; quantity: number };

/**
 * The stops a reader can press, in order of quantity: the fewest packs that free the order named (when some quantity
 * frees it), the last quantity before the first ready order becomes short (when one ever does, after at least one pack)
 * and the first quantity that makes one short, side by side, and the whole shipment. Each quantity is one stop: where
 * two meet, the whole shipment's comes first, then the order's.
 */
export function packsStops(answer: ShortagePacks): PacksStop[] {
  const full = answer.packs.fullQuantity;
  const stops: PacksStop[] = [{ kind: 'whole', quantity: full }];
  const fewest = answer.order?.customerName ? (answer.order.fewest ?? null) : null;
  if (fewest !== null && fewest < full) stops.push({ kind: 'fewest', quantity: fewest });
  const first = answer.packs.firstLoss;
  if (first !== null && first - 1 >= 1 && first - 1 < full && first - 1 !== fewest)
    stops.push({ kind: 'safe', quantity: first - 1 });
  if (first !== null && first >= 1 && first < full && first !== fewest)
    stops.push({ kind: 'loss', quantity: first });
  return stops.sort((a, b) => a.quantity - b.quantity);
}

/**
 * The quantity the control opens on: the last before the first ready order becomes short, where some quantity of at
 * least one pack does; else the fewest packs that free the order named; else the full shipment.
 */
export function openingQuantity(answer: ShortagePacks): number {
  const first = answer.packs.firstLoss;
  if (first !== null && first - 1 >= 1 && first - 1 <= answer.packs.fullQuantity) return first - 1;
  return answer.order?.fewest ?? answer.packs.fullQuantity;
}

/**
 * Whether the answer has the two quantities "Compare 119 and 120 packs" goes to: the stop at the first quantity that
 * makes a ready order short, with the one before it as the quantity the control comes to.
 */
export const canCompare = (answer: ShortagePacks): boolean =>
  answer.packs.firstLoss !== null && packsStops(answer).some((s) => s.kind === 'loss');

/** A value as it settles: the latest one once it has not changed for the given time. */
export function useSettled<T>(value: T, ms: number): T {
  const [settled, setSettled] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setSettled(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return settled;
}
