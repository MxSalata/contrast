import { describe, expect, it } from 'vitest';
import { TOUR, TOUR_ROUTE } from '@/tour';
import { TEST_TOUR as T } from './fixtures';
import {
  defineTour,
  forwardLabel,
  stepAt,
  stepForRole,
  tourMinutes,
  WORD_BUDGET,
  wordCount,
  type TourDefinition,
} from './types';

const one = (more: Partial<TourDefinition> = {}): TourDefinition => ({
  routes: [{ id: 'r', label: 'R', finish: 'Done.' }],
  chapters: [{ id: 'c', title: 'C', steps: [{ id: 's', target: 't', title: 'T', say: 'S', routes: ['r'] }] }],
  ...more,
});

describe('defineTour', () => {
  it('works out each route in chapter order', () => {
    expect(T.order).toEqual({
      quick: ['a/one', 'b/one', 'b/two'],
      all: ['a/one', 'a/two', 'b/one', 'b/two', 'c/one'],
    });
  });

  it('refuses what would break a tour at run time', () => {
    expect(() => defineTour(one({ routes: [] }))).toThrow(/at least one route/);
    const step = { id: 's', target: 't', title: 'T', say: 'S', routes: ['r'] };
    expect(() => defineTour(one({ chapters: [{ id: 'c', title: 'C', steps: [step, step] }] }))).toThrow(
      /duplicate/,
    );
    expect(() =>
      defineTour(one({ chapters: [{ id: 'c', title: 'C', steps: [{ ...step, routes: ['x'] }] }] })),
    ).toThrow(/Unknown route/);
    expect(() =>
      defineTour(one({ routes: [...one().routes, { id: 'empty', label: 'E', finish: '.' }] })),
    ).toThrow(/no steps/);
  });

  it('leaves out a step its enabled rule turns off', () => {
    const t = defineTour({ ...T, enabled: (c, s) => !(c.id === 'b' && s.id === 'two') });
    expect(t.order.quick).toEqual(['a/one', 'b/one']);
  });
});

describe('stepForRole', () => {
  it("gives a role its own words and drops the try-it when they say so; other roles read the step's", () => {
    const step = stepAt(T, 'b/one')!.step;
    expect(stepForRole(step, 'viewer')).toMatchObject({ say: 'You may look, not press.', tryIt: undefined });
    expect(stepForRole(step, 'viewer').title).toBe('B one');
    expect(stepForRole(step, 'editor')).toBe(step);
    expect(stepForRole(step, undefined)).toBe(step);
  });
});

describe('tourMinutes', () => {
  it('rounds the reading time and the pauses up to whole minutes', () => {
    expect(tourMinutes(T, 'quick')).toBe(1);
    expect(tourMinutes(T, 'all')).toBe(2);
  });
});

describe("Contrast's tour", () => {
  it('takes its route through the seven steps in order and keeps to the word budgets', () => {
    expect(TOUR.order[TOUR_ROUTE]).toEqual(
      ['board', 'why-not', 'options', 'decide', 'release', 'approve', 'receipt'].map((id) => `route/${id}`),
    );
    for (const c of TOUR.chapters)
      for (const s of c.steps) {
        const variants = [s, ...Object.values(s.forRole ?? {})];
        for (const v of variants) {
          expect(wordCount(v.say)).toBeLessThanOrEqual(WORD_BUDGET.say);
          if (v.title) expect(wordCount(v.title)).toBeLessThanOrEqual(WORD_BUDGET.title);
          if (v.detail) expect(wordCount(v.detail)).toBeLessThanOrEqual(WORD_BUDGET.detail);
        }
        if (s.tryIt) expect(wordCount(s.tryIt.text)).toBeLessThanOrEqual(WORD_BUDGET.chip);
      }
  });
});

describe('what a card asks, by role and by page', () => {
  const step = {
    id: 's',
    target: 't',
    title: 'T',
    say: 'Press it.',
    routes: ['r'],
    turn: true as const,
    press: ['#it'],
    at: { '/there': { say: 'Press it there.', near: 'there' } },
    forRole: {
      done: { say: 'It is done.', turn: false, press: undefined, at: undefined },
      viewer: { say: 'Someone else presses it.', turn: false, at: { '/there': { say: 'Not yours there.' } } },
    },
  };

  it("reads the step's own words and asks with no role and no page", () => {
    expect(stepForRole(step, undefined)).toMatchObject({ say: 'Press it.', turn: true, press: ['#it'] });
    expect(stepForRole(step, undefined).near).toBeUndefined();
  });

  it("lays a page's words over the step's, and a role's page words over the role's", () => {
    expect(stepForRole(step, undefined, '/there')).toMatchObject({
      say: 'Press it there.',
      near: 'there',
      turn: true,
      press: ['#it'],
    });
    expect(stepForRole(step, undefined, '/elsewhere').say).toBe('Press it.');
    expect(stepForRole(step, 'viewer', '/there')).toMatchObject({ say: 'Not yours there.', turn: false });
    expect(stepForRole(step, 'viewer', '/there').near).toBeUndefined();
  });

  it("drops the step's ask and its page words where a role's words say so", () => {
    const done = stepForRole(step, 'done', '/there');
    expect(done.say).toBe('It is done.');
    expect([done.turn, done.press, done.near]).toEqual([false, undefined, undefined]);
  });

  it('names the forward button for what pressing it does', () => {
    expect(forwardLabel(false, false)).toBe('Next');
    expect(forwardLabel(false, true)).toBe('Skip this step');
    expect(forwardLabel(true, false)).toBe('Finish');
    expect(forwardLabel(true, true)).toBe('End the tour here');
  });
});
