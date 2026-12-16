// The development data's workflow tasks: what Supply Chain Orchestrator holds for the workspace, as GET /tasks and GET
// /tasks/{taskId} answer it. Each task is made from the state the rest of the development data keeps (the shortage's
// decision issue, the humidity decision, each release's packing task), so the list moves as those do: a choice sent
// completes the decision's task with its letter, packing started or a release cancelled completes the packing task
// with Started or Withdrawn as the packer's workflow user, and the choice to inspect a damp spell opens an inspection
// task, which no route answers.
import type { HumidityDecision, Release, Task, TaskList } from '@/api/types';

/** The page's own address as the product's task messages give it on a local install. */
const PAGE = 'http://localhost:8080/contrast/';
/** What a packing task's key starts with, before the workspace's id. */
const PACKING_PREFIX = 'Contrast packing ';
/** The line of a decision task's message that says what the task is for, as the product's task gives it. */
const TASK_WORDS =
  'This task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given ' +
  'here ends the task and records no decision.';
/** How long an answered task stays in `recent`, and how many it holds at most. */
const RECENT_MS = 24 * 3_600_000;
const RECENT_MAX = 20;
/** The number the development data gives the inspection task that follows the choice to inspect. */
export const INSPECTION_TASK_ID = '90';
/** The order of the kinds among the open tasks. */
const KINDS: Task['kind'][] = ['shortage_decision', 'humidity_decision', 'packing', 'inspection'];

const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');
const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;
/** A task's subject as the product holds it: what the task asks, then its key in square brackets. */
const subjectOf = (sentence: string, key: string) => `${sentence} [${key}]`;

/** The product's record of a task once completed: its status, its answer, the workflow user and the time. */
interface Completion {
  answer: string;
  userName: string | null;
  at: number;
}

function closed(done: Completion | null) {
  return done
    ? {
        state: 'Completed',
        open: false,
        answer: done.answer,
        userName: done.userName,
        completedAt: iso(done.at),
      }
    : { state: 'Unassigned', open: true, answer: null, userName: null, completedAt: null };
}

/** The shortage's decision, as the shortage routes of the development data hold it. */
export interface ShortageDecisionSource {
  workspaceId: string;
  taskId: string;
  episodeId: string;
  /** The part's name as the plan gives it, such as "Candy Canes (12 ct)". */
  partName: string;
  /** Orders due now (overdue or due today) that are blocked, and all blocked orders. */
  dueNow: number;
  blocked: number;
  decisionIssueId: string;
  evidenceRevision: number;
  /** The legal choices in letter order, each with the name of the product's analysis scenario. */
  choices: {
    letter: 'A' | 'B' | 'C';
    optionId: 'ask_dock' | 'chase_supplier' | 'hold_review';
    name: string;
  }[];
  createdAt: number;
  /** The proposal's first reason, which the task's message carries before its last line; none while there is none. */
  proposalFirst?: string | null;
  /** The letter the product completed the task with, and when; null while the task is open. */
  done: { letter: string; at: number } | null;
  correlationId: string;
  /** The demo's shared view, which answers nothing: its decide route refuses. */
  readOnly?: boolean;
}

/** "Candy canes short: 3 due now blocked", or the blocked orders where none is due now. */
/** The part's name, short and with a capital: "Candy Canes (12 ct)" is "Candy canes". */
const shortName = (partName: string) => {
  const name = partName.replace(/\s*\([^)]*\)\s*$/, '').toLowerCase();
  return name.charAt(0).toUpperCase() + name.slice(1);
};

export function shortageTitle(partName: string, dueNow: number, blocked: number): string {
  return `${shortName(partName)} short: ${dueNow > 0 ? `${dueNow} due now blocked` : plural(blocked, 'order blocked', 'orders blocked')}`;
}

export function shortageDecisionTask(s: ShortageDecisionSource): Task {
  return {
    taskId: s.taskId,
    kind: 'shortage_decision',
    title: shortageTitle(s.partName, s.dueNow, s.blocked),
    subject: subjectOf(
      `${shortName(s.partName)} short: decide what to do`,
      `${s.workspaceId}/${s.decisionIssueId}`,
    ),
    message: [
      `Decide on Contrast's page: ${PAGE}#/shortages/${s.episodeId}`,
      TASK_WORDS,
      ...(s.proposalFirst ? [s.proposalFirst] : []),
      `cid ${s.correlationId}`,
    ].join('\n'),
    role: 'ContrastDecisions',
    roleLabel: 'Warehouse manager',
    ...closed(s.done ? { answer: s.done.letter, userName: null, at: s.done.at } : null),
    actions: [],
    createdAt: iso(s.createdAt),
    belongsTo: {
      type: 'decision_issue',
      decisionIssueId: s.decisionIssueId,
      episodeId: s.episodeId,
      evidenceRevision: s.evidenceRevision,
    },
    choices: s.choices.map((c) => ({ ...c })),
    readOnly: s.readOnly ?? false,
  };
}

/** The damp spell as the humidity routes of the development data give it. */
export interface SpellSource {
  workspaceId: string;
  episodeId: string;
  hours: number;
  peak: number;
  place: string;
  createdAt: number;
  correlationId: string;
}

const spellWords = (s: SpellSource) => `damp spell of ${plural(s.hours, 'hour', 'hours')}, peak ${s.peak}%`;

/** The decision on a damp spell: open while it awaits a choice, completed with the choice's letter once sent. */
export function humidityDecisionTask(
  spell: SpellSource,
  decision: HumidityDecision,
  taskId: string,
  doneAt: number | null,
): Task {
  const letter = decision.chosen
    ? (decision.options.find((o) => o.optionId === decision.chosen!.optionId)?.letter ?? null)
    : null;
  const words = spellWords(spell);
  return {
    taskId,
    kind: 'humidity_decision',
    title: `${words.charAt(0).toUpperCase()}${words.slice(1)}: inspect or dismiss`,
    subject: subjectOf(
      'Damp spell: inspect the stock or dismiss',
      `${spell.workspaceId}/${decision.decisionIssueId}`,
    ),
    message:
      `Damp spell near ${spell.place}: ${plural(spell.hours, 'hour', 'hours')}, peak ${spell.peak}%.\n` +
      `Decide on Contrast's page whether the stock that may have been exposed is inspected: ${PAGE} (the humidity ` +
      'alert on the board).\n' +
      `${TASK_WORDS}\n` +
      `cid ${spell.correlationId}`,
    role: 'ContrastInspection',
    roleLabel: 'Warehouse manager',
    ...closed(letter && doneAt !== null ? { answer: letter, userName: null, at: doneAt } : null),
    actions: [],
    createdAt: iso(spell.createdAt),
    belongsTo: {
      type: 'humidity_decision',
      decisionIssueId: decision.decisionIssueId,
      episodeId: spell.episodeId,
    },
    choices: [...decision.options]
      .sort((a, b) => a.letter.localeCompare(b.letter))
      .map((o) => ({
        letter: o.letter,
        optionId: o.optionId,
        name: o.optionId === 'inspect' ? 'Inspect' : 'Dismiss',
      })),
    readOnly: decision.readOnly,
  };
}

/** The inspection task the choice to inspect opens: Done and Withdrawn are its own actions, and no route answers it. */
export function inspectionTask(spell: SpellSource, decisionIssueId: string, createdAt: number): Task {
  return {
    taskId: INSPECTION_TASK_ID,
    kind: 'inspection',
    title: `Inspect the stock after the ${spellWords(spell)}`,
    subject: subjectOf(`Inspect stock at ${spell.place}`, `${spell.workspaceId}/${decisionIssueId}`),
    message:
      `Inspect the stock at ${spell.place} that may have been exposed: ${plural(spell.hours, 'hour', 'hours')}, ` +
      `peak ${spell.peak}%. Mark Done when inspected.\n` +
      `cid ${spell.correlationId}`,
    role: 'ContrastInspection',
    roleLabel: 'Warehouse manager',
    ...closed(null),
    actions: ['Done', 'Withdrawn'],
    createdAt: iso(createdAt),
    belongsTo: { type: 'humidity_decision', decisionIssueId, episodeId: spell.episodeId },
    choices: null,
    readOnly: true,
  };
}

/**
 * A release's packing task, once the product holds it (a workflow task id): open while it waits, completed Started once
 * packing is marked started, or Withdrawn once the release is cancelled, each as the packer's workflow user.
 */
export function packingTask(workspaceId: string, r: Release, readOnly: boolean): Task | null {
  const task = r.packingTask;
  if (!task.workflowTaskId) return null;
  const started = r.packingStartedAt ? Date.parse(r.packingStartedAt) : null;
  const cancelled = r.cancelledAt ? Date.parse(r.cancelledAt) : null;
  const done: Completion | null =
    started !== null
      ? { answer: 'Started', userName: 'contrast_packer', at: started }
      : cancelled !== null
        ? { answer: 'Withdrawn', userName: 'contrast_packer', at: cancelled }
        : null;
  const t = r.totals;
  return {
    taskId: task.workflowTaskId,
    kind: 'packing',
    title: `Pack release ${r.releaseId}: ${plural(t.orders, 'order', 'orders')}, ${plural(t.baskets, 'basket', 'baskets')}`,
    subject: subjectOf(
      `Pack release ${r.releaseId}: ${plural(t.orders, 'order', 'orders')}, ${plural(t.baskets, 'basket', 'baskets')}`,
      `${PACKING_PREFIX}${workspaceId}/${task.packingTaskId}`,
    ),
    message:
      `Release ${r.releaseId}: ${plural(t.orders, 'order', 'orders')}, ${plural(t.baskets, 'basket', 'baskets')}, ` +
      `${plural(t.units, 'unit', 'units')}, ${plural(t.lots, 'lot', 'lots')}. ` +
      `Packing list: ${PAGE}#/releases/${r.releaseId}/packing\n` +
      `cid ${r.correlationId}`,
    role: 'ContrastPacking',
    roleLabel: 'Packer',
    ...closed(done),
    actions: ['Started', 'Withdrawn'],
    createdAt: r.approvedAt,
    belongsTo: { type: 'release', releaseId: r.releaseId, packingTaskId: task.packingTaskId },
    choices: null,
    readOnly,
  };
}

/**
 * The list as GET /tasks orders it: every open task, decisions on shortages first, then decisions on damp spells,
 * packing and inspections, the longest waiting first within each; and the tasks completed in the last 24 hours, the
 * newest first, at most 20.
 */
export function taskList(tasks: Task[], now: number): Pick<TaskList, 'items' | 'recent'> {
  const items = tasks
    .filter((t) => t.open)
    .sort(
      (a, b) =>
        KINDS.indexOf(a.kind) - KINDS.indexOf(b.kind) ||
        a.createdAt.localeCompare(b.createdAt) ||
        Number(a.taskId) - Number(b.taskId),
    );
  const recent = tasks
    .filter((t) => !t.open && t.completedAt !== null && now - Date.parse(t.completedAt) < RECENT_MS)
    .sort((a, b) => b.completedAt!.localeCompare(a.completedAt!) || Number(b.taskId) - Number(a.taskId))
    .slice(0, RECENT_MAX);
  return { items, recent };
}
