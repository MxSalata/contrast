// The reader's own actions on this page: a decision, "Try again", a release or its cancelling, a receipt, packing
// started or sent again, the humidity decision, a reset, a plan made again. Each names the reads it may change. From
// the press until each of those reads has answered again after the action's answer, a part of the page fed by such a
// read shows what the action's own answer says, or the page's plain held form (the action's own line: "Planning
// again." or its saving line), never what the read held before. The tour's cards read the same source.
import {
  notifyManager,
  useQueryClient,
  type Query,
  type QueryClient,
  type QueryKey,
} from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';
import { askedOf, tick } from './asked';
import { boundReads } from './client';
import { HELD_UNREAD } from './words';
import type { Release } from './types';

/**
 * What an action may move: `plan`, the plan itself (a receipt, a release or its cancelling, a plan made again, a
 * reset); `decision`, a decision issue (a choice, "Try again"), whose own answer the page shows at once; `other`,
 * neither (packing started or sent again).
 */
export type OwnChangeKind = 'plan' | 'decision' | 'other';

/**
 * Where the reader has moved a decision issue himself: from the state it reads (`from`) to the one it is shown in
 * (`to`). A choice sent moves an awaited issue to `deciding`; "Try again" moves a failed one to `raising`, or to
 * `deciding` where it sends a kept choice once more.
 */
export interface OwnMove {
  from: 'awaiting_decision' | 'failed';
  to: 'deciding' | 'raising';
}

/** What a press says about itself. */
export interface OwnPress {
  kind: OwnChangeKind;
  /** The part's held form while one of the reads waits: "Planning again." or the action's own saving line. */
  line: string;
  /** The reads it may change, each a key or the start of keys (`['board']` is every tab of the board). */
  reads: readonly QueryKey[];
  /** A decision issue the press moves: shown in its new state from the press, through every read, until it moves on. */
  move?: { issueId: string } & OwnMove;
  /**
   * After a lost answer: the reads that tell whether the action was done, asked again at once, and how to tell from
   * them: true done, false not done, undefined while no answer asked after the loss can tell yet.
   */
  tells?: readonly QueryKey[];
  settle?: (client: QueryClient, since: number) => boolean | undefined;
  /** While the answer is lost and cannot tell yet, the reads that tell are asked again this often until they can. */
  askEveryMs?: number;
}

export interface OwnAction extends OwnPress {
  readonly id: number;
  /** When it was answered on the page's count of reads, and the clock's time then; null while unanswered. */
  answeredAt: number | null;
  answeredMs: number | null;
  /** What the answer carries that the page shows before its reads answer again: the release made or cancelled. */
  release?: Release;
  /** The request went out and no answer came: it may or may not have been done, and the page reads again to know. */
  lost?: boolean;
  /**
   * An answer that names work still under way (an operation): a read asked after the answer ends the hold only where
   * this says it shows the work's outcome, so the part never steps back to the state before meanwhile.
   */
  ends?: (client: QueryClient, key: QueryKey, data: unknown) => boolean;
}

/** What the page knows of an action whose answer was lost: still reading, done, or not done. */
export type LostOutcome = 'reading' | 'done' | 'not_done';

interface Own {
  actions: readonly OwnAction[];
  moves: Map<string, OwnMove>;
  outcomes: Map<number, LostOutcome>;
  /** How many actions were pressed on this page. */
  pressed: number;
  /** Moves on with every change here, so what is drawn from it is drawn again. */
  version: number;
  listeners: Set<() => void>;
}

/** Kept with the page's store of answers: a new store, as a new page or a test has, holds no action. */
const owns = new WeakMap<QueryClient, Own>();

function ownOf(client: QueryClient): Own {
  let own = owns.get(client);
  if (!own) {
    const made: Own = {
      actions: [],
      moves: new Map(),
      outcomes: new Map(),
      pressed: 0,
      version: 0,
      listeners: new Set(),
    };
    own = made;
    owns.set(client, made);
    client.getQueryCache().subscribe((event) => {
      // Answers that came from a read, not copies written by hand (which never end a hold and are not read for).
      if (event.type === 'updated' && event.action.type === 'success')
        afterAnswer(client, made, event.query, event.action.manual !== true);
    });
  }
  return own;
}

/** How many times one read is asked again for one action because its answer was asked for before the action's. */
const askedAgain = new WeakMap<object, number>();

/**
 * Each answer that lands: one asked for before an action it is named by, which was answered since, is the state before
 * and stays held; it is asked again, so the part shows the state after once that answers (a read whose first answer was
 * still out at the press, a poll in flight at the answer). Then an action whose answer was lost is settled where the
 * reads now tell.
 */
function afterAnswer(client: QueryClient, own: Own, query: Query, read: boolean): void {
  const asked = askedOf(query.state.data);
  const stale =
    read &&
    own.actions.some(
      (a) =>
        a.answeredAt !== null && asked < a.answeredAt && a.reads.some((r) => startsWith(query.queryKey, r)),
    );
  const times = askedAgain.get(query) ?? 0;
  if (stale && query.state.fetchStatus === 'idle' && times < 3) {
    askedAgain.set(query, times + 1);
    void client.invalidateQueries({ queryKey: query.queryKey, exact: true });
  } else if (!stale) askedAgain.delete(query);
  settleLost(client, own);
}

function settleLost(client: QueryClient, own: Own): void {
  for (const a of own.actions) {
    if (!a.lost || own.outcomes.get(a.id) !== 'reading' || a.answeredAt === null) continue;
    const done = a.settle ? a.settle(client, a.answeredAt) : true;
    if (done === undefined) continue;
    const outcomes = new Map(own.outcomes).set(a.id, done ? 'done' : 'not_done');
    if (done) changed(own, { outcomes });
    else {
      // Not done: what the page held before it is the state again, with the action offered again.
      const moves = new Map(own.moves);
      if (a.move) moves.delete(a.move.issueId);
      changed(own, { outcomes, moves, actions: own.actions.filter((x) => x.id !== a.id) });
    }
  }
}

function changed(own: Own, next: Partial<Own>): void {
  Object.assign(own, next, { version: own.version + 1 });
  own.listeners.forEach((l) => l());
}

let lastId = 0;

/** The reader has pressed: from now on every part fed by one of its reads is held, and its move is shown. */
export function pressOwnAction(client: QueryClient, press: OwnPress): number {
  const own = ownOf(client);
  tick();
  // Reads after the reader's own action wait for their answer only so long: a part held for one then offers Read again.
  boundReads();
  const action: OwnAction = { ...press, id: (lastId += 1), answeredAt: null, answeredMs: null };
  const moves = new Map(own.moves);
  if (press.move) moves.set(press.move.issueId, { from: press.move.from, to: press.move.to });
  changed(own, { actions: [...own.actions, action], moves, pressed: own.pressed + 1 });
  return action.id;
}

const startsWith = (key: QueryKey, start: QueryKey) =>
  start.length <= key.length && start.every((part, i) => JSON.stringify(part) === JSON.stringify(key[i]));

/**
 * The action was answered: each read it names stays held until an answer asked for after this moment has come. Called
 * before those reads are asked again. An answer asked for earlier, however late it arrives, is the state before.
 */
export function answerOwnAction(
  client: QueryClient,
  id: number | undefined,
  release?: Release,
  ends?: OwnAction['ends'],
): void {
  const own = ownOf(client);
  const action = own.actions.find((a) => a.id === id);
  if (!action) return;
  const answeredAt = tick();
  changed(own, {
    actions: own.actions.map((a) =>
      a.id === id ? { ...a, answeredAt, answeredMs: Date.now(), release, ends } : a,
    ),
  });
}

/**
 * Whether anything on the page still draws from this store of answers. Once nothing does, the page that held it is
 * gone, and nothing waits for a hold to end: what is asked again or followed for it stops, so no request outlives its
 * page.
 */
export const pageOpen = (client: QueryClient): boolean =>
  client
    .getQueryCache()
    .getAll()
    .some((q) => q.getObserversCount() > 0);

/**
 * The request went out and no answer came: the change may have been made. Nothing is taken back: every read the action
 * names stays held until it has answered again, the reads that tell are asked at once, and the page then knows whether
 * it was done (`useLostOutcome`). Not done takes the hold back, as a refusal does.
 */
export function lostOwnAction(client: QueryClient, id: number | undefined): void {
  const own = ownOf(client);
  const action = own.actions.find((a) => a.id === id);
  if (!action || id === undefined) return;
  const answeredAt = tick();
  changed(own, {
    actions: own.actions.map((a) =>
      a.id === id ? { ...a, answeredAt, answeredMs: Date.now(), lost: true } : a,
    ),
    outcomes: new Map(own.outcomes).set(id, 'reading'),
  });
  const tells = action.tells ?? action.reads;
  for (const queryKey of tells)
    void client.refetchQueries({ queryKey, type: 'all' }, { cancelRefetch: true });
  if (action.askEveryMs) {
    // Until the reads can tell, they are asked again on a beat; the beat ends with the outcome or the action.
    const timer = setInterval(() => {
      if (own.outcomes.get(id) !== 'reading' || !own.actions.some((a) => a.id === id) || !pageOpen(client)) {
        clearInterval(timer);
        return;
      }
      for (const queryKey of tells)
        void client.refetchQueries({ queryKey, type: 'all' }, { cancelRefetch: false });
    }, action.askEveryMs);
  }
  settleLost(client, own);
}

/** Whether an error says the request went out and no answer came, so the change may have been made. */
export const isLost = (error: unknown): boolean =>
  !!error && typeof error === 'object' && (error as { code?: unknown }).code === 'no_answer';

/** What the page knows of the action pressed as `id` whose answer was lost; null when its answer was not lost. */
export function useLostOutcome(id: number | undefined): LostOutcome | null {
  useOwnVersion();
  const own = ownOf(useQueryClient());
  return id === undefined ? null : (own.outcomes.get(id) ?? null);
}

/** The answer held under this key, when it was asked for after `since` on the page's count; else undefined. */
export function readSince<T>(client: QueryClient, key: QueryKey, since: number): T | undefined {
  const data = client.getQueryData<T>(key);
  return data !== undefined && askedOf(data) > since ? data : undefined;
}

/** The action was refused, or changed nothing: what the page held before it is the state again. */
export function dropOwnAction(client: QueryClient, id: number | undefined): void {
  const own = ownOf(client);
  const action = own.actions.find((a) => a.id === id);
  if (!action) return;
  const moves = new Map(own.moves);
  if (action.move) moves.delete(action.move.issueId);
  changed(own, { actions: own.actions.filter((a) => a.id !== id), moves });
}

/** Forgets every action: the workspace they were made in has ended. */
export function forgetOwnActions(client: QueryClient): void {
  const own = ownOf(client);
  // Nothing is drawn again when there is nothing to forget: a page that has expired asks for nothing more.
  if (own.actions.length === 0 && own.moves.size === 0 && own.outcomes.size === 0) return;
  changed(own, { actions: [], moves: new Map(), outcomes: new Map() });
}

const STRENGTH: Record<OwnChangeKind, number> = { decision: 0, other: 1, plan: 2 };

/**
 * The action that holds this read, if any: one that names it and was not answered yet (while the read holds an
 * answer), or was answered before the read answered again. The strongest wins (a new plan over a saving line), then
 * the latest.
 */
export function holderOf(client: QueryClient, key: QueryKey): OwnAction | null {
  const query = client.getQueryCache().find({ queryKey: key, exact: true });
  if (!query || query.state.data === undefined) return null;
  let found: OwnAction | null = null;
  for (const a of ownOf(client).actions)
    if (isHolding(client, a, key) && (!found || STRENGTH[a.kind] >= STRENGTH[found.kind])) found = a;
  return found;
}

/** Subscribes to the actions and to the store of answers, for what is read from both. */
function useOwnSubscription(client: QueryClient) {
  return useCallback(
    (listener: () => void) => {
      const own = ownOf(client);
      own.listeners.add(listener);
      // Told on the same beat as the reads' own results, so a part never draws a hold's end beside the answer before
      // it (the store's own listeners are told at once, a read's result a moment later).
      const stop = client.getQueryCache().subscribe(notifyManager.batchCalls(listener));
      return () => {
        own.listeners.delete(listener);
        stop();
      };
    },
    [client],
  );
}

/** The action that holds this read, where it is drawn; null when the read shows its own answer. */
export function useHolder(key: QueryKey): OwnAction | null {
  const client = useQueryClient();
  const subscribe = useOwnSubscription(client);
  const hash = JSON.stringify(key);
  const snapshot = useCallback(() => holderOf(client, JSON.parse(hash) as QueryKey), [client, hash]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/**
 * The held form a part fed by this read shows meanwhile: the holding action's line, or null when the read shows its
 * own answer. A decision's hold is shown through its move (the issue being decided or raised), not held back.
 */
export function useHeldLine(key: QueryKey): string | null {
  const holder = useHolder(key);
  const unread = useHeldUnread(key);
  if (!holder || holder.kind === 'decision') return null;
  return unread ? HELD_UNREAD : holder.line;
}

/** Changes whenever an action is pressed, answered or dropped: what is drawn from the actions follows it. */
export function useOwnVersion(): number {
  const own = ownOf(useQueryClient());
  const subscribe = useCallback(
    (listener: () => void) => {
      own.listeners.add(listener);
      return () => void own.listeners.delete(listener);
    },
    [own],
  );
  return useSyncExternalStore(
    subscribe,
    () => own.version,
    () => own.version,
  );
}

/** How many actions the reader has pressed on this page. */
export function useOwnPresses(): number {
  useOwnVersion();
  return ownOf(useQueryClient()).pressed;
}

type WithIssue = { decisionIssue: { decisionIssueId: string; state: string } | null };

/**
 * A decision issue as the page shows it once the reader has moved it (the humidity decision's, which has no shortage
 * around it): the same rule as for a shortage's issue.
 */
export function shownDecision<T extends { decisionIssueId: string; state: string }>(
  client: QueryClient,
  issue: T,
): T {
  return shownIssue(client, { decisionIssue: issue }).decisionIssue as T;
}

/** Shown results kept per shortage read and version, so the same answer is the same object while nothing moves. */
const shownCache = new WeakMap<object, { version: number; shown: unknown }>();

/**
 * A shortage (or a humidity status's decision) as the page shows it once the reader has moved its issue: a choice
 * sent reads "deciding" while the issue still awaits it; "Try again" reads "raising" while the issue still reads
 * failed. An issue that has moved on reads as it is.
 */
export function shownIssue<T extends WithIssue>(client: QueryClient, shortage: T): T {
  const own = ownOf(client);
  const issue = shortage.decisionIssue;
  if (!issue) return shortage;
  const move = own.moves.get(issue.decisionIssueId);
  // "Try again" is followed until a read shows the issue moved: a later failure of the same issue is shown as it is.
  // (A choice's issue never awaits a decision again once it has moved on.)
  if (move?.from === 'failed' && issue.state !== 'failed') own.moves.delete(issue.decisionIssueId);
  if (!move || issue.state !== move.from) return shortage;
  const kept = shownCache.get(shortage);
  if (kept && kept.version === own.version) return kept.shown as T;
  const shown = { ...shortage, decisionIssue: { ...issue, state: move.to } };
  shownCache.set(shortage, { version: own.version, shown });
  return shown;
}

/**
 * The releases as the page shows them while the list waits for its read after the reader's own release or cancel:
 * the release his answer carries, in its place or first. Once the list has answered again it is shown as it is.
 */
export function shownReleases<T extends { items: Release[] }>(
  client: QueryClient,
  list: T,
  key: QueryKey,
): T {
  const own = ownOf(client);
  const answers = own.actions.filter((a) => a.release && isHolding(client, a, key));
  if (answers.length === 0) return list;
  const kept = shownCache.get(list);
  if (kept && kept.version === own.version) return kept.shown as T;
  let items = list.items;
  for (const a of answers) {
    const r = a.release!;
    items = items.some((x) => x.releaseId === r.releaseId)
      ? items.map((x) => (x.releaseId === r.releaseId ? r : x))
      : [r, ...items];
  }
  const shown = { ...list, items };
  shownCache.set(list, { version: own.version, shown });
  return shown;
}

/**
 * One release as the page shows it while its read waits after the reader's own cancel or packing start: the release his
 * answer carries, until the release is read again.
 */
export function shownRelease<T extends { release: Release }>(
  client: QueryClient,
  envelope: T,
  key: QueryKey,
): T {
  const own = ownOf(client);
  const answer = own.actions.find(
    (a) => a.release?.releaseId === envelope.release.releaseId && isHolding(client, a, key),
  );
  if (!answer) return envelope;
  const kept = shownCache.get(envelope);
  if (kept && kept.version === own.version) return kept.shown as T;
  const shown = { ...envelope, release: answer.release! };
  shownCache.set(envelope, { version: own.version, shown });
  return shown;
}

/**
 * Whether this one action still holds the read: it names it, and the answer held was asked for before the action was
 * answered (or the action is not answered yet). A copy written by hand carries its oldest read's moment, so it never
 * ends a hold either.
 */
function isHolding(client: QueryClient, a: OwnAction, key: QueryKey): boolean {
  const query = client.getQueryCache().find({ queryKey: key, exact: true });
  if (!query || query.state.data === undefined || !a.reads.some((r) => startsWith(key, r))) return false;
  if (a.answeredAt === null || askedOf(query.state.data) < a.answeredAt) return true;
  // A lost answer that the reads cannot tell yet: nothing is shown as the state after, nor as the state before.
  if (a.lost && a.kind !== 'decision' && ownOf(client).outcomes.get(a.id) === 'reading') return true;
  return a.ends ? !a.ends(client, key, query.state.data) : false;
}

/**
 * Whether the read held for an action has failed, or waited past its bound, since that action was answered: the part
 * then says it could not be read again and offers "Read again", never the answer held before.
 */
export function heldUnread(client: QueryClient, key: QueryKey, holder: OwnAction | null): boolean {
  if (!holder || holder.answeredMs === null) return false;
  const query = client.getQueryCache().find({ queryKey: key, exact: true });
  if (!query) return false;
  const { status, errorUpdatedAt, fetchStatus } = query.state;
  return status === 'error' && fetchStatus === 'idle' && errorUpdatedAt >= holder.answeredMs;
}

/** Whether the part held for this read should say it could not be read again (see `heldUnread`). */
export function useHeldUnread(key: QueryKey): boolean {
  const client = useQueryClient();
  const subscribe = useOwnSubscription(client);
  const hash = JSON.stringify(key);
  const snapshot = useCallback(() => {
    const k = JSON.parse(hash) as QueryKey;
    return heldUnread(client, k, holderOf(client, k));
  }, [client, hash]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/**
 * Whether the release list's hold is fully answered by the actions' own answers: every action that holds it carries the
 * release it made or cancelled. The parts fed by the list then show it with those releases, not held back.
 */
export function releasesAnswered(client: QueryClient, key: QueryKey): boolean {
  const holding = ownOf(client).actions.filter((a) => isHolding(client, a, key));
  return holding.length > 0 && holding.every((a) => a.kind === 'decision' || !!a.release);
}
