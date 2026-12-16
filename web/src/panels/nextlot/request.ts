// What the next lot's view asks: the request its address names, the ingredients it offers, and the request made with
// nothing named, from the answers the page already holds (the workspace's next-lot example and ingredients, and the open
// shortages).
import type { InfiniteData, QueryCache } from '@tanstack/react-query';
import { notifyManager, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback, useMemo, useSyncExternalStore } from 'react';
import { getNextLot, type NextLotRequest } from '@/api/client';
import { useContextReady, useOrderEvidence, useShortages, useWorkspaceInfo } from '@/api/hooks';
import type { BoardResponse, Ingredient, RunOut, WorkspaceInfoNow } from '@/api/types';

/** The view's address; the request is in its query. */
export const NEXT_LOT_PATH = '/next-lot';

/** The view's address for a request; the view itself chooses the request when none is named. */
export function nextLotPath(request?: NextLotRequest): string {
  if (!request) return NEXT_LOT_PATH;
  const qs = new URLSearchParams({ part: request.part, quantity: String(request.quantity) });
  if (request.shipDate) qs.set('shipDate', request.shipDate);
  return `${NEXT_LOT_PATH}?${qs}`;
}

/** What the address names: each part of the request, or null where it names none or names it wrongly. */
export function requestInSearch(search: string): {
  part: string | null;
  quantity: number | null;
  shipDate: string | null;
} {
  const q = new URLSearchParams(search);
  const n = Number(q.get('quantity'));
  const date = q.get('shipDate');
  return {
    part: q.get('part') || null,
    quantity: Number.isInteger(n) && n >= 1 ? n : null,
    shipDate: date && /^\d{4}-\d{2}-\d{2}$/.test(date) ? date : null,
  };
}

/** The ingredients an open shortage names, as GET /shortages lists them; null until it has answered. */
function useShortParts(): Set<string> | null {
  const shortages = useShortages();
  return useMemo(() => {
    if (shortages.isError) return new Set();
    if (!shortages.data) return null;
    return new Set(shortages.data.items.filter((s) => s.state !== 'resolved').map((s) => s.partId));
  }, [shortages.data, shortages.isError]);
}

/**
 * The ingredient the workspace's own next-lot example names (`links.lotApiExample`, the call the start's task line and
 * the guides use), read from its query's `part`; null where the answer gives no example or the example names none.
 */
export function exampleIngredient(example: string | null | undefined): string | null {
  const at = example ? example.indexOf('?') : -1;
  return at < 0 ? null : new URLSearchParams(example!.slice(at + 1)).get('part') || null;
}

/**
 * The ingredients the view offers, in the order the workspace's answer lists them, else those the start order's
 * evidence names (read here when the workspace lists none). `first` is the ingredient of the workspace's own next-lot
 * example when the list holds it, so the view opens on the request the start and the guides name; else the first of
 * them that no open shortage names (the first of all when each is short), so the view opens on an ingredient whose
 * answer the board does not contradict; null until the answers are in. `error` is the start order's refused evidence;
 * `ready` is true once the list is known, empty or not.
 */
export function useIngredients(): {
  list: Ingredient[];
  first: string | null;
  ready: boolean;
  error: unknown;
  retry(): void;
} {
  const info = useWorkspaceInfo().data as WorkspaceInfoNow | undefined;
  const listed = info?.parts?.length ? info.parts : null;
  const startOrderId = info && !listed ? (info.startOrderId ?? null) : null;
  const evidence = useOrderEvidence(startOrderId);
  const short = useShortParts();
  const { data, isError, error, refetch } = evidence;
  return useMemo(() => {
    const fromEvidence = data?.parts.map((p) => ({ partId: p.partId, partName: p.partName }));
    const list: Ingredient[] = listed ?? fromEvidence ?? [];
    const example = exampleIngredient(info?.links?.lotApiExample);
    const first =
      example && list.some((p) => p.partId === example)
        ? example
        : short
          ? ((list.find((p) => !short.has(p.partId)) ?? list[0])?.partId ?? null)
          : null;
    const ready = !!info && (!!listed || !startOrderId || !!data || isError);
    return { list, first, ready, error: isError ? error : null, retry: () => void refetch() };
  }, [info, listed, startOrderId, data, isError, error, refetch, short]);
}

/** The run-out position the board's newest answer gives for an ingredient; null where it gives none. */
function runOutOf(cache: QueryCache, partId: string): RunOut | null {
  const boards = cache
    .findAll({ queryKey: ['board'] })
    .filter((q) => q.state.data)
    .sort((a, b) => b.state.dataUpdatedAt - a.state.dataUpdatedAt);
  for (const query of boards) {
    const page = (query.state.data as InfiniteData<BoardResponse>).pages[0];
    if (!page?.runOut) continue;
    const r = page.runOut.find((x) => x.partId === partId);
    return r && r.position !== null ? r : null;
  }
  return null;
}

/**
 * For an ingredient an open shortage names, the board's run-out figures: the queue position by which today's plan uses
 * its usable units, and how many; null for an ingredient no open shortage names, or one the board gives no position for.
 */
export function useShortRunOut(partId: string | null): RunOut | null {
  const client = useQueryClient();
  const cache = client.getQueryCache();
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  // The snapshot is the figure's own object in the cache, so it stays the same until the board answers again.
  const runOut = useSyncExternalStore(
    subscribe,
    () => (partId ? runOutOf(cache, partId) : null),
    () => (partId ? runOutOf(cache, partId) : null),
  );
  const short = useShortParts();
  return partId && short?.has(partId) ? runOut : null;
}

/** GET /lots/next for a request, once the workspace has answered; nothing while no ingredient is named. */
export const nextLotKey = (request: NextLotRequest | null) =>
  ['next-lot', request?.part ?? '', request?.quantity ?? 0, request?.shipDate ?? ''] as const;

export function useNextLot(request: NextLotRequest | null) {
  const ready = useContextReady();
  return useQuery({
    queryKey: nextLotKey(request),
    queryFn: () => getNextLot(request!),
    enabled: !!ready && !!request,
  });
}
