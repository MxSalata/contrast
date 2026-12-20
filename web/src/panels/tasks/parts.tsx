// The pieces the workflow view's list and its task page share: the task's kind, its state, how long it has waited,
// what it belongs to, and the way back to the board.
import { Anchor } from '@mantine/core';
import {
  IconArrowLeft,
  IconClock,
  IconHelpCircle,
  IconPackage,
  IconSearch,
  type IconProps,
} from '@tabler/icons-react';
import { useEffect, useState, type ComponentType } from 'react';
import { actionTime } from '@/api/format';
import type { Task, TaskKind } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { HUMIDITY_HREF } from '@/panels/humidity';
import { backToBoardPressed, homeAddress, markReturn, packingListHref } from '@/routes';
import { forgetOpened } from './opened';
import { taskToken, type TaskShown } from './state';
import * as T from './words';

const KIND_ICONS: Record<TaskKind, ComponentType<IconProps>> = {
  shortage_decision: IconHelpCircle,
  humidity_decision: IconHelpCircle,
  packing: IconPackage,
  inspection: IconSearch,
};

/** The kind's chip: an icon and a word, never a colour. */
export function KindChip({ kind }: { kind: TaskKind }) {
  const Icon = KIND_ICONS[kind];
  return (
    <span className="tasks-kind" data-testid="task-kind">
      <Icon size={14} aria-hidden />
      {T.KIND_WORDS[kind]}
    </span>
  );
}

/** The state's pill, in the colours of its state token for the task's kind. */
export function StateBadge({
  shown,
  kind,
  words,
  testId,
}: {
  shown: TaskShown;
  kind: TaskKind;
  words: string;
  testId?: string;
}) {
  return (
    <span className="tasks-state" data-state={taskToken(shown, kind)} data-shown={shown} data-testid={testId}>
      {words}
    </span>
  );
}

/** The clock's time now, moved on every half minute, so "waiting 6 min" follows the time while the page is open. */
export function useNow(): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 30_000);
    return () => clearInterval(timer);
  }, []);
  return now;
}

/** How long an open task has waited, explained on hover with the time the product made it. */
export function Waiting({ task, timeZone, now }: { task: Task; timeZone: string; now: number }) {
  return (
    <Hint label={T.openedAt(actionTime(task.createdAt, timeZone))}>
      <span className="tasks-waiting" data-testid="task-waiting">
        <IconClock size={14} aria-hidden />
        {T.waitingFor(now - Date.parse(task.createdAt))}
      </span>
    </Hint>
  );
}

/** Where the task's subject is shown in the page: its shortage, the humidity alert, or its release's packing list. */
export function belongsHref(task: Task): string {
  const b = task.belongsTo;
  if (b.type === 'decision_issue') return `#/shortages/${encodeURIComponent(b.episodeId)}`;
  if (b.type === 'release') return packingListHref(b.releaseId);
  return HUMIDITY_HREF;
}

/** What the task belongs to, in a word or two, as the list names it. */
export function belongsWords(task: Task): string {
  const b = task.belongsTo;
  if (b.type === 'decision_issue') return T.BELONGS_SHORTAGE;
  if (b.type === 'release') return T.BELONGS_RELEASE;
  return T.BELONGS_HUMIDITY;
}

/** "Back to the board", to the board as it was last shown, with the focus back where the reader left it. */
export function BackToBoard({ arrow = false }: { arrow?: boolean }) {
  return (
    <Anchor
      href={`#${homeAddress()}`}
      onClick={() => {
        forgetOpened();
        backToBoardPressed();
        markReturn();
      }}
      size="sm"
      className="tasks-back-link"
      data-testid="back-to-board"
    >
      {arrow ? <IconArrowLeft size={15} aria-hidden /> : null}
      {W.BACK_TO_BOARD}
    </Anchor>
  );
}
