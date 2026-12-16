import {
  IconCircleCheck,
  IconCircleX,
  IconClock,
  IconHandStop,
  IconMinus,
  IconProgress,
  IconShieldCheck,
  IconShieldQuestion,
  IconShieldX,
} from '@tabler/icons-react';
import type { Status, Tone } from './tone';

/**
 * Every status the app shows, by role, in the five tones of tone.ts. Each role is a table of its own (a job's state,
 * a check's result, an approval), never one status read off another: a finished job is not by itself a verified
 * effect, and a request for a person is their turn, not a failure. A new kind of status gets its own table in this
 * shape and is read through `lookup`, so a value the table does not know still shows, neutral, in plain words.
 */

/** A status entry: its tone, its words, the longer hint and an icon (the tone's own when none is given). */
export const s = (tone: Tone, label: string, hint?: string, icon?: Status['icon']): Status => ({
  tone,
  label,
  hint,
  icon,
});

/** `needs_review` to "Needs review": a code the app does not know, in plain words. */
export const humanize = (code: string) => {
  const words = code.replace(/[_-]+/g, ' ').trim().toLowerCase();
  return words ? words[0].toUpperCase() + words.slice(1) : '';
};

/** "1 item", "3 items": a count with its noun. */
export const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

/** A status from a table, or a neutral one in plain words for a value the table does not know. */
export function lookup(table: Record<string, Status>, value: string): Status {
  return Object.hasOwn(table, value) ? table[value] : s('neutral', humanize(value));
}

/**
 * The worked example: the states of a long-running job. Information while it runs, attention when a person is
 * needed, positive only once the effect was verified, blocking when it stopped.
 */
export const JOB_STATES: Record<string, Status> = {
  queued: s('info', 'Queued', 'Waiting for a free worker', IconClock),
  running: s('info', 'Running', 'Under way', IconProgress),
  needs_review: s('attention', 'Needs review', 'A person must decide before it goes on', IconHandStop),
  done: s('neutral', 'Done', 'Finished; its effect is not yet verified', IconMinus),
  verified: s(
    'positive',
    'Verified',
    'Finished, and the effect was checked where it landed',
    IconCircleCheck,
  ),
  failed: s('blocking', 'Failed', 'Stopped with an error; nothing more will happen', IconCircleX),
};

export const jobState = (state: string): Status => lookup(JOB_STATES, state);

/**
 * One check, in four states. A pass that checked nothing (the check does not apply here) is not counted as passed,
 * and an unknown blocks as surely as a failure.
 */
export type CheckState = 'passed' | 'blocked' | 'unknown' | 'not_applicable';

export const CHECK_STATES: Record<CheckState, Status> = {
  passed: s('positive', 'Passed', 'The check passed', IconShieldCheck),
  blocked: s('blocking', 'Blocked', 'The check failed', IconShieldX),
  unknown: s(
    'blocking',
    'Unknown: blocks',
    'The check could not be decided; an unknown blocks as surely as a failure',
    IconShieldQuestion,
  ),
  not_applicable: s(
    'neutral',
    'Not applicable',
    'Not checked here: there is nothing to check against',
    IconMinus,
  ),
};

/** A check as the server reports it: `pass`, `block` or anything else (unknown), with an optional reason code. */
export interface CheckResult {
  result: string;
  reason_code?: string;
}

/**
 * The state of one check. `notApplicable` lists the reason codes the server gives a pass that checked nothing; a
 * project passes its own.
 */
export function checkState(
  c: CheckResult,
  notApplicable: readonly string[] = ['NOT_APPLICABLE'],
): CheckState {
  if (c.result === 'block') return 'blocked';
  if (c.result === 'pass') return notApplicable.includes(c.reason_code ?? '') ? 'not_applicable' : 'passed';
  return 'unknown';
}

/** "6 passed, 3 not applicable": checks by state, the empty states left out. */
export function checkCounts(checks: CheckResult[], notApplicable?: readonly string[]): string {
  const order: CheckState[] = ['passed', 'blocked', 'unknown', 'not_applicable'];
  const states = checks.map((c) => checkState(c, notApplicable));
  return order
    .map((k) => [k, states.filter((x) => x === k).length] as const)
    .filter(([, n]) => n > 0)
    .map(([k, n]) => `${n} ${k === 'unknown' ? 'unknown' : CHECK_STATES[k].label.toLowerCase()}`)
    .join(', ');
}

/** The overall result of a set of checks: blocking if any blocks or is unknown, positive only if one really passed. */
export function checksOutcome(checks: CheckResult[], notApplicable?: readonly string[]): Status {
  const states = checks.map((c) => checkState(c, notApplicable));
  const n = (k: CheckState) => states.filter((x) => x === k).length;
  if (n('blocked') || n('unknown'))
    return s('blocking', 'Blocked', checkCounts(checks, notApplicable), IconShieldX);
  if (n('passed')) return s('positive', 'Passed', checkCounts(checks, notApplicable), IconShieldCheck);
  return s('neutral', 'Nothing to check', checkCounts(checks, notApplicable) || 'No checks', IconMinus);
}
