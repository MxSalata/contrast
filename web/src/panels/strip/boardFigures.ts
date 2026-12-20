// What the strip reads from answers the page already holds: the figures of the newest board answer in the query cache
// (any tab's, since every tab carries the same four), and the workspace's mode and dashboard address. Nothing here
// sends a request of its own.
import type { InfiniteData, Query, QueryCache } from '@tanstack/react-query';
import { notifyManager, useQueryClient } from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';
import { ApiError } from '@/api/client';
import { useWorkspaceInfo } from '@/api/hooks';
import { holderOf, useOwnVersion } from '@/api/ownChange';
import type { BoardResponse, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { figureById, type StripFigure } from './figures';
import { hasDashboardPicture } from './picture';

/** The newest board answer's figures, or why there are none yet. */
export type BoardFigures =
  | { state: 'loading' }
  | { state: 'held'; line: string }
  | { state: 'error'; message: string }
  | {
      state: 'ready';
      figures: StripFigure[];
      boardPlanId: string;
      /** The next lot of the workspace's example ingredient, as the plan stored it; null or left out when none. */
      nextLot?: BoardResponse['nextLot'];
      /** Every open order of the plan, released ones included: the whole the orders past their ship date are part of. */
      openOrders?: number;
    };

const LOADING: BoardFigures = { state: 'loading' };
const kept = new WeakMap<QueryCache, { query: Query | null; at: number; result: BoardFigures }>();

function firstPage(query: Query): BoardResponse | undefined {
  const data = query.state.data as InfiniteData<BoardResponse> | undefined;
  return data?.pages?.[0];
}

/** The newest board read that has ended, as answer or error; the same object while nothing changes. */
function figuresOf(cache: QueryCache): BoardFigures {
  let newest: Query | null = null;
  let at = 0;
  let failed = false;
  for (const query of cache.findAll({ queryKey: ['board'] })) {
    const { status, dataUpdatedAt, errorUpdatedAt } = query.state;
    const isError = status === 'error';
    // A failed read of the page around an order is not the board's: the board stays at the tab's first page, read
    // without it, and the figures are that read's.
    if (isError && query.queryKey[2] != null) continue;
    const when = isError ? errorUpdatedAt : dataUpdatedAt;
    if (when === 0 || (!isError && !firstPage(query))) continue;
    if (when > at || (when === at && isError)) {
      newest = query;
      at = when;
      failed = isError;
    }
  }
  const last = kept.get(cache);
  if (last && last.query === newest && last.at === at) return last.result;
  let result: BoardFigures = LOADING;
  if (newest && failed) {
    const error = newest.state.error;
    result = { state: 'error', message: error instanceof ApiError ? error.message : W.NO_ANSWER };
  } else if (newest) {
    const page = firstPage(newest) as BoardResponse;
    result = {
      state: 'ready',
      figures: page.figures as StripFigure[],
      boardPlanId: page.context.planId,
      nextLot: page.nextLot ?? null,
      openOrders: page.summary?.openOrders,
    };
  }
  kept.set(cache, { query: newest, at, result });
  return result;
}

/** The figures of the newest board answer, kept current as the board reads again. */
export function useBoardFigures(): BoardFigures {
  const client = useQueryClient();
  const cache = client.getQueryCache();
  // From the reader's own receipt, release, cancel or reset until the board is read again, its figures are those of
  // the plan before: the strip says the plan is made again instead.
  const version = useOwnVersion();
  // Told on the same beat as the reads' own results, never while another part draws (see useBoardAnsweredOnce).
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  const snapshot = useCallback(() => {
    void version;
    const figures = figuresOf(cache);
    const newest = kept.get(cache)?.query;
    const holder = figures.state === 'ready' && newest ? holderOf(client, newest.queryKey) : null;
    if (!holder || holder.kind === 'decision') return figures;
    const last = heldKept.get(cache);
    if (last && last.line === holder.line) return last;
    const held = { state: 'held' as const, line: holder.line };
    heldKept.set(cache, held);
    return held;
  }, [cache, client, version]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

const heldKept = new WeakMap<QueryCache, { state: 'held'; line: string }>();

/** Reads every board answer again, for the strip's Try again. */
export function useReadBoardAgain(): () => void {
  const client = useQueryClient();
  return useCallback(() => void client.refetchQueries({ queryKey: ['board'] }), [client]);
}

/** Where the dashboard opens: the IRIS BI viewer on an installation, the picture on the demo, or nowhere. */
export type DashboardTarget =
  | { kind: 'bi'; href: string } // an installation: links.biDashboard, opened in a new tab
  | { kind: 'picture'; href: '#/dashboard' }; // the demo, with the picture in the build

export function dashboardTargetOf(info: WorkspaceInfo | undefined, picture: boolean): DashboardTarget | null {
  if (!info) return null;
  if (info.links.biDashboard) return { kind: 'bi', href: info.links.biDashboard };
  if (info.mode === 'demo' && picture) return { kind: 'picture', href: '#/dashboard' };
  return null;
}

/** The dashboard's target, or null while there is neither a dashboard nor a picture of it to open. */
export function useDashboardTarget(): DashboardTarget | null {
  return dashboardTargetOf(useWorkspaceInfo().data, hasDashboardPicture());
}

/** True once the newest board answer carries the list of late deliveries by supplier. */
export function useSuppliersReady(): boolean {
  const board = useBoardFigures();
  return board.state === 'ready' && !!figureById(board.figures, 'supplier_on_time')?.bySupplier;
}
