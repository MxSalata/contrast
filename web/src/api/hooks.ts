// The page's reads and changes through one TanStack Query cache, so every panel shares what was read.
import {
  hashKey,
  type InfiniteData,
  notifyManager,
  QueryClient,
  type QueryCache,
  type QueryKey,
  useInfiniteQuery,
  useIsMutating,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query';
import { useCallback, useEffect, useEffectEvent, useMemo, useSyncExternalStore } from 'react';
import {
  ApiError,
  isBusy,
  boundReads,
  isFirstReadUnanswered,
  analyseShortage,
  approveRelease,
  cancelRelease,
  createWorkspace,
  decideShortage,
  findWorkspace,
  getBoard,
  getOrderEvidence,
  getPart,
  getProductRecord,
  getShipment,
  getLatestScoRun,
  getShortage,
  getTask,
  getImportReport,
  getOperation,
  getReady,
  getRelease,
  getWorkspace,
  listAudit,
  listReleases,
  listShortages,
  listTasks,
  previewReceipt,
  previewRelease,
  refreshPlan,
  onGenerationChange,
  resetWorkspace,
  retryShortage,
  sendPacking,
  startAgain,
  startPacking,
  startScoRun,
  workspaceExpired,
  type Action,
  type GenerationChange,
} from './client';
import type {
  AuditType,
  BoardResponse,
  BoardTab,
  DecideRequest,
  OperationEnvelope,
  PackingTask,
  Ready,
  Release,
  ReleaseEnvelope,
  ReleaseList,
  RetryRequest,
  ScoRunAnswer,
  Shortage,
  ShortageDetail,
  ShortageList,
  TaskEnvelope,
  TaskList,
  WorkspaceCreated,
  WorkspaceInfo,
} from './types';
import { releaseGeneration } from '@/routes';
import { useShownShortageOf } from './shownShortage';
import { POLLING_STATES } from './words';
import {
  answerOwnAction,
  dropOwnAction,
  forgetOwnActions,
  holderOf,
  isLost,
  lostOwnAction,
  pageOpen,
  pressOwnAction,
  readSince,
  releasesAnswered,
  shownIssue,
  shownRelease,
  shownReleases,
  useHeldUnread,
  useOwnVersion,
  type OwnPress,
} from './ownChange';
import { askedOf, askedOfPart, lastTick, shareKeepingAsked, stamp } from './asked';
import { followReach } from './reach';
import { useOrdersLinePlanning } from './shownReleaseBox';
import * as Words from './words';
import { noteStart } from './visit';

const notReady = (e: unknown) => e instanceof ApiError && e.status === 503 && e.code === 'not_ready';

/** A connection refused at once: the request never reached the server, so asking again changes nothing there. */
const refused = (e: ApiError) => e.code === 'no_answer' && e.status === 0 && !e.unanswered;

/** The longest wait a Retry-After is followed for. */
export const RETRY_AFTER_MAX_MS = 30_000;

/** How many more times a read answered "the workspace is busy" is asked by itself before its error is shown. */
export const BUSY_READ_TRIES = 4;

/** The wait an answer's Retry-After asks for, in milliseconds; null when it names none. */
const retryAfterMs = (e: unknown) =>
  e instanceof ApiError && e.retryAfter !== null ? e.retryAfter * 1000 : null;

/**
 * Whether a failed start proves that nothing was made: the application's own "not ready", the edge's own sentence that
 * the demo is not answering (a plain-text 503 sent in place of the instance's answer), or a connection that failed
 * before any of the request was sent, as far as the browser can tell. After any other failure (a gateway's 502 or 504,
 * a 500, no answer in the start's wait) the visit may have been made, its cookie may have arrived, and only the body was
 * lost: the page looks for it before it sends the start again.
 */
const startMadeNothing = (e: unknown) =>
  notReady(e) ||
  (e instanceof ApiError &&
    (refused(e) || (e.code === 'no_answer' && e.status === 503 && e.message !== Words.NO_ANSWER)));

/** Whether the start is asked again by itself after this failure, while it keeps asking: a 5xx, or no answer at all. */
const startFailedInPassing = (e: unknown) =>
  e instanceof ApiError &&
  e.code !== 'workspace_busy' &&
  (e.status >= 500 || (e.status === 0 && e.code !== 'stale_generation'));

/**
 * How long the start keeps asking by itself after a passing failure, from its first try, before it offers Try again:
 * longer than a restart of the application takes. The waits double from 2 seconds up to 10, or are what the answer's
 * Retry-After says, up to 30.
 */
export const START_KEEP_ASKING_MS = 60_000;
export const START_AGAIN_FIRST_MS = 2_000;
export const START_AGAIN_MAX_MS = 10_000;

/**
 * A start refused with 429 because the demo is busy (the edge's limit of requests from an address, or the
 * application's limit per minute) is waited out by itself: as long as the answer's Retry-After says, 10 seconds when it
 * names none, the wait doubling at each further refusal up to a minute (never shorter than Retry-After), and three
 * times after the first refusal; then the page says so and offers Try again. Nothing else asks for the start meanwhile,
 * so the limit empties.
 */
export const START_BUSY_WAIT_MS = 10_000;
export const START_BUSY_MAX_MS = 60_000;
export const START_BUSY_TRIES = 3;

/**
 * What a refused start is: `busy` for a 429 the page waits out (a rate limit, the edge's plain sentence), `limit` for a
 * limit of the demo the answer names (`quota_exceeded`: the hourly limit on new visits, a full demo), whose own
 * sentence is shown as it was sent; null for anything else.
 */
export function startRefusal(e: unknown): 'busy' | 'limit' | null {
  if (!(e instanceof ApiError) || e.status !== 429) return null;
  return e.code === 'quota_exceeded' ? 'limit' : 'busy';
}

/**
 * The wait before the start is sent again after its `tries`-th busy refusal in a row (1 for the first), in
 * milliseconds: Retry-After (in seconds, or 10 when the answer names none), doubled for each refusal after the first,
 * up to a minute, and never shorter than Retry-After itself.
 */
export function startBusyWaitMs(tries: number, retryAfter: number | null): number {
  const base = (retryAfter ?? START_BUSY_WAIT_MS / 1000) * 1000;
  return Math.max(base, Math.min(base * 2 ** Math.max(tries - 1, 0), START_BUSY_MAX_MS));
}

/**
 * The start's own state per store of answers: when its first try was sent, whether its last failure was unsure, how
 * many busy refusals came in a row, and while it waits one out, when the next try goes and how long the wait is.
 */
const starts = new WeakMap<
  QueryClient,
  { firstTry: number; unsure: boolean; busy: number; nextAt: number; waitMs: number }
>();

function startOf(client: QueryClient) {
  let s = starts.get(client);
  if (!s) starts.set(client, (s = { firstTry: Date.now(), unsure: false, busy: 0, nextAt: 0, waitMs: 0 }));
  return s;
}

/** While the start waits out a busy refusal: when the next try goes and how long the whole wait is, in milliseconds. */
export function startBusyWait(client: QueryClient): { nextAt: number; waitMs: number } {
  const s = startOf(client);
  return { nextAt: s.nextAt, waitMs: s.waitMs };
}

/**
 * The workspace's start: POST /workspace, unless the last start failed in a way that does not prove nothing was made.
 * Then GET /workspace, which makes no visit, is asked first: a visit it answers for is the page's, and nothing is sent.
 * Only when it says there is no visit for this browser is the start sent again.
 */
async function startOrFind(client: QueryClient): Promise<WorkspaceCreated> {
  const s = startOf(client);
  if ((client.getQueryState(keys.start)?.fetchFailureCount ?? 0) === 0) {
    s.firstTry = Date.now();
    s.busy = 0;
  }
  try {
    if (s.unsure) {
      const found = await findWorkspace();
      if (found) {
        s.unsure = false;
        s.busy = 0;
        return { created: false, visitorId: null, context: found.context };
      }
    }
    try {
      const answer = await createWorkspace();
      s.unsure = false;
      s.busy = 0;
      noteStart(client, answer, false);
      return answer;
    } catch (e) {
      s.unsure = !startMadeNothing(e) && !(e instanceof ApiError && e.status >= 400 && e.status < 500);
      throw e;
    }
  } catch (e) {
    // Busy refusals are counted while they come in a row; any other failure starts the count again.
    s.busy = startRefusal(e) === 'busy' ? s.busy + 1 : 0;
    throw e;
  }
}

/** How long the page waits before it asks again while the application is not ready. */
export const NOT_READY_RETRY_MS = 5_000;
/** Rows read per page of the board. */
export const BOARD_PAGE = 100;

export function createQueryClient(): QueryClient {
  const client: QueryClient = new QueryClient({
    defaultOptions: {
      queries: {
        // While the application is starting it answers "not ready": every read keeps asking, as the workspace's start
        // does, so the page draws itself once it is ready, after a reset too. A first read with no answer in its long
        // wait is asked again too, and so is a read with no answer while the plan of a workspace the reader has just
        // reset is read (the board says so, with "Try again").
        // A passing failure (a rate limit, a 5xx, a connection refused before it reached the server) is asked twice
        // more, as long after as the answer's Retry-After says, up to 30 seconds. A busy workspace passes by itself (a
        // change holds its lock for a few seconds): a read answered busy is asked four more times, 1, 2, 4 and 8
        // seconds apart or as long as the answer names if that is longer, before the reader is shown anything.
        retry: (n, e) =>
          notReady(e) ||
          isFirstReadUnanswered(e) ||
          unansweredAfterReset(client, e) ||
          (isBusy(e) && n < BUSY_READ_TRIES) ||
          (e instanceof ApiError &&
            (e.code === 'workspace_busy' || e.code === 'rate_limited' || e.status >= 500 || refused(e)) &&
            n < 2),
        retryDelay: (n, e) =>
          notReady(e) || unansweredAfterReset(client, e)
            ? NOT_READY_RETRY_MS
            : isFirstReadUnanswered(e)
              ? 0
              : isBusy(e)
                ? Math.min(Math.max(retryAfterMs(e) ?? 0, 1_000 * 2 ** n), RETRY_AFTER_MAX_MS)
                : Math.min(retryAfterMs(e) ?? 1_000 * 2 ** n, RETRY_AFTER_MAX_MS),
        // A tab that comes back to the front reads again whatever it shows that is older than ten seconds: what was
        // decided, released or received in another tab meanwhile is then on this one too. While a tab is not in front
        // its timed reads rest.
        refetchOnWindowFocus: true,
        staleTime: 10_000,
        // An answer equal to the one held keeps the held object, which takes the newer answer's moment of asking.
        structuralSharing: shareKeepingAsked,
      },
      mutations: { retry: false },
    },
  });
  // A change of generation drops what the page held of the old one. After an expiry nothing is read again (every call
  // is refused until the person starts again); after a reset or a start the reads on screen are made afresh.
  followStarting(client);
  followReach(client);
  followClosedTasks(client);
  followPlan(client);
  onGenerationChange((change) => {
    // The new generation's reads are the page's first reads of it, and wait as on opening; after the reader's own reset
    // they keep the wait of reads after an action, so one that never answers ends in something to press.
    if (change.reason !== 'reset') boundReads(false);
    startingOf(client).afterReset = change.reason === 'reset';
    forgetOwnActions(client);
    dropOldGeneration(client, change);
  });
  return client;
}

const isStart = (key: QueryKey) => key[0] === keys.start[0] && key[1] === keys.start[1];

/** A read with no answer in its wait while the page reads the plan of a workspace the reader has just reset. */
const unansweredAfterReset = (client: QueryClient, e: unknown) =>
  startingOf(client).afterReset && e instanceof ApiError && e.code === 'no_answer' && e.status === 0;

/**
 * Whether the application is starting, per store of answers, and who draws from it; and whether the page reads the
 * plan of a workspace the reader has just reset, until the board answers.
 */
const startings = new WeakMap<
  QueryClient,
  { on: boolean; afterReset: boolean; listeners: Set<() => void> }
>();

function startingOf(client: QueryClient) {
  let s = startings.get(client);
  if (!s) startings.set(client, (s = { on: false, afterReset: false, listeners: new Set() }));
  return s;
}

/**
 * The application is starting from the moment a read or the workspace's start answers "not ready", or the board of a
 * workspace the reader has just reset has no answer in its wait, until the board answers. What was read meanwhile may have been read before the plan was there (an empty list of shortages, one not yet
 * analysed): it is read again then.
 */
function followStarting(client: QueryClient): void {
  const s = startingOf(client);
  const set = (on: boolean) => {
    if (s.on === on) return;
    s.on = on;
    s.listeners.forEach((l) => l());
  };
  client.getQueryCache().subscribe((event) => {
    if (event.type !== 'updated') return;
    const { action, query } = event;
    if (
      (action.type === 'failed' || action.type === 'error') &&
      (notReady(action.error) ||
        (query.queryKey[0] === 'board' && unansweredAfterReset(client, action.error)))
    )
      set(true);
    else if (action.type === 'success' && !action.manual && query.queryKey[0] === 'board')
      s.afterReset = false;
    if (action.type === 'success' && !action.manual && query.queryKey[0] === 'board' && s.on) {
      set(false);
      void client.invalidateQueries({ predicate: (q) => !isStart(q.queryKey) && q.queryKey[0] !== 'board' });
    }
  });
}

/** The generation and revision a plan's id names (`pl-6-2`: 6 and 2), or null for any other value. */
export function planOrder(planId: unknown): [number, number] | null {
  const m = typeof planId === 'string' ? /^pl-(\d+)-(\d+)$/.exec(planId) : null;
  return m ? [Number(m[1]), Number(m[2])] : null;
}

/** The context an answer held in the cache carries: its own, or a board's first page's; null when it has none. */
function contextOf(data: unknown): { workspaceId?: unknown; planId?: unknown } | null {
  const d = data as { context?: unknown; pages?: { context?: unknown }[] } | null | undefined;
  const ctx = d?.context ?? d?.pages?.[0]?.context;
  return ctx && typeof ctx === 'object' ? (ctx as { workspaceId?: unknown; planId?: unknown }) : null;
}

/** The context of the newest board answer held, on any tab; null while none has answered. */
function boardContext(client: QueryClient): { workspaceId?: unknown; planId?: unknown } | null {
  let newest = -1;
  let found: { workspaceId?: unknown; planId?: unknown } | null = null;
  for (const query of client.getQueryCache().findAll({ queryKey: ['board'] })) {
    const ctx = contextOf(query.state.data);
    if (!ctx || query.state.dataUpdatedAt <= newest) continue;
    newest = query.state.dataUpdatedAt;
    found = ctx;
  }
  return found;
}

/**
 * What the page reads again once it knows the plan it shows is not the current one: the board's pages, every evidence
 * answer, the release list, each shortage and the next lot's answers.
 */
export function readPlanAgain(client: QueryClient): void {
  void client.invalidateQueries({ queryKey: ['board'] });
  void client.invalidateQueries({ queryKey: ['evidence'] });
  void client.invalidateQueries({ queryKey: keys.releases });
  void client.invalidateQueries({ queryKey: ['shortage'] });
  void client.invalidateQueries({ queryKey: ['next-lot'] });
}

/**
 * A board that is not on the current plan reads again by itself. Every answer names the workspace's current plan in
 * its context; when one of another read (the workflow tasks read every 30 seconds, a shortage, the workspace) names a
 * later plan of the same workspace and generation than the board's newest answer, the plan moved elsewhere (a release,
 * a receipt or a decision in another tab, or by another person): the board, the calendar, the list of shortages and
 * the list of releases are read again, once for that plan. An answer of an earlier or the same plan changes nothing; a
 * later generation is the generation's own change (a reset), which reads everything again; and what the page sets
 * itself (the start's context after the reader's own reset) is not an answer.
 */
function followPlan(client: QueryClient): void {
  let readFor: string | null = null;
  client.getQueryCache().subscribe((event) => {
    if (event.type !== 'updated' || event.action.type !== 'success' || event.action.manual) return;
    const key = event.query.queryKey;
    if (key[0] === 'board' || isStart(key)) return;
    const ctx = contextOf(event.query.state.data);
    const seen = planOrder(ctx?.planId);
    const board = boardContext(client);
    const shown = planOrder(board?.planId);
    if (!ctx || !seen || !board || !shown || ctx.workspaceId !== board.workspaceId) return;
    if (seen[0] !== shown[0] || seen[1] <= shown[1] || readFor === ctx.planId) return;
    readFor = ctx.planId as string;
    void client.invalidateQueries({ queryKey: ['board'] });
    void client.invalidateQueries({ queryKey: ['calendar'] });
    void client.invalidateQueries({ queryKey: keys.shortages });
    void client.invalidateQueries({ queryKey: keys.releases });
  });
}

/** Per store of answers: for each task, the moment the page first held it closed, on the page's count of reads. */
const closedTasks = new WeakMap<QueryClient, Map<string, number>>();

function closedOf(client: QueryClient): Map<string, number> {
  let m = closedTasks.get(client);
  if (!m) closedTasks.set(client, (m = new Map()));
  return m;
}

/**
 * Notes when the page first holds each task closed. The decision that closed it was sent before then, so a read asked
 * after that moment was asked after the decision; a read held from before it, or one already on its way, was not.
 */
function followClosedTasks(client: QueryClient): void {
  client.getQueryCache().subscribe((event) => {
    if (event.type !== 'updated' || event.action.type !== 'success' || event.query.queryKey[0] !== 'tasks')
      return;
    const data = event.query.state.data as Partial<TaskList & TaskEnvelope> | undefined;
    const tasks = data?.items ?? (data?.task ? [data.task] : []);
    const seen = closedOf(client);
    for (const task of tasks) if (!task.open && !seen.has(task.taskId)) seen.set(task.taskId, lastTick());
  });
  onGenerationChange(() => closedOf(client).clear());
}

/**
 * Whether the page holds a read of a closed task's decision (the shortage, or the humidity alert) that was asked after
 * the page first held the task closed, so after the decision was sent. False while the task is not known closed.
 */
export function readSinceClosed(client: QueryClient, taskId: string, read: unknown): boolean {
  const closedAt = closedOf(client).get(taskId);
  return closedAt !== undefined && read !== undefined && askedOf(read) > closedAt;
}

/** The moment the page first held the task closed, or undefined while it has not. */
export const taskClosedAt = (client: QueryClient, taskId: string): number | undefined =>
  closedOf(client).get(taskId);

/** Whether the application is still starting: the board says so, and no part says what it has not read. */
export function useStarting(): boolean {
  const client = useQueryClient();
  const s = startingOf(client);
  const subscribe = useCallback(
    (listener: () => void) => {
      s.listeners.add(listener);
      return () => void s.listeners.delete(listener);
    },
    [s],
  );
  return useSyncExternalStore(
    subscribe,
    () => s.on,
    () => s.on,
  );
}

/** Whether the page is reading the plan of a workspace the reader has just reset (the starting form says so). */
export function useReadingAfterReset(): boolean {
  useStarting();
  return startingOf(useQueryClient()).afterReset;
}

/**
 * Whether the board has answered, or failed, at least once: the shortages beside it are shown from then on, never from
 * an answer read while the application was still starting.
 */
export function useBoardAnsweredOnce(): boolean {
  const cache = useQueryClient().getQueryCache();
  // Told on the same beat as the reads' own results, never while another part draws: the store also speaks as a part's
  // read is set up during its drawing, and a change heard then would redraw this one in the middle of it.
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  const snapshot = useCallback(
    () =>
      cache
        .findAll({ queryKey: ['board'] })
        .some(
          (q) =>
            q.state.data !== undefined ||
            q.state.status === 'error' ||
            (q.state.fetchFailureCount > 0 && !notReady(q.state.fetchFailureReason)),
        ),
    [cache],
  );
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

function dropOldGeneration(client: QueryClient, change: GenerationChange): void {
  void client.cancelQueries();
  if (change.reason === 'expired') {
    client.removeQueries({ predicate: (q) => !isStart(q.queryKey) });
    return;
  }
  if (change.reason === 'ended') {
    // Reset elsewhere: POST /workspace is asked again too, for the new generation's context.
    void client.resetQueries();
    return;
  }
  const context = change.context;
  if (context) client.setQueryData<WorkspaceCreated>(keys.start, (old) => (old ? { ...old, context } : old));
  void client.resetQueries({ predicate: (q) => !isStart(q.queryKey) });
}

export const keys = {
  start: ['workspace', 'start'] as const,
  info: ['workspace', 'info'] as const,
  board: (tab: BoardTab, around?: string) => ['board', tab, around ?? null] as const,
  orderEvidence: (orderId: string) => ['evidence', 'order', orderId] as const,
  part: (partId: string) => ['evidence', 'part', partId] as const,
  shortages: ['shortages'] as const,
  shortage: (id: string) => ['shortage', id] as const,
  releases: ['releases'] as const,
  release: (releaseId: string) => ['release', releaseId] as const,
  ready: ['health', 'ready'] as const,
  resetMutation: ['workspace', 'reset'] as const,
  operation: (operationId: string) => ['operation', operationId] as const,
  audit: (type?: AuditType, subject?: string) => ['audit', type ?? null, subject ?? null] as const,
  importReport: ['import', 'report'] as const,
  retryMissing: ['retry', 'missing'] as const,
  retryOperation: (episodeId: string) => ['retry', 'operation', episodeId] as const,
  retryRefused: (episodeId: string) => ['retry', 'refused', episodeId] as const,
  /** The press of the last "Try again" on this shortage whose answer was lost, kept outside its button. */
  retryLost: (episodeId: string) => ['retry', 'lost', episodeId] as const,
  shipment: (shipmentId: string) => ['shipment', shipmentId] as const,
  /** Whether this page has asked for the analysis of a shortage outside the base workspace, kept with its reads. */
  analysisAsked: (episodeId: string) => ['analysis', 'asked', episodeId] as const,
  /** GET /weather/status: the humidity alert and its decision. */
  weather: ['weather', 'status'] as const,
  productRecord: (episodeId: string, decisionIssueId: string, state: string) =>
    ['productRecord', episodeId, decisionIssueId, state] as const,
  /** GET /tasks: the workflow tasks of the workspace. The start of every task's key, so one name covers them all. */
  tasks: ['tasks'] as const,
  /** GET /tasks/{taskId}: one workflow task. */
  task: (taskId: string) => ['tasks', taskId] as const,
  /** GET /shortages/{episodeId}/sco-runs/latest: the newest run of the shortage's deliveries in Scenario Analysis. */
  scoRun: (episodeId: string) => ['scoRun', episodeId] as const,
};

/**
 * POST /workspace, once per page load; while the application is not ready it asks again every 5 seconds by itself, and
 * after a passing failure it keeps asking for a minute from its first try, as long after each failure as the answer's
 * Retry-After says (up to 30 seconds), else after 2, 4, 8 and then 10 seconds. A start refused because the demo is busy
 * is sent again three times, as START_BUSY_WAIT_MS says. Once the start has failed for good it is sent again only when
 * the person presses Try again: not when a part of the page appears, nor when the tab comes back to the front or the
 * network comes back.
 */
export function useWorkspaceStart() {
  const client = useQueryClient();
  return useQuery({
    queryKey: keys.start,
    queryFn: () => startOrFind(client),
    staleTime: Infinity,
    retryOnMount: false,
    refetchOnWindowFocus: (query) => query.state.status !== 'error',
    refetchOnReconnect: (query) => query.state.status !== 'error',
    retry: (n, e) =>
      notReady(e) ||
      (startRefusal(e) === 'busy' && startOf(client).busy <= START_BUSY_TRIES) ||
      (e instanceof ApiError && e.code === 'workspace_busy' && n < 3) ||
      (startFailedInPassing(e) && Date.now() - startOf(client).firstTry < START_KEEP_ASKING_MS),
    retryDelay: (n, e) => {
      if (startRefusal(e) === 'busy') {
        const s = startOf(client);
        s.waitMs = startBusyWaitMs(s.busy, e instanceof ApiError ? e.retryAfter : null);
        s.nextAt = Date.now() + s.waitMs;
        return s.waitMs;
      }
      return notReady(e)
        ? NOT_READY_RETRY_MS
        : e instanceof ApiError && e.code === 'workspace_busy'
          ? 1_000
          : Math.min(
              retryAfterMs(e) ?? Math.min(START_AGAIN_FIRST_MS * 2 ** n, START_AGAIN_MAX_MS),
              RETRY_AFTER_MAX_MS,
            );
    },
  });
}

/** The workspace's context once POST /workspace has answered (null before). */
export function useContextReady() {
  const start = useWorkspaceStart();
  return start.data?.context ?? null;
}

/** GET /workspace, read once for the time zone and the shelf life. */
/** How often an installation's workspace is read again while its first weather pass or its dashboard is to come. */
export const INFO_AGAIN_MS = 30_000;

export function useWorkspaceInfo() {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.info,
    queryFn: getWorkspace,
    enabled: !!ready,
    staleTime: Infinity,
    // On a first start the weather pass and the dashboard may come after the page opened: read again until both
    // are there, so the contest tasks' rows and the humidity chip follow without a reload.
    refetchInterval: (query) => infoAgainMs(query.state.data),
  });
}

/** When to read the workspace again: on an installation, while its weather pass or its dashboard is to come. */
export function infoAgainMs(d: WorkspaceInfo | undefined): number | false {
  return d && d.mode === 'local' && (!d.humidity || !d.links.biDashboard) ? INFO_AGAIN_MS : false;
}

/**
 * GET /board, a page at a time. With `around`, the first page is the one that holds that order (two rows before it
 * first), and the pages after it follow by cursor.
 */
export function useBoard(tab: BoardTab, around?: string) {
  const ready = useContextReady();
  return useInfiniteQuery({
    queryKey: keys.board(tab, around),
    queryFn: ({ pageParam }) => getBoard({ tab, limit: BOARD_PAGE, cursor: pageParam, around }),
    initialPageParam: undefined as string | undefined,
    getNextPageParam: (last) => last.page.nextCursor ?? undefined,
    enabled: !!ready,
  });
}

/** The data error of the newest board answer, or null when that answer is a plan (or no board read has ended). */
function planErrorOf(cache: QueryCache): ApiError | null {
  let newest = -1;
  let found: ApiError | null = null;
  for (const query of cache.findAll({ queryKey: ['board'] })) {
    const { status, error, dataUpdatedAt, errorUpdatedAt } = query.state;
    const failed = status === 'error' && error instanceof ApiError && error.code === 'data_error';
    const at = failed ? errorUpdatedAt : dataUpdatedAt;
    if (at === 0) continue;
    // At the same moment a failure wins: nothing is offered from a plan that may not stand.
    if (at > newest || (at === newest && failed)) {
      newest = at;
      found = failed ? (error as ApiError) : null;
    }
  }
  return found;
}

/**
 * Whether the plan could not be calculated: the newest board read, on any tab, answered a data error. The error is the
 * plan's state, not one tab's, so the release controls, the shortage line and the panel read it too and offer no
 * figure or approval from an earlier answer until a later read gives a plan again.
 */
export function usePlanError(): ApiError | null {
  const cache = useQueryClient().getQueryCache();
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  const snapshot = useCallback(() => planErrorOf(cache), [cache]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/**
 * The first page of the board as last answered, for the part drawn from `key`: its own answer, else the newest answer of
 * another tab (the summary is the plan's, the same on every tab); undefined while no board read has answered.
 */
export function useBoardAnswerHeld(key: QueryKey): BoardResponse | undefined {
  const cache = useQueryClient().getQueryCache();
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  const hash = JSON.stringify(key);
  const snapshot = useCallback(() => {
    const own = cache.find<InfiniteData<BoardResponse>>({
      queryKey: JSON.parse(hash) as QueryKey,
      exact: true,
    });
    if (own?.state.data) return own.state.data.pages[0];
    let newest: BoardResponse | undefined;
    let at = -1;
    for (const query of cache.findAll({ queryKey: ['board'] })) {
      const data = query.state.data as InfiniteData<BoardResponse> | undefined;
      if (!data?.pages.length || query.state.dataUpdatedAt <= at) continue;
      at = query.state.dataUpdatedAt;
      newest = data.pages[0];
    }
    return newest;
  }, [cache, hash]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/**
 * GET /orders/{orderId}/evidence for the selected order, or nothing while no order is selected. Each order has its own
 * entry in the cache, so an answer for an order selected earlier never shows as the answer for the order selected now.
 */
export function useOrderEvidence(orderId: string | null) {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.orderEvidence(orderId ?? ''),
    queryFn: () => getOrderEvidence(orderId!),
    enabled: !!ready && !!orderId,
  });
}

/** GET /parts/{partId} for one part, or nothing while no part is named. */
export function usePart(partId: string | null) {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.part(partId ?? ''),
    queryFn: () => getPart(partId!),
    enabled: !!ready && !!partId,
  });
}

/** How often the list of shortages is read again while a decision issue in it is being raised, analysed or decided. */
export const SHORTAGES_POLL_MS = 2_000;

/**
 * GET /shortages, read again while one of its decision issues is in the product (raising, analysing or deciding), so
 * the board's line under a shortage moves on with it, as after "Try again".
 */
/**
 * The shortages as the page shows them: an issue the reader has moved himself (a choice sent, "Try again") reads in its
 * new state from the press, through every read, until it moves on.
 */
function useShownShortages() {
  const client = useQueryClient();
  const version = useOwnVersion();
  // A new function each time the reader's actions change, so the answer held is shown again through it.
  return useMemo(() => {
    void version;
    return (answer: ShortageList): ShortageList => {
      const items = answer.items.map((s) => shownIssue(client, s));
      return items.every((s, i) => s === answer.items[i]) ? answer : { ...answer, items };
    };
  }, [client, version]);
}

/** One shortage as the page shows it, in the same way. */
function useShownShortage() {
  const client = useQueryClient();
  const version = useOwnVersion();
  return useMemo(() => {
    void version;
    return (answer: ShortageDetail): ShortageDetail => {
      const shortage = shownIssue(client, answer.shortage);
      return shortage === answer.shortage ? answer : { ...answer, shortage };
    };
  }, [client, version]);
}

export function useShortages() {
  const ready = useContextReady();
  const select = useShownShortages();
  return useQuery({
    queryKey: keys.shortages,
    queryFn: () => listShortages(),
    structuralSharing: false,
    select,
    enabled: !!ready,
    // As shown: a choice the reader has sent is followed until the issue moves on.
    refetchInterval: (query) =>
      (query.state.data ? select(query.state.data) : undefined)?.items.some((s) => {
        const state = s.decisionIssue?.state;
        return !!state && POLLING_STATES.includes(state);
      })
        ? SHORTAGES_POLL_MS
        : false,
  });
}

/** Seconds between reads while an analysis or a decision is in the product, from the last operation seen. */
const pollSeconds = new Map<string, number>();

export function shortagePollMs(
  query: { state: { data?: ShortageDetail } },
  episodeId: string,
): number | false {
  const state = query.state.data?.shortage.decisionIssue?.state;
  if (!state || !POLLING_STATES.includes(state)) return false;
  return Math.max(1, pollSeconds.get(episodeId) ?? 1) * 1000;
}

/**
 * GET /shortages/{episodeId}, read again every pollAfterSeconds while the decision issue is raising, analysing or
 * deciding.
 */
export function useShortage(episodeId: string) {
  const ready = useContextReady();
  const select = useShownShortage();
  return useQuery({
    queryKey: keys.shortage(episodeId),
    queryFn: () => getShortage(episodeId),
    structuralSharing: false,
    select,
    enabled: !!ready,
    staleTime: 0,
    // A shortage the plan no longer has (a receipt closed it) is not asked for again on a timer.
    refetchInterval: (query) =>
      query.state.error instanceof ApiError && query.state.error.status === 404
        ? false
        : shortagePollMs({ state: { data: query.state.data && select(query.state.data) } }, episodeId),
  });
}

/**
 * GET /shortages/{episodeId} read in the background, for the board's line under a shortage: the same answer the
 * shortage view reads, from the same cache, but never read again on a timer here.
 */
export function useShortageInBackground(episodeId: string, enabled = true) {
  const ready = useContextReady();
  const select = useShownShortage();
  return useQuery({
    queryKey: keys.shortage(episodeId),
    queryFn: () => getShortage(episodeId),
    structuralSharing: false,
    select,
    enabled: !!ready && enabled,
  });
}

/** How often the workflow tasks are asked again while their view is open, and elsewhere for the header's count. */
export const TASKS_VIEW_MS = 5_000;
export const TASKS_COUNT_MS = 30_000;

/**
 * GET /tasks, asked again every `everyMs` while it is drawn: every 5 seconds on the workflow view, every 30 elsewhere,
 * for the header's count of open tasks. One read for both, so the count and the list never disagree. Each of the
 * reader's own actions that can move a task names it among its reads, and it is asked again after the action's answer.
 */
export function useTasks(everyMs: number = TASKS_COUNT_MS) {
  const ready = useContextReady();
  return useQuery<TaskList>({
    queryKey: keys.tasks,
    queryFn: () => listTasks(),
    enabled: !!ready,
    staleTime: 0,
    refetchInterval: everyMs,
  });
}

/** GET /tasks/{taskId}, asked again every 5 seconds while the task is drawn. */
export function useTask(taskId: string) {
  const ready = useContextReady();
  return useQuery<TaskEnvelope>({
    queryKey: keys.task(taskId),
    queryFn: () => getTask(taskId),
    enabled: !!ready && taskId !== '',
    staleTime: 0,
    // A number that names no task of this workspace stays so: it is not asked again and again.
    refetchInterval: (query) =>
      query.state.error instanceof ApiError && query.state.error.status === 404 ? false : TASKS_VIEW_MS,
  });
}

/** While a release waits for its packing task, the page reads it again this often until the task is made. */
export const PENDING_READ_MS = 5_000;

/** Where the installation sends packing tasks: the product's workflow, or Contrast's own table; null while unknown. */
export type PackingRoute = 'workflow' | 'table' | null;

/** The packing route the readiness answer's mode check names, or null before it has answered. */
export const packingRouteOf = (ready: Ready | undefined): PackingRoute =>
  ready?.checks.find((c) => c.id === 'mode')?.mode?.packingRoute ?? null;

/**
 * Where this installation sends packing tasks, from GET /health/ready (read only when `enabled`, at most once a
 * minute): only Contrast's own table keeps a packing list with no product task.
 */
export function usePackingRoute(enabled = true): PackingRoute {
  const q = useQuery({ queryKey: keys.ready, queryFn: getReady, staleTime: 60_000, enabled });
  return packingRouteOf(q.data);
}

/**
 * The packing route of one task: the route its release's answer gives, else the installation's from the readiness
 * answer (an older installation's release does not say it).
 */
export const routeOfTask = (task: PackingTask, route: PackingRoute): PackingRoute => task.route ?? route;

/** Whether the readiness answer is needed to tell a task's route: an open task with no product id whose answer omits it. */
export const needsReadyRoute = (task: PackingTask): boolean =>
  task.state === 'open' && !task.workflowTaskId && !task.route;

/**
 * Whether a release's packing task is still being made in the product: pending, or open on the product's route before
 * the product has given its workflow task id. The page reads the release again meanwhile.
 */
export const packingBeingMade = (task: PackingTask, route: PackingRoute): boolean =>
  task.state === 'pending' ||
  (task.state === 'open' && !task.workflowTaskId && routeOfTask(task, route) === 'workflow');

/** Where one release stands: its own state and its packing task's. Two reads that differ here show different things. */
const standing = (r: Release) =>
  [r.state, r.packingTask.state, r.packingTask.workflowTaskId ?? '', r.packingStartedAt ?? ''].join('|');

/** A release with the standing of a newer read of it (its state, its packing task, the start and the cancel). */
const withStanding = (r: Release, newer: Release): Release => ({
  ...r,
  state: newer.state,
  packingTask: newer.packingTask,
  packingStartedAt: newer.packingStartedAt,
  cancelledAt: newer.cancelledAt,
});

/**
 * A release's answer as the page keeps it: where the release held was given a standing read after this answer was asked
 * for (by a list asked for later), that newer standing stays, with its own moment, so an answer that arrives late never
 * takes the page back to an earlier state.
 */
function keepNewerRelease(held: ReleaseEnvelope | undefined, answer: ReleaseEnvelope): ReleaseEnvelope {
  if (!held || held.release.releaseId !== answer.release.releaseId) return answer;
  const heldAt = askedOfPart(held, held.release);
  if (heldAt <= askedOf(answer) || standing(held.release) === standing(answer.release)) return answer;
  return stamp(
    { ...answer, release: stamp(withStanding(answer.release, held.release), heldAt) },
    askedOf(answer),
  );
}

/** The mirror for the list: each release the list holds with a standing read after this answer was asked keeps it. */
function keepNewerReleases(held: ReleaseList | undefined, answer: ReleaseList): ReleaseList {
  if (!held) return answer;
  const at = askedOf(answer);
  const newer = new Map<string, { release: Release; at: number }>();
  for (const r of held.items) {
    const heldAt = askedOfPart(held, r);
    if (heldAt > at) newer.set(r.releaseId, { release: r, at: heldAt });
  }
  let kept = false;
  const items = answer.items.map((r) => {
    const n = newer.get(r.releaseId);
    if (!n || standing(n.release) === standing(r)) return r;
    kept = true;
    return stamp(withStanding(r, n.release), n.at);
  });
  return kept ? stamp({ ...answer, items }, at) : answer;
}

/** Whether any release of the newer list stands otherwise than in the older one, or is new to it. */
function releasesMoved(before: ReleaseList | undefined, now: ReleaseList): boolean {
  if (!before) return false;
  const old = new Map(before.items.map((r) => [r.releaseId, standing(r)]));
  return now.items.some((r) => old.get(r.releaseId) !== standing(r));
}

/**
 * GET /releases. A list that shows a release standing otherwise than before (its packing task made, packing started,
 * the release cancelled) makes the board read again, so its Released rows say what the banner says. While a release
 * that stands waits for its packing task, the list is read again until the task is made.
 */
/**
 * What the cache holds under one key, read without asking: a subscription to the cache, as the plan's error is read,
 * and not an observer of the query. It never fetches, so it makes no read of its own, changes nothing about when the
 * views that do ask read again, and lends the query no options of its own (an observer without a function would).
 */
function useHeld<T>(queryKey: QueryKey): T | undefined {
  const client = useQueryClient();
  const cache = client.getQueryCache();
  const hash = hashKey(queryKey);
  const subscribe = useCallback(
    (changed: () => void) =>
      cache.subscribe((event) => {
        if (event.query.queryHash === hash) changed();
      }),
    [cache, hash],
  );
  const snapshot = useCallback(() => cache.get<T>(hash)?.state.data, [cache, hash]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/**
 * Whether a receipt is recorded in this workspace, as the page already holds it: a shortage it has read lists one of
 * this generation's receipts. Read without asking, as above; the tour's seventh card follows it.
 */
export function useHeldReceipt(): boolean {
  const cache = useQueryClient().getQueryCache();
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  const snapshot = useCallback(
    () =>
      cache
        .findAll({ queryKey: ['shortage'] })
        .some((q) => ((q.state.data as ShortageDetail | undefined)?.evidence?.receipts?.length ?? 0) > 0),
    [cache],
  );
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/** Subscribes to the store of answers and to the reader's actions, for what is read from both without asking. */
function useHeldSubscription() {
  const client = useQueryClient();
  const version = useOwnVersion();
  const cache = client.getQueryCache();
  // Told on the same beat as the reads' own results, so a part never draws a hold's end beside the answer before it.
  const subscribe = useCallback(
    (changed: () => void) => cache.subscribe(notifyManager.batchCalls(changed)),
    [cache],
  );
  return { client, cache, subscribe, version };
}

/** A shortage as the page shows it, and whether what it shows of it is held back after the reader's own change. */
export interface HeldShortage {
  shortage: Shortage | undefined;
  /** The answer it comes from was read before the reader's own receipt, release or reset: it is the state before. */
  held: boolean;
  /**
   * The shortage view shows the evidence changed in place of the Decide row: the proposal it shows is one kept after
   * the evidence moved, or its answer says the evidence changed.
   */
  changed: boolean;
  /** The detail the shortage view draws, where it is open on this shortage. */
  shown: ShortageDetail | undefined;
  /** The shortage view is open on it but draws no shortage (its loading or error form). */
  unread: boolean;
}

/**
 * A shortage as the page last read it, without asking: the one named, or else the first of the list. Where the shortage
 * view is open on it, what the view shows is taken, the proposal it kept included, so what is said of the view is what
 * it draws. Elsewhere the list and the shortage's own answer are both held; whichever was asked for last is taken, so
 * the board never goes back to an older line after the view has shown a newer one. The reader's own move of its issue
 * is shown from the press.
 */
export function useHeldShortage(episodeId: string | null): HeldShortage {
  const { client, cache, subscribe, version } = useHeldSubscription();
  const listedId = useSyncExternalStore(
    subscribe,
    () => cache.get<ShortageList>(hashKey(keys.shortages))?.state.data?.items[0]?.episodeId,
  );
  const id = episodeId ?? listedId ?? null;
  const view = useShownShortageOf(client, id);
  const pick = useCallback(() => {
    void version;
    if (!id) return { from: null, shortage: undefined };
    if (view?.detail) return { from: keys.shortage(id), shortage: view.detail.shortage };
    const list = cache.get<ShortageList>(hashKey(keys.shortages));
    const fromList = list?.state.data?.items.find((s) => s.episodeId === id);
    const detail = cache.get<ShortageDetail>(hashKey(keys.shortage(id)));
    const fromDetail = detail?.state.data?.shortage;
    // Two reads of one shortage may answer in another order than they were asked: the one asked for last is taken. An
    // answer set by hand (a test's) was asked for at no time the page knows: it counts as the oldest.
    const order = (data: object | undefined) => askedOf(data);
    const useDetail =
      !!fromDetail && !!detail && (!fromList || !list || order(detail.state.data) >= order(list.state.data));
    const shortage = useDetail ? fromDetail : fromList;
    return {
      from: useDetail ? keys.shortage(id) : keys.shortages,
      shortage: shortage ? shownIssue(client, shortage) : undefined,
    };
  }, [cache, client, id, version, view]);
  const shortage = useSyncExternalStore(
    subscribe,
    () => pick().shortage,
    () => pick().shortage,
  );
  const held = useSyncExternalStore(
    subscribe,
    () => isHeld(client, pick().from),
    () => false,
  );
  return {
    shortage,
    held,
    changed: !!view?.detail && (view.kept || view.detail.evidence.evidenceChanged),
    shown: view?.detail ?? undefined,
    unread: !!view && !view.detail,
  };
}

/** Whether a read is held back after the reader's own change (a decision's hold is shown through its move). */
function isHeld(client: QueryClient, key: QueryKey | null): boolean {
  if (!key) return false;
  const holder = holderOf(client, key);
  return !!holder && holder.kind !== 'decision';
}

/**
 * What the page already holds of the shortages and the releases, read without asking (the tour's words follow it): the
 * releases with the one the reader's own approval or cancel answered, and whether the list is held back otherwise.
 */
export function useHeldWork(): {
  shortages: ShortageList | undefined;
  releases: ReleaseList | undefined;
  releasesHeld: boolean;
} {
  const { client, cache, subscribe, version } = useHeldSubscription();
  const releases = useSyncExternalStore(
    subscribe,
    useCallback(() => {
      void version;
      const list = cache.get<ReleaseList>(hashKey(keys.releases))?.state.data;
      return list ? shownReleases(client, list, keys.releases) : undefined;
    }, [cache, client, version]),
  );
  const releasesHeld = useSyncExternalStore(subscribe, () =>
    isHeld(client, keys.releases) ? !releasesAnswered(client, keys.releases) : false,
  );
  return { shortages: useHeld<ShortageList>(keys.shortages), releases, releasesHeld };
}

/**
 * How many orders due now today's release would take, from the board's newest answer the page already holds; undefined
 * before the board has answered, and held while that answer was read before the reader's own change.
 */
export function useHeldTodaysRelease(): { orders: number | undefined; held: boolean } {
  type BoardPages = { pages: Awaited<ReturnType<typeof getBoard>>[] };
  // Every tab's answer carries the same summary: the one answered last is taken (after a release the board shows its
  // Released tab, read anew, while the tab of orders due now is not read again until it is shown).
  const { client, cache, subscribe, version } = useHeldSubscription();
  const newest = useCallback(() => {
    void version;
    let found: { at: number; orders: number; key: QueryKey } | undefined;
    for (const q of cache.findAll({ queryKey: ['board'] })) {
      const orders = (q.state.data as BoardPages | undefined)?.pages[0]?.summary.todaysRelease.orders;
      if (orders !== undefined && (!found || q.state.dataUpdatedAt > found.at))
        found = { at: q.state.dataUpdatedAt, orders, key: q.queryKey };
    }
    return found;
  }, [cache, version]);
  const orders = useSyncExternalStore(subscribe, () => newest()?.orders);
  // Held while the board's orders line says "Planning again.": while the board draws that line it says so itself, from
  // the one read it draws it from, so another read of the board that stalls never holds it; off the board, its newest
  // answer.
  const ordersLine = useOrdersLinePlanning(client);
  const newestHeld = useSyncExternalStore(subscribe, () => isHeld(client, newest()?.key ?? null));
  return { orders, held: ordersLine ?? newestHeld };
}

/**
 * Whether an order is short, from the answer for it the page already holds; undefined before it is read, null while
 * that answer was read before the reader's own change.
 */
export function useHeldOrderShort(orderId: string | null): boolean | null | undefined {
  const evidence = useHeld<Awaited<ReturnType<typeof getOrderEvidence>>>(keys.orderEvidence(orderId ?? ''));
  const { client, subscribe } = useHeldSubscription();
  const held = useSyncExternalStore(subscribe, () =>
    orderId ? isHeld(client, keys.orderEvidence(orderId)) : false,
  );
  if (!orderId || !evidence) return undefined;
  if (held) return null;
  return evidence.order.state === 'short' || evidence.order.state === 'no_lasting_stock';
}

/**
 * The held form of what the release list feeds, or null: from the reader's own receipt, release, cancel or reset until
 * the list is read again, unless every such action's answer carries the release it changed. A packing press holds only
 * what is said of its own release's packing task (`only`), beside the control that shows its own saving line.
 */
export function useReleasesHeld(): {
  line: string;
  only: string | null;
  /** The action's own line, for a part with no "Read again" beside it: the line that names it is drawn only there. */
  plain: string;
  unread: boolean;
} | null {
  const { client, subscribe } = useHeldSubscription();
  const line = useSyncExternalStore(subscribe, () => {
    const holder = holderOf(client, keys.releases);
    return holder && holder.kind !== 'decision' && !releasesAnswered(client, keys.releases) ? holder : null;
  });
  // The list's read failed, or had no answer in time, after the action: it says so, and "Read again" asks once more.
  const unread = useHeldUnread(keys.releases);
  return useMemo(() => {
    if (!line) return null;
    const own =
      line.kind === 'other' ? line.reads.find((k) => k[0] === 'release' && k.length === 2) : undefined;
    return {
      line: unread ? Words.HELD_UNREAD : line.line,
      only: own ? String(own[1]) : null,
      plain: line.line,
      unread,
    };
  }, [line, unread]);
}

/** The releases as the page shows them: with the release the reader's own approval or cancel answered, until read. */
function useShownReleases() {
  const client = useQueryClient();
  const version = useOwnVersion();
  return useMemo(() => {
    void version;
    return (answer: ReleaseList): ReleaseList => shownReleases(client, answer, keys.releases);
  }, [client, version]);
}

export function useReleases() {
  const ready = useContextReady();
  const client = useQueryClient();
  const select = useShownReleases();
  return useQuery({
    queryKey: keys.releases,
    select,
    queryFn: async () => {
      const before = client.getQueryData<ReleaseList>(keys.releases);
      // A release's own read that was asked for after this list, and answered first, has written its standing into
      // the list meanwhile: that standing is kept.
      const read = await listReleases();
      const answer = keepNewerReleases(client.getQueryData<ReleaseList>(keys.releases), read);
      const at = askedOf(answer);
      if (releasesMoved(before, answer)) {
        // Each release already read takes the newer standing at once, so a packing list opened next says the same; but
        // only from a list asked for after the release's own answer, so an earlier state is never written back. The
        // copy keeps the moment of the release's own read, so it never counts as an answer after the reader's action.
        for (const r of answer.items) {
          const key = keys.release(r.releaseId);
          const held = client.getQueryData<ReleaseEnvelope>(key);
          if (held && standing(held.release) !== standing(r) && askedOfPart(held, held.release) < at)
            client.setQueryData(
              key,
              stamp({ ...held, release: stamp(withStanding(held.release, r), at) }, askedOf(held)),
            );
        }
        void client.invalidateQueries({ queryKey: ['board'] });
        void client.invalidateQueries({ queryKey: ['calendar'] });
      }
      return answer;
    },
    enabled: !!ready,
    refetchInterval: (query) => {
      const route = packingRouteOf(client.getQueryData<Ready>(keys.ready));
      return query.state.data?.items.some(
        (r) => r.state === 'released' && packingBeingMade(r.packingTask, route),
      )
        ? PENDING_READ_MS
        : false;
    },
  });
}

/**
 * GET /releases/{releaseId}: one release with its manifest, or nothing while no id is named. An id of a generation before the page's
 * own (an address kept from before a reset) is never asked for: it cannot be in this workspace.
 */
export function useRelease(releaseId: string | null) {
  const ctx = useContextReady();
  const g = releaseId ? releaseGeneration(releaseId) : null;
  const older = ctx !== null && g !== null && g < ctx.generation;
  const client = useQueryClient();
  const version = useOwnVersion();
  const key = keys.release(releaseId ?? '');
  const hash = hashKey(key);
  // As shown: the release the reader's own cancel or start answered, until the release is read again.
  const select = useMemo(() => {
    void version;
    return (answer: ReleaseEnvelope): ReleaseEnvelope =>
      shownRelease(client, answer, JSON.parse(hash) as QueryKey);
  }, [client, version, hash]);
  return useQuery({
    queryKey: key,
    select,
    queryFn: async () => {
      // A list asked for after this read, and answered first, has written its newer standing into the release held:
      // that standing is kept.
      const read = await getRelease(releaseId!);
      const answer = keepNewerRelease(client.getQueryData<ReleaseEnvelope>(keys.release(releaseId!)), read);
      // A release that stands otherwise than the list says (its packing task made, packing started, cancelled): every
      // view that shows it reads again, so the banner and the board never say "pending" while this one says "open".
      const list = client.getQueryData<ReleaseList>(keys.releases);
      const listed = list?.items.find((r) => r.releaseId === answer.release.releaseId);
      if (list && listed && standing(listed) !== standing(answer.release)) {
        // The list takes this newer standing at once, so the banner says the same when it is next drawn, unless the
        // list was asked for after this read (an earlier state is never written back); the copy keeps the list's own
        // moment, so it never counts as an answer after the reader's action. The list and the board are read again.
        if (askedOfPart(list, listed) < askedOf(answer))
          client.setQueryData<ReleaseList>(
            keys.releases,
            stamp(
              {
                ...list,
                items: list.items.map((r) =>
                  r.releaseId === answer.release.releaseId
                    ? stamp(withStanding(r, answer.release), askedOf(answer))
                    : r,
                ),
              },
              askedOf(list),
            ),
          );
        void client.invalidateQueries({ queryKey: keys.releases });
        void client.invalidateQueries({ queryKey: ['board'] });
        void client.invalidateQueries({ queryKey: ['calendar'] });
      }
      return answer;
    },
    enabled: !!ctx && !!releaseId && !older,
  });
}

/** GET /health/ready: the installation's stages and checks; read again at most once a minute. */
export function useReady() {
  return useQuery({ queryKey: keys.ready, queryFn: getReady, staleTime: 60_000 });
}

/** Whether a reset is in flight: every button that changes something is off until it answers. */
export function useResetting(): boolean {
  return useIsMutating({ mutationKey: keys.resetMutation }) > 0;
}

const subscribeExpired = (changed: () => void) => onGenerationChange(() => changed());

/** Whether the workspace has expired: the page then shows only the notice and its "Start again". */
export function useWorkspaceExpired(): boolean {
  return useSyncExternalStore(subscribeExpired, workspaceExpired, workspaceExpired);
}

/** Calls the listener on every change of generation, for as long as the component is on the page. */
export function useGenerationChange(listener: (change: GenerationChange) => void): void {
  const onChange = useEffectEvent(listener);
  useEffect(() => onGenerationChange((change) => onChange(change)), []);
}

/**
 * A fresh workspace once the one the page showed is gone: sent by the page itself as soon as it learns so, and again by
 * "Start again" when that start was refused. A refusal because the demo is busy is waited out as the page's first start
 * waits one out (START_BUSY_TRIES more tries, as Retry-After says); the page then starts from the new context.
 */
export function useStartAgain() {
  const client = useQueryClient();
  return useMutation({
    mutationFn: () => startAgain(),
    retry: (n, e) => startRefusal(e) === 'busy' && n < START_BUSY_TRIES,
    retryDelay: (n, e) => startBusyWaitMs(n + 1, e instanceof ApiError ? e.retryAfter : null),
    onSuccess: (answer) => {
      noteStart(client, answer, true);
      client.setQueryData(keys.start, answer);
    },
  });
}

/** After an analysis, a choice or "Try again" was accepted: the shortage, the list and the workflow tasks are read again. */
function afterOperation(client: QueryClient, episodeId: string, answer: OperationEnvelope) {
  pollSeconds.set(episodeId, answer.operation.pollAfterSeconds);
  void client.invalidateQueries({ queryKey: keys.shortage(episodeId) });
  void client.invalidateQueries({ queryKey: ['calendar'] });
  void client.invalidateQueries({ queryKey: keys.shortages });
  void client.invalidateQueries({ queryKey: keys.tasks });
}

export function useAnalyse(episodeId: string) {
  const client = useQueryClient();
  return useMutation({
    mutationFn: (action: Action) => {
      // Noted as the request goes out, so nothing says "Analysing" before it was asked.
      client.setQueryData(keys.analysisAsked(episodeId), true);
      return analyseShortage(episodeId, action);
    },
    onSuccess: (answer) => afterOperation(client, episodeId, answer),
  });
}

/**
 * Whether an analysis of this shortage was asked for, or comes by itself: in the base workspace the plan raises it; in
 * any other the page asks for it (on opening the shortage view, or Refresh). Until then nothing says "Analysing".
 */
export function useAnalysisAsked(detail: ShortageDetail | null | undefined): boolean {
  const episodeId = detail?.shortage.episodeId ?? '';
  const client = useQueryClient();
  const { data } = useQuery<boolean>({
    queryKey: keys.analysisAsked(episodeId),
    queryFn: () => client.getQueryData<boolean>(keys.analysisAsked(episodeId)) ?? false,
    enabled: false,
    initialData: false,
    staleTime: Infinity,
  });
  return !detail || detail.context.kind === 'base' || !!detail.shortage.decisionIssue || data === true;
}

/**
 * "Try again" on a decision that failed. An accepted retry is followed as an analysis is: the shortage and the list are
 * read again. A 404 is the route missing on an older installation only when the shortage still reads with the same
 * failed decision issue; that is kept, so the button is not offered again in this workspace.
 */
export function useRetry(episodeId: string) {
  const client = useQueryClient();
  return useMutation({
    // From the press the failed issue reads as being raised again, until the product's issue moves on.
    onMutate: ({ request }: { request: RetryRequest; action: Action }) => {
      client.setQueryData(keys.retryRefused(episodeId), null);
      client.setQueryData(keys.retryLost(episodeId), null);
      return pressOwnAction(client, {
        kind: 'decision',
        line: Words.PLANNING_AGAIN,
        reads: [['calendar'], keys.shortage(episodeId), keys.shortages, keys.tasks],
        // A kept choice is sent once more (saved again); otherwise the issue is raised again.
        move: {
          issueId: request.decisionIssueId,
          from: 'failed',
          to: client.getQueryData<ShortageDetail>(keys.shortage(episodeId))?.shortage.decisionIssue?.chosen
            ? 'deciding'
            : 'raising',
        },
        tells: [keys.shortage(episodeId)],
        settle: issueMoved(episodeId, request.decisionIssueId, 'failed'),
      });
    },
    mutationFn: ({ request, action }: { request: RetryRequest; action: Action }) => {
      client.setQueryData(keys.retryOperation(episodeId), null);
      return retryShortage(episodeId, request, action);
    },
    onSuccess: (answer, _v, pressed) => {
      answerOwnAction(client, pressed);
      client.setQueryData(keys.retryOperation(episodeId), answer.operation.operationId);
      afterOperation(client, episodeId, answer);
    },
    onError: async (error, { request, action }, pressed) => {
      // A lost answer is no refusal: the issue stays shown as raised until the shortage, read again, says whether the
      // product took it. The press and its key are kept outside the button, which is drawn anew once the issue reads
      // failed again, so a press after it sends the same key.
      if (isLost(error)) {
        if (pressed !== undefined) {
          const kept: RetryLost = { pressed, action };
          client.setQueryData(keys.retryLost(episodeId), kept);
        }
        lostOwnAction(client, pressed);
        void client.invalidateQueries({ queryKey: ['calendar'] });
        void client.invalidateQueries({ queryKey: keys.shortages });
        return;
      }
      // The refusal is kept outside the button, which is drawn again once the issue reads failed again.
      client.setQueryData(keys.retryRefused(episodeId), error);
      if (pressed !== undefined) dropOwnAction(client, pressed);
      if (error instanceof ApiError && error.status === 404) {
        const now = await client
          .fetchQuery({
            queryKey: keys.shortage(episodeId),
            queryFn: () => getShortage(episodeId),
            staleTime: 0,
          })
          .catch(() => null);
        const issue = now?.shortage.decisionIssue;
        if (issue?.decisionIssueId === request.decisionIssueId && issue.state === 'failed')
          client.setQueryData(keys.retryMissing, true);
      } else void client.invalidateQueries({ queryKey: keys.shortage(episodeId) });
      void client.invalidateQueries({ queryKey: ['calendar'] });
      void client.invalidateQueries({ queryKey: keys.shortages });
    },
  });
}

/**
 * The operation of the last accepted "Try again" on this shortage, kept while the view moves through raising and
 * analysing, so a new failure can be read with the sentence of what failed.
 */
export function useRetryOperationId(episodeId: string): string | null {
  const q = useQuery({
    queryKey: keys.retryOperation(episodeId),
    queryFn: () => null as string | null,
    enabled: false,
    staleTime: Infinity,
  });
  return q.data ?? null;
}

/**
 * The last refusal of "Try again" on this shortage, kept outside its button: from the press the issue reads as being
 * raised, so the button is drawn again only once a refusal has taken that back.
 */
export function useRetryRefused(episodeId: string): unknown {
  const q = useQuery({
    queryKey: keys.retryRefused(episodeId),
    queryFn: () => null as unknown,
    enabled: false,
    staleTime: Infinity,
  });
  return q.data ?? null;
}

/** A "Try again" whose answer was lost: its press on the page's count, and the key it was sent with. */
export interface RetryLost {
  pressed: number;
  action: Action;
}

/** The last "Try again" on this shortage whose answer was lost, or null. */
export function useRetryLost(episodeId: string): RetryLost | null {
  const q = useQuery({
    queryKey: keys.retryLost(episodeId),
    queryFn: () => null as RetryLost | null,
    enabled: false,
    staleTime: Infinity,
  });
  return q.data ?? null;
}

/** Whether this installation answered "Try again" as an address it does not have. */
export function useRetryMissing(): boolean {
  const q = useQuery({
    queryKey: keys.retryMissing,
    queryFn: () => false,
    enabled: false,
    staleTime: Infinity,
  });
  return q.data === true;
}

/** The key every press of a choice on one shortage is made under, wherever on the page it was pressed. */
export const decideKey = (episodeId: string) => ['decide', episodeId] as const;

export function useDecide(episodeId: string) {
  const client = useQueryClient();
  return useMutation({
    mutationKey: decideKey(episodeId),
    // From the press the page holds his choice: what it shows of this shortage says the decision is being saved, before
    // any answer, and every read after says so until the issue moves on. A refusal takes it back.
    onMutate: ({ request }: { request: DecideRequest; action: Action }) =>
      pressOwnAction(client, {
        kind: 'decision',
        line: Words.PLANNING_AGAIN,
        reads: [
          ['calendar'],
          keys.shortage(episodeId),
          keys.shortages,
          ['productRecord', episodeId],
          ['audit'],
          keys.tasks,
        ],
        move: { issueId: request.decisionIssueId, from: 'awaiting_decision', to: 'deciding' },
        tells: [keys.shortage(episodeId)],
        settle: issueMoved(episodeId, request.decisionIssueId, 'awaiting_decision', 'deciding'),
      }),
    mutationFn: ({ request, action }: { request: DecideRequest; action: Action }) =>
      decideShortage(episodeId, request, action),
    onError: (e, _v, pressed) => {
      if (pressed === undefined) return;
      // A lost answer is no refusal: the decision stays shown as being saved until the shortage, read again, says
      // whether it was recorded.
      if (isLost(e)) {
        lostOwnAction(client, pressed);
        afterDecision(client, episodeId);
      } else dropOwnAction(client, pressed);
    },
    onSuccess: (answer, _v, pressed) => {
      answerOwnAction(client, pressed);
      afterOperation(client, episodeId, answer);
      afterDecision(client, episodeId);
    },
  });
}

/** What a decision moves besides the shortage and the list: the board, the evidence, the product's record, the audit. */
function afterDecision(client: QueryClient, episodeId: string) {
  void client.invalidateQueries({ queryKey: keys.shortage(episodeId) });
  void client.invalidateQueries({ queryKey: keys.shortages });
  void client.invalidateQueries({ queryKey: ['board'] });
  void client.invalidateQueries({ queryKey: ['calendar'] });
  void client.invalidateQueries({ queryKey: ['evidence'] });
  void client.invalidateQueries({ queryKey: ['productRecord', episodeId] });
  void client.invalidateQueries({ queryKey: ['audit'] });
  void client.invalidateQueries({ queryKey: keys.tasks });
}

/**
 * After a lost answer about a decision issue: not done while the shortage, read since, still shows that issue in the
 * state the action started from; done once it shows the issue past `passing` too (a choice reads "deciding" while it is
 * being saved, and is recorded only once it reads past it); undefined while it cannot tell yet.
 */
const issueMoved =
  (episodeId: string, issueId: string, from: string, passing?: string) =>
  (client: QueryClient, since: number): boolean | undefined => {
    const detail = readSince<ShortageDetail>(client, keys.shortage(episodeId), since);
    if (!detail) return undefined;
    const issue = detail.shortage.decisionIssue;
    if (!issue || issue.decisionIssueId !== issueId) return true;
    if (issue.state === from) return false;
    return issue.state === passing ? undefined : true;
  };

/** The release as one read since `since` gives it, its own read first, else the list's; undefined while none has. */
function releaseSince(client: QueryClient, releaseId: string, since: number): Release | null | undefined {
  const own = readSince<ReleaseEnvelope>(client, keys.release(releaseId), since);
  if (own) return own.release;
  const list = readSince<ReleaseList>(client, keys.releases, since);
  return list ? (list.items.find((r) => r.releaseId === releaseId) ?? null) : undefined;
}

export function usePreview() {
  return useMutation({ mutationFn: previewRelease });
}

/** The reads a new plan can move (a release or its cancelling, a receipt, a plan made again, a reset). */
export const PLAN_READS: readonly QueryKey[] = [
  ['board'],
  ['calendar'],
  ['evidence'],
  keys.releases,
  ['release'],
  keys.shortages,
  ['shortage'],
  ['next-lot'],
  ['audit'],
  keys.tasks,
];

/** A press that moves the plan: every part fed by its reads says "Planning again." until each has answered again. */
export const planPress = (more?: Partial<OwnPress>): OwnPress => ({
  kind: 'plan',
  line: Words.PLANNING_AGAIN,
  reads: PLAN_READS,
  ...more,
});

/**
 * The hooks of a press of the reader's own: held from the press, answered (the reads are then asked again), or dropped
 * when refused, which shows the state before again. A lost answer is no refusal: the hold stays, the reads are asked
 * again (`after`), and the page shows what they say was done.
 */
function ownPress<V>(client: QueryClient, press: (v: V) => OwnPress, after: () => void) {
  return {
    onMutate: (v: V) => pressOwnAction(client, press(v)),
    onError: (e: unknown, _v: V, pressed: number | undefined) => {
      if (pressed === undefined) return;
      if (isLost(e)) {
        lostOwnAction(client, pressed);
        after();
      } else dropOwnAction(client, pressed);
    },
  };
}

/**
 * An approval: after a lost answer, done once the releases, read since, list a released release made by this press (its
 * correlation id, which the server keeps from the request), never one approved meanwhile in another tab.
 */
function approvePress(action: Action): OwnPress {
  return planPress({
    tells: [keys.releases],
    settle: (c, since) => {
      const list = readSince<ReleaseList>(c, keys.releases, since);
      return list
        ? list.items.some((r) => r.correlationId === action.correlationId && r.state === 'released')
        : undefined;
    },
  });
}

/**
 * Approves a preview. `onAnswer` runs as the answer arrives, before the page draws anything of it: the review that
 * asked for it closes there, so it is never drawn beside the release it made.
 */
export function useApprove(onAnswer?: () => void) {
  const client = useQueryClient();
  return useMutation({
    ...ownPress(
      client,
      ({ action }: { previewToken: string; action: Action }) => approvePress(action),
      () => afterReleaseChange(client),
    ),
    mutationFn: ({ previewToken, action }: { previewToken: string; action: Action }) =>
      approveRelease(previewToken, action),
    onSuccess: (answer, _v, pressed) => {
      onAnswer?.();
      answerOwnAction(client, pressed, answer.release);
      afterReleaseChange(client);
    },
  });
}

/**
 * The reads a change to releases or a new plan can move: the board, the evidence, the releases and each release, the
 * shortages and each shortage, the next lot's answers (a release reserves stock) and the audit, asked again.
 */
export function afterReleaseChange(client: QueryClient) {
  void client.invalidateQueries({ queryKey: ['board'] });
  void client.invalidateQueries({ queryKey: ['calendar'] });
  void client.invalidateQueries({ queryKey: ['evidence'] });
  void client.invalidateQueries({ queryKey: keys.releases });
  void client.invalidateQueries({ queryKey: ['release'] });
  void client.invalidateQueries({ queryKey: keys.shortages });
  void client.invalidateQueries({ queryKey: ['shortage'] });
  void client.invalidateQueries({ queryKey: ['next-lot'] });
  void client.invalidateQueries({ queryKey: ['audit'] });
  void client.invalidateQueries({ queryKey: keys.tasks });
}

/**
 * Starts the workspace again as a new generation. The client's change of generation drops everything the page read
 * before then and reads what is on screen again.
 */
export function useResetWorkspace() {
  const client = useQueryClient();
  return useMutation({
    mutationKey: keys.resetMutation,
    // From the press nothing of the workspace that ends is shown as current; its answer starts a new generation.
    // A lost answer: the workspace is read again. Had the reset been made, that answer carries the new generation and the
    // page starts it as after any reset; while it carries the same one, nothing was reset.
    ...ownPress(
      client,
      () =>
        planPress({
          reads: [...PLAN_READS, keys.info, keys.weather],
          tells: [keys.info],
          settle: (c, since) => (readSince(c, keys.info, since) ? false : undefined),
        }),
      () => void client.invalidateQueries({ queryKey: keys.info }),
    ),
    mutationFn: (action: Action) => resetWorkspace(action),
  });
}

/** Calculates the plan again; when a new plan is published, the reads that show it are read again. */
export function useRefreshPlan() {
  const client = useQueryClient();
  return useMutation({
    // A lost answer: the board is read again, and shows the plan as it now stands, whether or not one was published.
    ...ownPress(
      client,
      () =>
        planPress({
          tells: [['board']],
          settle: (c, since) =>
            c
              .getQueryCache()
              .findAll({ queryKey: ['board'] })
              .some((q) => askedOf(q.state.data) > since)
              ? true
              : undefined,
        }),
      () => afterReleaseChange(client),
    ),
    mutationFn: () => refreshPlan(),
    onSuccess: (answer, _v, pressed) => {
      // A plan made again that published nothing new changed nothing: the page shows what it held.
      if (!answer.published) return dropOwnAction(client, pressed);
      answerOwnAction(client, pressed);
      afterReleaseChange(client);
    },
  });
}

/** Cancels one release before packing starts. */
/** Cancels a release; `onAnswer` runs as the answer arrives, before the page draws anything of it (its dialog closes). */
export function useCancelRelease(releaseId: string, onAnswer?: () => void) {
  const client = useQueryClient();
  return useMutation({
    ...ownPress(
      client,
      () =>
        planPress({
          tells: [keys.releases, keys.release(releaseId)],
          settle: (c, since) => {
            const r = releaseSince(c, releaseId, since);
            return r === undefined ? undefined : r?.state === 'cancelled';
          },
        }),
      () => afterReleaseChange(client),
    ),
    mutationFn: ({ action, reason }: { action: Action; reason?: string }) =>
      cancelRelease(releaseId, action, reason),
    onSuccess: (answer, _v, pressed) => {
      onAnswer?.();
      answerOwnAction(client, pressed, answer.release);
      afterReleaseChange(client);
    },
  });
}

/**
 * Marks one release's packing started. The answer is an operation for `useOperation` to follow, or the release
 * itself; either way the releases are read again.
 */
/** A press about one release's packing task: what shows its task says the action's own line until read again. */
const packingPress =
  (
    client: QueryClient,
    releaseId: string,
    line: string,
    done: (before: Release | undefined, now: Release) => boolean,
  ) =>
  (): OwnPress => {
    const before =
      client.getQueryData<ReleaseEnvelope>(keys.release(releaseId))?.release ??
      client.getQueryData<ReleaseList>(keys.releases)?.items.find((r) => r.releaseId === releaseId);
    return {
      kind: 'other',
      line,
      reads: [['calendar'], keys.releases, keys.release(releaseId), ['audit'], keys.tasks],
      tells: [keys.release(releaseId), keys.releases],
      settle: (c, since) => {
        const now = releaseSince(c, releaseId, since);
        return now === undefined ? undefined : !!now && done(before, now);
      },
    };
  };

/** A release marked started, or moved where it can no longer be (cancelled, or its task no longer open). */
const startTold = (r: Release) =>
  !!r.packingStartedAt || r.state !== 'released' || r.packingTask.state !== 'open';

/**
 * Reads after a lost start that say "not started" count only once there are several of them over the start's own time:
 * a read taken while the start's operation still runs has no mark yet, and says nothing about the outcome. Supply Chain
 * Orchestrator gives a start 60 seconds from the worker's first claim of it; with the claim and one more poll that is
 * about 75 seconds, read every 5 seconds meanwhile.
 */
export const LOST_START_READS = 4;
export const LOST_START_SPAN_MS = 75_000;

export function lostStartSettle(releaseId: string) {
  const seen = new Set<number>();
  let first: number | null = null;
  return (client: QueryClient, since: number): boolean | undefined => {
    const own = readSince<ReleaseEnvelope>(client, keys.release(releaseId), since);
    const list = readSince<ReleaseList>(client, keys.releases, since);
    const listed = list?.items.find((r) => r.releaseId === releaseId);
    const reads = [
      ...(own ? [{ r: own.release, at: askedOf(own) }] : []),
      ...(list ? [{ r: listed ?? null, at: askedOf(list) }] : []),
    ];
    if (reads.length === 0) return undefined;
    const marked = (r: Release | null) => !!r?.packingStartedAt || r?.packingTask.state === 'started';
    if (reads.some((x) => marked(x.r))) {
      // Started, once every read since shows the mark (or the release has left the list): a part drawn from a read
      // taken before the mark would otherwise show the open task again when the hold ends.
      return reads.every((x) => !x.r || marked(x.r)) ? true : undefined;
    }
    // Gone from the list with no read showing the mark: not started.
    if (reads.some((x) => !x.r)) return false;
    if (reads.some((x) => x.r && startTold(x.r))) return false;
    for (const x of reads) seen.add(x.at);
    first ??= Date.now();
    return seen.size >= LOST_START_READS && Date.now() - first >= LOST_START_SPAN_MS ? false : undefined;
  };
}

/**
 * After a start answered with an operation, a read of the release ends the hold only once it shows the outcome: the
 * mark, the release moved on, or a read asked after the operation was seen ended.
 */
function startEnds(releaseId: string, operationId: string) {
  let endedAt: number | null = null;
  return (client: QueryClient, key: QueryKey, data: unknown): boolean => {
    let r: Release | undefined;
    if (key[0] === 'release') r = (data as ReleaseEnvelope).release;
    else if (key[0] === 'releases') r = (data as ReleaseList).items.find((x) => x.releaseId === releaseId);
    else return true;
    if (!r || startTold(r)) return true;
    const op = client.getQueryData<OperationEnvelope>(keys.operation(operationId));
    if (endedAt === null && op && !operationRunning(op)) endedAt = askedOf(op);

    return endedAt !== null && askedOfPart(data, r) > endedAt;
  };
}

/**
 * Follows a start's operation from the hook, so its hold ends even when no packing list is open to follow it, for as
 * long as the page is open.
 */
function followOperation(client: QueryClient, operationId: string, until = Date.now() + 10 * 60_000): void {
  if (!pageOpen(client)) return;
  void client
    .fetchQuery({
      queryKey: keys.operation(operationId),
      queryFn: () => getOperation(operationId),
      staleTime: 0,
    })
    .then(
      (answer) => {
        if (!operationRunning(answer)) return afterReleaseChange(client);
        if (Date.now() > until) return;
        const wait = Math.max(1, answer.operation.pollAfterSeconds ?? 1) * 1000;
        setTimeout(() => followOperation(client, operationId, until), wait);
      },
      (e: unknown) => {
        // A fault of the request (another generation, not found) does not change by asking again.
        if (e instanceof ApiError && e.status >= 400 && e.status < 500) return;
        if (Date.now() <= until)
          setTimeout(() => followOperation(client, operationId, until), PENDING_READ_MS);
      },
    );
}

export function useStartPacking(releaseId: string) {
  const client = useQueryClient();
  return useMutation({
    ...ownPress(
      client,
      () => ({
        ...packingPress(
          client,
          releaseId,
          Words.MARKING_PACKING_STARTED,
          (_b, now) => !!now.packingStartedAt,
        )(),
        settle: lostStartSettle(releaseId),
        askEveryMs: PENDING_READ_MS,
      }),
      () => afterReleaseChange(client),
    ),
    mutationFn: (action: Action) => startPacking(releaseId, action),
    onSuccess: (answer, _v, pressed) => {
      if ('release' in answer) answerOwnAction(client, pressed, answer.release);
      else {
        // The start goes on in Supply Chain Orchestrator: the release stays held until it shows the outcome.
        const operationId = answer.operation.operationId;
        answerOwnAction(client, pressed, undefined, startEnds(releaseId, operationId));
        followOperation(client, operationId);
      }
      afterReleaseChange(client);
    },
  });
}

/**
 * Sends a packing task the product did not accept again. Whatever the answer, the releases are read again: after a
 * send the task reads pending, and a refusal may mean the release moved on.
 */
export function useSendPacking(releaseId: string) {
  const client = useQueryClient();
  return useMutation({
    ...ownPress(
      client,
      packingPress(
        client,
        releaseId,
        Words.SENDING_PACKING_AGAIN,
        (before, now) => now.packingTask.state !== before?.packingTask.state,
      ),
      () => afterReleaseChange(client),
    ),
    mutationFn: (action: Action) => sendPacking(releaseId, action),
    onSuccess: (_answer, _v, pressed) => answerOwnAction(client, pressed),
    onSettled: () => afterReleaseChange(client),
  });
}

/** Whether an operation is still under way, so the page keeps asking. */
export const operationRunning = (answer: OperationEnvelope | undefined): boolean =>
  !answer || answer.operation.state === 'pending' || answer.operation.state === 'running';

/**
 * One operation, read again every pollAfterSeconds (at least a second) until it succeeds or fails; nothing while no
 * operation is named. When it ends, the releases and the board are read again.
 */
export function useOperation(operationId: string | null) {
  const ready = useContextReady();
  const client = useQueryClient();
  return useQuery({
    queryKey: keys.operation(operationId ?? ''),
    queryFn: async () => {
      const answer = await getOperation(operationId!);
      // The operations followed here (a packing start, a decision on the humidity alert, an analysis tried again)
      // move no plan.
      if (!operationRunning(answer)) afterReleaseChange(client);
      return answer;
    },
    enabled: !!ready && !!operationId,
    staleTime: 0,
    refetchInterval: (query) => {
      // An answer that names a fault of the request (not found, another generation) does not change by asking again.
      const e = query.state.error;
      if (e instanceof ApiError && e.status >= 400 && e.status < 500) return false;
      const answer = query.state.data;
      return operationRunning(answer) ? Math.max(1, answer?.operation.pollAfterSeconds ?? 1) * 1000 : false;
    },
  });
}

/** The workspace's audit record, newest first, of one type or about one subject when given. */
export function useAudit({ type, subject }: { type?: AuditType; subject?: string } = {}) {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.audit(type, subject),
    queryFn: () => listAudit({ type, subject }),
    enabled: !!ready,
  });
}

/** The import check report; it changes only when the installation loads data again. */
export function useImportReport() {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.importReport,
    queryFn: getImportReport,
    enabled: !!ready,
    staleTime: Infinity,
  });
}

/** GET /shipments/{shipmentId}, read each time the receipt's dialog opens, so its guide is of the current plan. */
export function useShipment(shipmentId: string | null) {
  return useQuery({
    queryKey: keys.shipment(shipmentId ?? ''),
    queryFn: () => getShipment(shipmentId!),
    enabled: shipmentId !== null,
    staleTime: 0,
    gcTime: 0,
    retry: false,
  });
}

/**
 * GET /shortages/{episodeId}/product-record while its panel is open: read once when it opens, again whenever the decision
 * issue's state moves on (so the record follows the decision), and again on "Read again". Never on a timer.
 */
export function useProductRecord(
  episodeId: string,
  decisionIssueId: string,
  state: string,
  enabled: boolean,
) {
  return useQuery({
    queryKey: keys.productRecord(episodeId, decisionIssueId, state),
    queryFn: () => getProductRecord(episodeId, decisionIssueId),
    enabled,
    staleTime: 0,
    gcTime: 0,
    retry: false,
  });
}

/** POST /receipts/preview: what recording a receipt would change. It stores nothing, so it takes no key. */
export function usePreviewReceipt() {
  return useMutation({ mutationFn: previewReceipt });
}

/**
 * What a recorded receipt moves: the board, the shortages and each shortage (one may now be resolved), the shipments
 * read for the form, the releases (read again only where they are on screen), the workspace, and each order's and
 * part's evidence, the next lot's answers and the audit.
 */
export function afterReceipt(client: QueryClient, pressed: number, closedShortage?: string) {
  answerOwnAction(client, pressed);
  readAgainAfterReceipt(client, closedShortage);
}

/**
 * The reads a receipt moves, asked again: after its answer, or after an answer lost on its way. A shortage the answer
 * says the receipt closed is not asked for again: the plan made with the receipt has no such shortage.
 */
export function readAgainAfterReceipt(client: QueryClient, closedShortage?: string) {
  for (const queryKey of [
    ['board'],
    ['calendar'],
    ['evidence'],
    ['release'],
    ['next-lot'],
    ['audit'],
    keys.info,
  ])
    void client.invalidateQueries({ queryKey });
  const gone = closedShortage === undefined ? null : JSON.stringify(keys.shortage(closedShortage));
  void client.invalidateQueries({
    queryKey: ['shortage'],
    predicate: (q) => JSON.stringify(q.queryKey) !== gone,
  });
  // The board's first tab is read again even where no board is drawn: on the shortage view its count of the orders due
  // now that are ready is the first cell of the deliveries' table, which stays empty beside an answer of the plan before.
  void client.invalidateQueries({ queryKey: keys.board('due_now'), exact: true, refetchType: 'inactive' });
  // The list of shortages and of releases are read where they are drawn (the board); on the shortage view they are
  // only marked out of date, so they are read again when the board opens.
  void client.invalidateQueries({ queryKey: keys.shortages, refetchType: 'none' });
  void client.invalidateQueries({ queryKey: keys.releases, refetchType: 'none' });
  client.removeQueries({ queryKey: ['shipment'] });
}

/** How often a run of the deliveries in Scenario Analysis is read again while it is queued or running. */
export const SCO_RUN_POLL_MS = 2_000;

/** How often the run's answer is read again while the product is busy, so the button comes back once it is not. */
export const SCO_BUSY_POLL_MS = 15_000;

/** Whether the run an answer holds is still to finish in the product: requested, queued or running. */
export const scoRunGoing = (answer: ScoRunAnswer | undefined): boolean =>
  !!answer?.run && ['requested', 'queued', 'running'].includes(answer.run.state);

/** How long until the run's answer is read again, or false for not on a timer (see useScoRun). */
export function scoPollMs(answer: ScoRunAnswer | undefined): number | false {
  if (scoRunGoing(answer) || answer?.cannotStart === 'active') return SCO_RUN_POLL_MS;
  if (answer?.cannotStart === 'busy') return SCO_BUSY_POLL_MS;
  return false;
}

/**
 * GET /shortages/{episodeId}/sco-runs/latest: read when the shortage view opens, then every 2 seconds while the run is
 * queued or running, or while a run of the workspace's still keeps a new one from starting (one a reset retired while
 * the product still runs it), every 15 seconds while the product is busy and no run may start, and never on a timer
 * otherwise.
 * A route an older installation does not have answers 404, and the page then shows nothing of it.
 */
export function useScoRun(episodeId: string) {
  const ready = useContextReady();
  return useQuery({
    queryKey: keys.scoRun(episodeId),
    queryFn: () => getLatestScoRun(episodeId),
    enabled: !!ready,
    staleTime: 0,
    retry: false,
    refetchInterval: (query) => scoPollMs(query.state.data),
  });
}

/**
 * "Try both deliveries in Supply Chain Orchestrator": POST /shortages/{episodeId}/sco-runs under one key per press. Its
 * answer (202) is the whole answer GET .../sco-runs/latest gives, so it becomes the run's read as it is; a refusal that
 * the product is busy reads the run again, which may offer the run made for the untouched snapshot.
 */
export function useStartScoRun() {
  const client = useQueryClient();
  return useMutation({
    mutationFn: ({
      episodeId,
      shipmentIds,
      action,
    }: {
      episodeId: string;
      shipmentIds: string[];
      action: Action;
    }) => startScoRun(episodeId, shipmentIds, action),
    onSuccess: (answer, { episodeId }) => client.setQueryData(keys.scoRun(episodeId), answer),
    onError: (error, { episodeId }) => {
      if (error instanceof ApiError && error.code === 'product_busy')
        void client.invalidateQueries({ queryKey: keys.scoRun(episodeId) });
    },
  });
}
