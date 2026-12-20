// The state a workflow task is shown in: waiting on the role it is routed to, being recorded (the reader has sent its
// answer through one of the page's own actions and the product has not answered the task yet), done, or ended. Each
// takes its colour from the page's tokens, one meaning each: a decision waiting takes the short state's vermilion (it
// needs a person's choice, as a short order needs a look), being recorded the released state's blue (handed on, as a
// release is), done the ready state's green, and a task waiting in its normal course (packing waiting to start, an
// inspection waiting for its inspector) and ended (withdrawn, or answered with something that is not one of its
// answers) the kit's neutral slate, which is no order's state, so neither reads as an alarm.
import { notifyManager, useQueryClient, type QueryKey } from '@tanstack/react-query';
import { useCallback, useEffect, useSyncExternalStore } from 'react';
import { keys, readSinceClosed, taskClosedAt, useHeldShortage, useReleasesHeld } from '@/api/hooks';
import { shownDecision, shownRelease, useHolder, useOwnVersion } from '@/api/ownChange';
import type {
  Release,
  ReleaseEnvelope,
  ShortageDetail,
  Task,
  TaskKind,
  WeatherStatusEnvelope,
} from '@/api/types';
import { MARKING_PACKING_STARTED } from '@/api/words';
import type { StateKey } from '@/kit/theme/states';
import * as T from './words';

export type TaskShown = 'waiting' | 'recording' | 'answered' | 'done' | 'ended';

/** The token each shown state takes its colours from: an order state's, or `neutral`, the kit's slate. */
export const TASK_TOKEN: Record<TaskShown, StateKey | 'neutral'> = {
  waiting: 'short',
  recording: 'released',
  answered: 'neutral',
  done: 'ready',
  ended: 'neutral',
};

/** The kinds whose waiting asks a person to choose: the decisions. */
export const DECISION_KINDS: readonly TaskKind[] = ['shortage_decision', 'humidity_decision'];

/** Whether a task waits for a person's decision: an open decision task. */
export const waitsForDecision = (task: Pick<Task, 'kind' | 'open'>) =>
  task.open && DECISION_KINDS.includes(task.kind);

/** The token a task's pill takes: a decision waiting keeps the attention colour, other waiting the neutral slate. */
export function taskToken(shown: TaskShown, kind: TaskKind): StateKey | 'neutral' {
  if (shown === 'waiting' && !DECISION_KINDS.includes(kind)) return 'neutral';
  return TASK_TOKEN[shown];
}

/** Whether a closed task's answer is one of the answers it takes: a decision's letter, or Started or Done. */
function answeredAsAsked(task: Task): boolean {
  if (!task.answer) return false;
  if (task.choices) return task.choices.some((c) => c.letter === task.answer);
  return task.answer !== 'Withdrawn' && task.actions.includes(task.answer);
}

/**
 * The state shown for a task, from the product's record and whether the reader's own answer is being recorded. A
 * decision is being recorded until Contrast holds it decided, even once the product's task reads closed.
 */
export function shownOf(task: Task, recording: boolean): TaskShown {
  if (recording) return 'recording';
  if (task.open) return 'waiting';
  return answeredAsAsked(task) ? 'done' : 'ended';
}

/** The state's words: what the task waits for, or how it ended. */
export function shownWords(task: Task, shown: TaskShown): string {
  switch (shown) {
    case 'waiting':
      return T.WAITING_WORDS[task.kind];
    case 'recording':
      return T.BEING_RECORDED;
    case 'answered':
      return T.answeredWith(task.answer ?? '');
    case 'done':
      return T.DONE;
    case 'ended':
      return task.answer === 'Withdrawn' ? T.WITHDRAWN : task.answer ? T.answeredWith(task.answer) : T.ENDED;
  }
}

/** An answer the page holds under a key, read without asking for it, drawn again as it changes. */
export function useHeldAnswer<T>(key: QueryKey): T | undefined {
  const client = useQueryClient();
  const hash = JSON.stringify(key);
  const subscribe = useCallback(
    (changed: () => void) => client.getQueryCache().subscribe(notifyManager.batchCalls(changed)),
    [client],
  );
  const read = useCallback(() => client.getQueryData<T>(JSON.parse(hash) as QueryKey), [client, hash]);
  return useSyncExternalStore(subscribe, read, read);
}

/**
 * A choice is being saved, or Contrast holds it decided while the product's task still reads open: the product has
 * not answered the task yet, so the choice is still being recorded there.
 */
const recordedSoon = (state: string) => state === 'deciding' || state === 'decided';

/**
 * A release whose packing task's answer is under way in Contrast while the product's task still reads open: packing
 * marked started, or the release cancelled, which withdraws its task.
 */
export const releaseMovedOn = (r: Release) =>
  !!r.packingStartedAt || r.packingTask.state === 'started' || r.state === 'cancelled';

/**
 * Whether the reader's own answer to this task is being recorded, as the parts of the page that sent it show it: a
 * choice on its shortage or its damp spell reads as being decided, packing of its release is being marked started, or
 * its release reads started or cancelled while the product's task is still open. A shortage's choice stays recorded
 * so while its issue reads deciding, after the product's task has closed. Read from the page's one mechanism for the
 * reader's own actions, never kept here.
 */
export function useRecording(task: Task): boolean {
  const client = useQueryClient();
  useOwnVersion();
  const belongs = task.belongsTo;
  const shortage = useHeldShortage(belongs.type === 'decision_issue' ? belongs.episodeId : null).shortage;
  const weather = useHeldAnswer<WeatherStatusEnvelope>(keys.weather);
  const releasesHeld = useReleasesHeld();
  const releaseKey = keys.release(belongs.type === 'release' ? belongs.releaseId : '');
  const release = useHeldAnswer<ReleaseEnvelope>(releaseKey);
  // The release's own read holds the press where the release list is not drawn (the task's own page).
  const releaseHolder = useHolder(releaseKey);
  // The product closes a decision's task before Contrast records the decision: until the issue reads decided, the
  // choice is still being recorded, as the shortage view and the humidity alert say.
  if (!task.open) {
    if (belongs.type === 'humidity_decision') {
      const decision = weather?.humidityDecision;
      return (
        decision?.decisionIssueId === belongs.decisionIssueId &&
        shownDecision(client, decision).state === 'deciding'
      );
    }
    return (
      belongs.type === 'decision_issue' &&
      shortage?.decisionIssue?.decisionIssueId === belongs.decisionIssueId &&
      shortage.decisionIssue.state === 'deciding'
    );
  }
  switch (belongs.type) {
    case 'decision_issue': {
      const issue = shortage?.decisionIssue;
      return issue?.decisionIssueId === belongs.decisionIssueId && recordedSoon(issue.state);
    }
    case 'humidity_decision': {
      if (task.kind !== 'humidity_decision') return false;
      const decision = weather?.humidityDecision;
      if (!decision || decision.decisionIssueId !== belongs.decisionIssueId) return false;
      return recordedSoon(shownDecision(client, decision).state);
    }
    case 'release': {
      if (releasesHeld?.only === belongs.releaseId && releasesHeld.plain === MARKING_PACKING_STARTED)
        return true;
      if (releaseHolder?.line === MARKING_PACKING_STARTED) return true;
      const shown = release ? shownRelease(client, release, releaseKey).release : null;
      return shown?.releaseId === belongs.releaseId && releaseMovedOn(shown);
    }
  }
}

/** The state a task is shown in, with its words. */
export function useTaskShown(task: Task): { shown: TaskShown; words: string } {
  const shown = shownOf(task, useRecording(task));
  return { shown, words: shownWords(task, shown) };
}

/**
 * Whether the page holds the closed task's decision as Contrast reads it (the shortage, or the humidity alert, under
 * `key`) from a read asked after the page first held the task closed: after the decision was sent. A read held from
 * before, or one that was already on its way, never counts; while there is none, it is asked for again.
 */
export function useReadSinceClosed(
  task: Task,
  key: QueryKey,
  read: { refetch: () => unknown; dataUpdatedAt: number },
): boolean {
  const client = useQueryClient();
  const held = useHeldAnswer<unknown>(key);
  const closedAt = task.open ? undefined : taskClosedAt(client, task.taskId);
  const since = readSinceClosed(client, task.taskId, held);
  const { refetch, dataUpdatedAt } = read;
  useEffect(() => {
    if (closedAt !== undefined && !since) void refetch();
  }, [closedAt, since, dataUpdatedAt, refetch]);
  return since;
}

/**
 * The state a task's own page shows, which follows its form: a decision task the product has closed with one of its
 * choices says Done only once Contrast's own read of the decision (the shortage, or the humidity alert) is held from a
 * read asked after the page first held the task closed. Until then, and when that read fails, it says only what the
 * product holds: the answer.
 */
export function useTaskPageShown(task: Task): { shown: TaskShown; words: string } {
  const client = useQueryClient();
  const belongs = task.belongsTo;
  const shortage = useHeldAnswer<ShortageDetail>(
    keys.shortage(belongs.type === 'decision_issue' ? belongs.episodeId : ''),
  );
  const weather = useHeldAnswer<WeatherStatusEnvelope>(keys.weather);
  const shown = useTaskShown(task);
  const ownRead =
    belongs.type === 'decision_issue' ? shortage : belongs.type === 'humidity_decision' ? weather : null;
  if (shown.shown !== 'done' || ownRead === null || !task.choices) return shown;
  if (readSinceClosed(client, task.taskId, ownRead)) return shown;
  return { shown: 'answered', words: shownWords(task, 'answered') };
}
