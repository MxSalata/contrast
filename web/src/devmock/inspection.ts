// The development data's answers to inspection tasks, as the instance gives them: the inspection task sits in a role of
// its own, ContrastInspectors, and is answerable in the base workspace; "Mark inspected" on its page completes it Done
// as the workflow user contrast_sam. The tasks the other routes make are taken as they are and only these fields set.
import type { Task } from '@/api/types';

/** The workflow role of inspection tasks. */
export const INSPECTORS_ROLE = 'ContrastInspectors';
/** The workflow user Contrast answers an inspection task as. */
export const INSPECTED_BY = 'contrast_sam';

const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');

/** When each humidity decision's inspection task was marked inspected, by the decision's id. */
export function inspectionAnswers() {
  const at = new Map<string, number>();
  return {
    mark: (decisionIssueId: string, when: number) => void at.set(decisionIssueId, when),
    at: (decisionIssueId: string): number | null => at.get(decisionIssueId) ?? null,
  };
}

/**
 * An inspection task as the instance gives it: in its own role, read only outside the base workspace, and once marked
 * inspected completed Done by contrast_sam at that time.
 */
export function asAnswered(task: Task, base: boolean, inspectedAt: number | null): Task {
  const own: Task = { ...task, role: INSPECTORS_ROLE, readOnly: !base };
  if (inspectedAt === null) return own;
  return {
    ...own,
    state: 'Completed',
    open: false,
    answer: 'Done',
    userName: INSPECTED_BY,
    completedAt: iso(inspectedAt),
  };
}
