// Whether the page can reach Contrast, judged from the reads it draws from. A read that fails at the network, or with a
// gateway's 502, 503 or 504 or a 404 that is not the application's own answer, is noted for that read, at each failed try. The
// note stands until that same read answers again with a request sent after the failure, until nothing on the page
// draws from it any more (its panel closed, or the read switched off where it is shown), or until the workspace changes
// (a reset, an ended visit). Once a note has stood for a few seconds the page says so in one line and keeps what it last
// read; one loop then asks a safe read every few seconds, and when that answers the page reads again what it shows,
// saying "Updating." until those reads have answered. The loop only reads: it never sends the workspace's start.
import {
  notifyManager,
  useQueryClient,
  type Query,
  type QueryClient,
  type QueryKey,
} from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';
import { ApiError, askWorkspace, onGenerationChange } from './client';
import { askedOf, lastTick } from './asked';

/** How long a failure stands before the line shows: a read that answers on its next try meanwhile shows nothing. */
export const REACH_GRACE_MS = 3_000;
/** How often the loop asks while the line shows, give or take half the jitter. */
export const REACH_LOOP_MS = 5_000;
export const REACH_JITTER_MS = 1_000;
/** How long the loop waits for one answer before it counts that try as failed and asks again later. */
export const REACH_LOOP_WAIT_MS = 10_000;
/**
 * A read still being tried within this long of its last failure is about to answer or fail again: once its grace is
 * over, the line waits for that try rather than showing for a moment before it answers.
 */
export const REACH_RETRY_SOON_MS = 2_500;
/** The longest wait an answer's Retry-After is followed for. */
export const REACH_RETRY_AFTER_MAX_MS = 30_000;
/** The gap between the reads made again once Contrast answers, so they do not all go at once. */
export const REACH_STAGGER_MS = 150;

/** What the line says: that Contrast cannot be reached, that the page is reading again, or nothing. */
export type ReachLine = 'unreachable' | 'updating' | null;

/** The gateways' statuses that say Contrast was not reached, when the answer is not the application's own. */
const GATEWAY = new Set([502, 503, 504]);

/**
 * A 404 whose body is not the application's own JSON, which always names its code: the instance's web server answers
 * every call so once Contrast is uninstalled from it.
 */
const notTheApplication404 = (e: ApiError) => e.status === 404 && e.code === 'server_error';

/**
 * A failure of reaching Contrast: nothing answered (a refused connection, a dropped one, or no answer in the read's
 * wait), a gateway's 502, 503 or 504 that is not the application's own JSON, or a 404 that is not the application's own
 * JSON. The application's own answers (not ready, a rate limit, a refusal, its own 404, a 500 that explains itself) have
 * their own words, and a read the page dropped itself is no failure at all.
 */
export const unreachable = (e: unknown): boolean =>
  e instanceof ApiError &&
  ((e.code === 'no_answer' && (e.status === 0 || GATEWAY.has(e.status))) || notTheApplication404(e));

/** An answer of the application itself, whatever it says: the read reached Contrast. */
const answered = (e: unknown): boolean =>
  e instanceof ApiError &&
  !unreachable(e) &&
  e.code !== 'stale_generation' &&
  e.code !== 'first_read_unanswered' &&
  e.status > 0;

interface Failure {
  /** When the read first failed, in milliseconds, for the grace. */
  since: number;
  /** When it last failed. */
  last: number;
  query: Query;
  /** The moment on the page's count of reads: only a request sent after it shows the read answers again. */
  at: number;
}

interface Reach {
  failures: Map<string, Failure>;
  /** The reads made again after the loop's answer, still on their way. */
  updating: Set<string>;
  line: ReachLine;
  listeners: Set<() => void>;
  grace: ReturnType<typeof setTimeout> | null;
  loop: ReturnType<typeof setTimeout> | null;
  asking: boolean;
  /** Raised whenever the line changes, so an answer to a loop's try of an earlier spell is not taken. */
  spell: number;
  /** Removes the listeners for the tab shown again and the browser online again. */
  unlisten: (() => void) | null;
}

const reaches = new WeakMap<QueryClient, Reach>();

function reachOf(client: QueryClient): Reach {
  let r = reaches.get(client);
  if (!r)
    reaches.set(
      client,
      (r = {
        failures: new Map(),
        updating: new Set(),
        line: null,
        listeners: new Set(),
        grace: null,
        loop: null,
        asking: false,
        spell: 0,
        unlisten: null,
      }),
    );
  return r;
}

/** The workspace's start is a change (POST), never a read of what is on screen. */
const isStartKey = (key: QueryKey) => key[0] === 'workspace' && key[1] === 'start';

/** Whether anything on the page draws from this store of answers: a page that is gone keeps no timer. */
const pageOpen = (client: QueryClient): boolean =>
  client
    .getQueryCache()
    .getAll()
    .some((q) => q.getObserversCount() > 0);

const jitter = () => Math.round((Math.random() - 0.5) * REACH_JITTER_MS);

/** Follows the store's reads for the line; once per store of answers. */
export function followReach(client: QueryClient): void {
  const r = reachOf(client);

  const setLine = (line: ReachLine) => {
    if (r.line === line) return;
    r.line = line;
    r.spell += 1;
    r.listeners.forEach((l) => l());
  };

  const stopLoop = () => {
    if (r.loop) clearTimeout(r.loop);
    r.loop = null;
    r.unlisten?.();
    r.unlisten = null;
  };

  const clearGrace = () => {
    if (r.grace) clearTimeout(r.grace);
    r.grace = null;
  };

  const quiet = () => {
    r.failures.clear();
    r.updating.clear();
    clearGrace();
    stopLoop();
    setLine(null);
  };

  /** Reads again what is on screen, the failed reads first, a little apart. */
  const readAgain = () => {
    setLine('updating');
    stopLoop();
    const queries = client
      .getQueryCache()
      .getAll()
      .filter((q) => q.isActive() && !isStartKey(q.queryKey))
      .sort((a, b) => Number(r.failures.has(b.queryHash)) - Number(r.failures.has(a.queryHash)));
    queries.forEach((q, i) => {
      r.updating.add(q.queryHash);
      setTimeout(() => {
        if (r.line !== 'updating' || !pageOpen(client)) {
          r.updating.delete(q.queryHash);
          settle();
          return;
        }
        void client.refetchQueries({ queryKey: q.queryKey, exact: true }).finally(() => {
          r.updating.delete(q.queryHash);
          settle();
        });
      }, i * REACH_STAGGER_MS);
    });
    settle();
  };

  const ask = () => {
    r.loop = null;
    if (r.line !== 'unreachable' || r.asking) return;
    if (!pageOpen(client)) return quiet();
    r.asking = true;
    const spell = r.spell;
    let waited: ReturnType<typeof setTimeout> | undefined;
    const after = (e: unknown) => {
      clearTimeout(waited);
      r.asking = false;
      if (spell !== r.spell || r.line !== 'unreachable') {
        // A try from before the line last changed says nothing now; if the line shows again, the loop could not start
        // while this try was on its way, so it starts now.
        if (r.line === 'unreachable') startLoop();
        return;
      }
      // Any answer of the application's own says Contrast is reached again; its own words then follow in the reads.
      if (e === null || answered(e)) return readAgain();
      const retryAfter = e instanceof ApiError && e.retryAfter !== null ? e.retryAfter * 1000 : 0;
      schedule(Math.max(REACH_LOOP_MS, Math.min(retryAfter, REACH_RETRY_AFTER_MAX_MS)) + jitter());
    };
    const timeout = new Promise<never>((_, reject) => {
      waited = setTimeout(() => reject(new Error('No answer came in time.')), REACH_LOOP_WAIT_MS);
    });
    Promise.race([askWorkspace(), timeout]).then(
      () => after(null),
      (e: unknown) => after(e),
    );
  };

  const schedule = (ms: number) => {
    if (r.loop) clearTimeout(r.loop);
    r.loop = setTimeout(ask, ms);
  };

  /** The loop starts while the line shows, and asks at once when the tab is shown again or the browser is online again. */
  const startLoop = () => {
    if (r.loop || r.asking) return;
    schedule(REACH_LOOP_MS + jitter());
    if (r.unlisten || typeof window === 'undefined') return;
    const now = () => {
      if (r.line !== 'unreachable' || r.asking) return;
      if (document.visibilityState === 'hidden') return;
      if (r.loop) clearTimeout(r.loop);
      ask();
    };
    document.addEventListener('visibilitychange', now);
    window.addEventListener('online', now);
    r.unlisten = () => {
      document.removeEventListener('visibilitychange', now);
      window.removeEventListener('online', now);
    };
  };

  /** Works out the line from the failures that stand and the reads made again that are still on their way. */
  const settle = () => {
    // Only a read the page still asks counts: one switched off is never read again, so its failure would never clear.
    const failures = [...r.failures.values()].filter((f) => f.query.isActive());
    const standing = failures.length > 0;
    if (!standing && r.updating.size === 0) {
      clearGrace();
      stopLoop();
      setLine(null);
      return;
    }
    if (r.line === 'updating') {
      if (r.updating.size > 0) return;
      // Every read made again has answered and one still fails: Contrast is not reached after all.
      setLine('unreachable');
      startLoop();
      return;
    }
    if (r.line === 'unreachable' || !standing) return;
    // Due once a failure's grace is over, unless its read is being tried again just now: that try decides.
    const now = Date.now();
    let next = Infinity;
    for (const f of failures) {
      const graceEnd = f.since + REACH_GRACE_MS;
      const soon = f.query.state.fetchStatus === 'fetching' ? f.last + REACH_RETRY_SOON_MS : 0;
      const due = Math.max(graceEnd, soon);
      if (due <= now) {
        clearGrace();
        setLine('unreachable');
        startLoop();
        return;
      }
      next = Math.min(next, due);
    }
    clearGrace();
    r.grace = setTimeout(() => {
      r.grace = null;
      if (!pageOpen(client)) return quiet();
      settle();
    }, next - now);
  };

  const forget = (query: Query) => {
    if (!r.failures.delete(query.queryHash)) return;
    settle();
  };

  client.getQueryCache().subscribe((event) => {
    const query = event.query;
    if (isStartKey(query.queryKey)) return;
    if (event.type === 'removed') return forget(query);
    if (event.type === 'observerRemoved' || event.type === 'observerOptionsUpdated') {
      if (!query.isActive()) forget(query);
      return;
    }
    if (event.type !== 'updated') return;
    const { action } = event;
    if (action.type === 'failed' || action.type === 'error') {
      const error: unknown = action.error;
      if (unreachable(error)) {
        if (!query.isActive()) return;
        const now = Date.now();
        const failure = r.failures.get(query.queryHash);
        if (failure) failure.last = now;
        else r.failures.set(query.queryHash, { since: now, last: now, at: lastTick(), query });
        // A read that fails again once its grace is over: the line shows now.
        if (r.line === null && failure && failure.since + REACH_GRACE_MS <= now) {
          clearGrace();
          setLine('unreachable');
          startLoop();
          return;
        }
        // A read made again after the loop's answer fails: Contrast is not reached after all.
        if (r.line === 'updating') {
          setLine('unreachable');
          startLoop();
          return;
        }
        settle();
      } else if (answered(error)) forget(query);
      return;
    }
    if (action.type === 'success' && !action.manual) {
      const failure = r.failures.get(query.queryHash);
      if (!failure) return;
      // An answer whose request was sent before the failure (a late one) says nothing of whether Contrast is reached
      // now. One the page cannot place came from a later try of the same read: the store runs one fetch of a read at a
      // time and drops the answer of one it has replaced.
      const asked = askedOf(query.state.data);
      if (asked !== 0 && asked <= failure.at) return;
      forget(query);
    }
  });

  onGenerationChange(() => quiet());
}

/** What the line under the header says now. */
export function useReachLine(): ReachLine {
  const r = reachOf(useQueryClient());
  const subscribe = useCallback(
    (changed: () => void) => {
      // Told on the reads' own beat, never while another component draws.
      const told = notifyManager.batchCalls(changed);
      r.listeners.add(told);
      return () => void r.listeners.delete(told);
    },
    [r],
  );
  return useSyncExternalStore(
    subscribe,
    () => r.line,
    () => r.line,
  );
}
