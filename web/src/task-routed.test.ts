// The line under a task's role names the workflow user the product records when Contrast's server answers the task:
// contrast_sam for a decision (a shortage or a damp spell), contrast_packer for the packing task. The instance's own
// tests read the same users on the answered tasks (tests/instance, TaskAnswers and TaskRoutes).
import { describe, expect, it } from 'vitest';
import { ANSWERED_AS, routedNoSignIn } from '@/panels/tasks/words';

describe("the line under a task's role", () => {
  it('names contrast_sam on both decision tasks and contrast_packer on the packing task', () => {
    expect(ANSWERED_AS).toEqual({
      shortage_decision: 'contrast_sam',
      humidity_decision: 'contrast_sam',
      packing: 'contrast_packer',
    });
    expect(routedNoSignIn('shortage_decision')).toBe(
      "No personal sign-in is needed. Contrast's server submits your choice as the workflow user contrast_sam.",
    );
    expect(routedNoSignIn('humidity_decision')).toBe(routedNoSignIn('shortage_decision'));
    expect(routedNoSignIn('packing')).toBe(
      "No personal sign-in is needed. Contrast's server records your answer as the workflow user contrast_packer.",
    );
  });

  it('no longer says that the record does not identify anyone', () => {
    for (const kind of ['shortage_decision', 'humidity_decision', 'packing'] as const)
      expect(routedNoSignIn(kind)).not.toMatch(/does not identify/);
  });
});
