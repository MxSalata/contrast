// The humidity reads and the decision, through the page's one query cache. The two requests (GET /weather/status and
// POST /weather/decisions/{id}/decide) are the API client's; the page connects them once at its start, and until it
// has, nothing is read and the chip draws nothing.
import {
  useMutation,
  useQuery,
  useQueryClient,
  type QueryClient,
  type UseQueryResult,
} from '@tanstack/react-query';
import { ApiError, type Action } from '@/api/client';
import { keys, useContextReady, useWorkspaceInfo, type RetryLost } from '@/api/hooks';
import {
  answerOwnAction,
  dropOwnAction,
  isLost,
  lostOwnAction,
  pressOwnAction,
  readSince,
  shownDecision,
  useOwnVersion,
} from '@/api/ownChange';
import { PLANNING_AGAIN } from '@/api/words';
import { useMemo } from 'react';
import type { HumidityRetryRequest, OperationEnvelope } from '@/api/types';
import type { HumidityDecideRequest, WeatherStatus, WeatherStatusEnvelope } from './status';

export interface HumidityRequests {
  getWeatherStatus(): Promise<WeatherStatusEnvelope>;
  decideHumidity(
    decisionIssueId: string,
    request: HumidityDecideRequest,
    action: Action,
  ): Promise<OperationEnvelope>;
  /** POST /weather/decisions/{id}/retry; a page connected without it offers no "Try again". */
  retryHumidity?(
    decisionIssueId: string,
    request: HumidityRetryRequest,
    action: Action,
  ): Promise<OperationEnvelope>;
}

let requests: HumidityRequests | null = null;

/** Gives the folder the API client's two weather requests; the page calls it once, before its first render. */
export function connectHumidity(r: HumidityRequests | null): void {
  requests = r;
}

/** The humidity status's read, named by the page's own actions that may change it (a reset among them). */
export const weatherKey = keys.weather;

/** How often the readings are read again while the page is open: the weather service's own interval. */
export const READ_AGAIN_MS = 600_000;
/** The states in which Supply Chain Orchestrator is still working on the decision. */
const WORKING = new Set(['raising', 'analysing', 'deciding']);
/** Seconds between reads while it works, from the last operation the page saw. */
let pollAfterSeconds = 1;

export function weatherPollMs(status: WeatherStatus | undefined): number {
  const state = status?.humidityDecision?.state;
  return state && WORKING.has(state) ? Math.max(1, pollAfterSeconds) * 1000 : READ_AGAIN_MS;
}

/** GET /weather/status; `enabled` false keeps it unread (the chip reads it only once the workspace has a status). */
export function useWeatherStatus({ enabled = true }: { enabled?: boolean } = {}): UseQueryResult<
  WeatherStatusEnvelope,
  ApiError
> {
  const ready = useContextReady();
  const r = requests;
  const select = useShownHumidity<WeatherStatusEnvelope>();
  return useQuery<WeatherStatusEnvelope, ApiError>({
    queryKey: weatherKey,
    queryFn: () => (r as HumidityRequests).getWeatherStatus(),
    select,
    enabled: enabled && !!ready && !!r,
    staleTime: 0,
    refetchInterval: (query) => weatherPollMs(query.state.data),
  });
}

/**
 * The humidity status every place on the page shows: GET /weather/status once it has answered, else the workspace's
 * own; null while the workspace's answer carries none (nothing is read then). The header's chip and the strip's tile
 * read this one status, so they never describe different spells.
 */
export function useHumidityStatus(): WeatherStatus | null {
  const info = useWorkspaceInfo();
  const shown = useShownHumidity<WeatherStatus>();
  const raw = (info.data?.humidity ?? null) as WeatherStatus | null;
  const first = useMemo(() => (raw ? shown(raw) : null), [raw, shown]);
  const query = useWeatherStatus({ enabled: !!first });
  return query.data ?? first;
}

/**
 * The humidity status as the page shows it once the reader has moved its decision himself: a choice sent reads
 * "deciding", "Try again" reads "raising", from the press until the issue moves on (the shortage's rule).
 */
function useShownHumidity<
  T extends { humidityDecision: { decisionIssueId: string; state: string } | null },
>() {
  const client = useQueryClient();
  const version = useOwnVersion();
  return useMemo(() => {
    void version;
    return (status: T): T => {
      const d = status.humidityDecision;
      const shown = d ? shownDecision(client, d) : d;
      return shown === d ? status : { ...status, humidityDecision: shown };
    };
  }, [client, version]);
}

/** A press on the humidity decision: its status, the workspace's and the tasks are held through its move. */
const humidityPress = (decisionIssueId: string, to: 'deciding' | 'raising') => {
  const from = to === 'deciding' ? 'awaiting_decision' : 'failed';
  return {
    kind: 'decision' as const,
    line: PLANNING_AGAIN,
    reads: [weatherKey, keys.info, ['calendar'], keys.tasks],
    move: { issueId: decisionIssueId, from, to } as const,
    // After a lost answer: done once the status, read since, no longer shows the decision where the press found it. A
    // decision is recorded only once it reads past "deciding": while it is still being saved, the page waits.
    tells: [weatherKey],
    settle: (client: QueryClient, since: number) => {
      const status = readSince<WeatherStatusEnvelope>(client, weatherKey, since);
      if (!status) return undefined;
      const d = status.humidityDecision;
      if (!d || d.decisionIssueId !== decisionIssueId) return true;
      if (d.state === from) return false;
      return to === 'deciding' && d.state === 'deciding' ? undefined : true;
    },
  };
};

/** POST /weather/decisions/{id}/decide; after any answer the status is read again. */
export function useDecideHumidity() {
  const client = useQueryClient();
  return useMutation<
    OperationEnvelope,
    ApiError,
    { decisionIssueId: string; request: HumidityDecideRequest; action: Action },
    number
  >({
    onMutate: ({ decisionIssueId }) => pressOwnAction(client, humidityPress(decisionIssueId, 'deciding')),
    mutationFn: ({ decisionIssueId, request, action }) => {
      if (!requests) return Promise.reject(new Error('The weather requests are not connected.'));
      return requests.decideHumidity(decisionIssueId, request, action);
    },
    onSuccess: (answer, _v, pressed) => {
      answerOwnAction(client, pressed);
      pollAfterSeconds = answer.operation.pollAfterSeconds;
    },
    // A lost answer is no refusal: the decision stays shown as being saved until the status, read again, says.
    onError: (e, _v, pressed) =>
      isLost(e) ? lostOwnAction(client, pressed) : dropOwnAction(client, pressed),
    onSettled: () => {
      void client.invalidateQueries({ queryKey: ['calendar'] });
      void client.invalidateQueries({ queryKey: weatherKey });
      void client.invalidateQueries({ queryKey: keys.info });
      void client.invalidateQueries({ queryKey: keys.tasks });
    },
  });
}

/** The operation of the last accepted "Try again" on the humidity decision, and whether the route is missing. */
export const retryKeys = {
  operation: ['weather', 'retry', 'operation'] as const,
  missing: ['weather', 'retry', 'missing'] as const,
  refused: ['weather', 'retry', 'refused'] as const,
  lost: ['weather', 'retry', 'lost'] as const,
};

/** Whether the page was connected with the retry request: without it, "Try again" is not offered. */
export const canRetryHumidity = () => !!requests?.retryHumidity;

/**
 * "Try again" on a humidity decision that failed, as the shortage's is: an accepted retry's operation is kept and
 * followed, and the status is read again. A 404 is the route missing on an older installation only when the status
 * still shows the same failed decision; that is kept, so the button is not offered again.
 */
export function useRetryHumidity() {
  const client = useQueryClient();
  return useMutation<OperationEnvelope, unknown, { decisionIssueId: string; action: Action }, number>({
    onMutate: ({ decisionIssueId }) => {
      client.setQueryData(retryKeys.refused, null);
      client.setQueryData(retryKeys.lost, null);
      return pressOwnAction(client, humidityPress(decisionIssueId, 'raising'));
    },
    mutationFn: ({ decisionIssueId, action }) => {
      const retry = requests?.retryHumidity;
      if (!retry) return Promise.reject(new Error('The weather requests are not connected.'));
      client.setQueryData(retryKeys.operation, null);
      return retry(decisionIssueId, { decisionIssueId, evidenceRevision: 1 }, action);
    },
    onSuccess: (answer, _v, pressed) => {
      answerOwnAction(client, pressed);
      pollAfterSeconds = answer.operation.pollAfterSeconds;
      client.setQueryData(retryKeys.operation, answer.operation.operationId);
    },
    onError: async (error, { decisionIssueId, action }, pressed) => {
      // A lost answer is kept outside the button, which is drawn anew once the decision reads failed again: the line
      // after it and the next press's key come from here.
      if (isLost(error)) {
        if (pressed !== undefined) {
          const kept: RetryLost = { pressed, action };
          client.setQueryData(retryKeys.lost, kept);
        }
        return lostOwnAction(client, pressed);
      }
      client.setQueryData(retryKeys.refused, error);
      dropOwnAction(client, pressed);
      if (!(error instanceof ApiError) || error.status !== 404 || !requests) return;
      const now = await client
        .fetchQuery({ queryKey: weatherKey, queryFn: () => requests!.getWeatherStatus(), staleTime: 0 })
        .catch(() => null);
      const d = now?.humidityDecision;
      if (d?.decisionIssueId === decisionIssueId && d.state === 'failed')
        client.setQueryData(retryKeys.missing, true);
    },
    onSettled: () => {
      void client.invalidateQueries({ queryKey: ['calendar'] });
      void client.invalidateQueries({ queryKey: weatherKey });
      void client.invalidateQueries({ queryKey: keys.info });
      void client.invalidateQueries({ queryKey: keys.tasks });
    },
  });
}

/** A value the page keeps for itself under a key, never asked of the server. */
function useKept<T>(key: readonly string[], empty: T): T {
  const q = useQuery({ queryKey: key, queryFn: () => empty, enabled: false, staleTime: Infinity });
  return (q.data ?? empty) as T;
}
export const useRetryHumidityOperationId = () => useKept<string | null>(retryKeys.operation, null);
export const useRetryHumidityMissing = () => useKept<boolean>(retryKeys.missing, false);
/** The last refusal of "Try again", kept outside its button, which is drawn again once the alert reads failed again. */
export const useRetryHumidityRefused = () => useKept<unknown>(retryKeys.refused, null);
/** The last "Try again" whose answer was lost, kept outside its button in the same way. */
export const useRetryHumidityLost = () => useKept<RetryLost | null>(retryKeys.lost, null);
