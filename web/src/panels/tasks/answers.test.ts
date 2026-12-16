import { describe, expect, it } from 'vitest';
import { answersWords } from './words';

describe("a task's answers in the list", () => {
  it('names the actions as answers, so none reads as the state of the task', () => {
    expect(answersWords({ choices: null, actions: ['Done', 'Withdrawn'] })).toBe(
      'Answers: Done or Withdrawn',
    );
    expect(answersWords({ choices: null, actions: ['Started', 'Withdrawn'] })).toBe(
      'Answers: Started or Withdrawn',
    );
  });

  it('counts the choices of a decision, and says nothing of a task with neither', () => {
    const choice = { letter: 'A', name: 'Ask the dock' };
    expect(answersWords({ choices: [choice], actions: [] } as never)).toBe('1 choice');
    expect(answersWords({ choices: [choice, choice, choice], actions: [] } as never)).toBe('3 choices');
    expect(answersWords({ choices: null, actions: [] })).toBeNull();
  });
});
